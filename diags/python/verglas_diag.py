#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
verglas_diag
============
Script to compute freezing precipitation algorithms

References:
    McCray, C. D., J. M. Thériault, D. Paquin, and É. Bresson, 2022: Quantifying the Impact of Precipitation-Type Algorithm Selection on the Representation of Freezing Rain in an Ensemble of Regional Climate Model Simulations. J. Appl. Meteor. Climatol., 61, 1107–1122, https://doi.org/10.1175/JAMC-D-21-0202.1. 
    Baldwin, M. E., and S. Contorno, 1993: Development of a weather-type prediction system for NMC’s mesoscale Eta model. 13th Conf. on Weather Analysis and Forecasting, Vienna, VA, Amer. Meteor. Soc., 86–87.
    Bourgouin, P., 2000: A method to determine precipitation types. Wea. Forecasting, 15, 583–592, https://doi.org/10.1175/1520-0434(2000)015<0583:AMTDPT>2.0.CO;2.
    Ramer, J., 1993: An empirical technique for diagnosing precipitation type from model output. Fifth Int. Conf. on Aviation Weather Systems, Vienna, VA, Amer. Meteor. Soc., 227–230.
Author: Christoper McCray, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
import click
import datetime
from datetime import date
import dask
from dask.distributed import Client
import logging
import os
from pathlib import Path

import numpy as np
import xarray as xr
from ouralib.distrib.utils import cyclmois
from ouralib.diags.verglas import run_algorithms
xr.set_options(netcdf_engine_order=['h5netcdf', 'netcdf4', 'scipy'])
logger = logging.getLogger(__name__)


def output_fzra_year(ds: xr.Dataset):
    """Apply run_baldwin_gu on the resulting dataset and output resulting freezing rain amounts to netcdf.

    Parameters
    ==========
    ds_times : xr.Dataset
        Input variables to run algorithms

    Returns
    =======
    ds_out: xr.Dataset
        Dataset containing computed freezing rain and other variables"""

    height = ds.zg
    pressure = ds.plev
    ta = ds.ta
    tas = ds.tas
    hus = ds.hus
    huss = ds.huss
    zs = ds.orog
    ps = ds.ps
    pr = ds.pr

    # Create a dummy variable to allow for multiple outputs from apply_ufunc
    out_list = ['prfrBaldwin', 'prrpBaldwin',
                'prfrBourgouin', 'prrpBourgouin',
                'prfrRamer', 'prrpRamer']

    n_out = len(out_list)
    dummy = xr.DataArray(np.arange(n_out), dims=('outs',), coords={'outs': out_list})

    # Core dimensions to keep for pressure level data
    core_dims = ['plev']
    output = xr.apply_ufunc(
        run_algorithms, height, pressure, ta, hus, tas, huss, zs, ps, pr, dummy,
        input_core_dims=[core_dims] * 4 + [[]] * 5 + [['outs']],
        output_core_dims=[['outs']],
        dask='parallelized',
        output_dtypes=[np.float64]
    )

    # Output
    ds_out = output.to_dataset(dim='outs')
    # ds_out = ds_out.compute()
    return ds_out


@click.command()
@click.argument("archdir", type=click.Path(exists=True, path_type=Path))
@click.argument("sim", type=str)
@click.argument("an", type=str)
@click.option("--sim-prev", default=None, type=str, help="Previous simulation code e.g. cef", show_default=True)
@click.option("--prev-dir", default=None, type=str, help="Path to arch dir of previous simulation, same as archdir if not given.")
@click.option('-W', '--workers', default=2, type=int, help='Number of dask workers to use.', show_default=True)
@click.option("-T", "--threads", default=4, type=int, help='Number of dask threads per worker.', show_default=True)
@click.option("-M", "--memory", default='32GB', type=str, help='Memory size limit in GB.', show_default=True)
def verglas_diag(archdir, sim, an, sim_prev, prev_dir, workers, threads, memory):
    """
    Apply algorithms to single dataset

    ARCHDIR: Root folder of the simulation, using the SAC structure
    SIM : Three letter code of the simulation
    AN : Year on which to compute
    """
    prev_dir = prev_dir or archdir

    client = Client(n_workers=workers, threads_per_worker=threads, memory_limit=memory, dashboard_address=8789, processes=False)
    print('Client dask : ', client.dashboard_link)

    if len(an) == 4:
        prev_an = str(int(an) - 1)
        start_date = f"{an}-01-01"
    else:
        prev_an = cyclmois(an, -1)
        start_date = f"{an[:4]}-{an[4:]}-01"

    click.echo("Opening datasets")
    dss = {}
    for var in ['zg', 'ta', 'tas', 'hus', 'huss', 'ps']:
        ds = xr.open_dataset(archdir / sim / 'series' / an / f"{var}_{sim}_{an}_se.nc", chunks={})
        if xr.infer_freq(ds.time[:3]) == 'h':
            ds = ds.sel(time=(ds.time.dt.hour % 3 == 0))
        dss[var] = ds
    dss['orog'] = xr.open_dataset(archdir / sim / 'invariants' / f"orog_{sim}_fx.nc", chunks={})

    # pr : 3h mean + merge prev
    ds = xr.open_dataset(archdir / sim / 'series' / an / f"pr_{sim}_{an}_se.nc", chunks={})
    if (prev_file := archdir / sim / 'series' / prev_an / f"pr_{sim}_{prev_an}_se.nc").is_file():
        start_hour = 0
        ds_prev = xr.open_dataset(prev_file, chunks={})
    elif sim_prev in [None, 'skip']:
        start_hour = 3
        ds_prev = None
    else:
        ds_prev = xr.open_dataset(Path(prev_dir) / sim_prev / 'series' / prev_an / f"pr_{sim_prev}_{prev_an}_se.nc", chunks={})
        start_hour = 0
    if ds_prev is not None:
        ds = xr.concat([ds_prev, ds], 'time')
    dss['pr'] = ds.resample(time='3h', label='right').mean().isel(time=slice(None, -1))

    # Combine
    ds = xr.merge(dss.values(), compat='override', combine_attrs='override', join='outer')
    ds = ds.sel(time=slice(f"{start_date}T{start_hour:02d}", None))
    ds = ds.chunk(plev=-1, time=121).unify_chunks().set_coords('rotated_pole')

    click.echo("Datasets opened")
    print(ds)
    click.echo("Applying algorithms")
    dso = output_fzra_year(ds)

    # Define variable and algorithm specific attrs
    alg_dict = {
        "Baldwin": "Baldwin - Saturation Tdd<6C",
        "Bourgouin": "Bourgouin",
        "Ramer": "Ramer - Saturation RH>=80%",
    }
    description_dict = {
        "Baldwin": (
            "Freezing rain flux estimated from precipitation and vertical profiles of dry- and wet-bulb "
            "temperature and humidity according to the Baldwin and Contorno (1993) method, with a vertical "
            "layer considered to be saturated if the dew point depression is smaller than 6°C."
        ),
        "Bourgouin": (
            "Freezing rain flux estimated from precipitation and the vertical dry-bulb temperature "
            "profile according to the Bourgouin (2000) method."
        ),
        "Ramer": (
            "Freezing rain flux estimated from precipitation and vertical profiles of wet-bulb temperature and "
            "humidity according to the Ramer (1993) method, with a vertical layer considered to be saturated if relative humidity is at least 80%"
        ),
    }
    long_name_dict = {"prfr": "Freezing rain flux", "prrp": "Refrozen rain flux"}

    # Get attributes from driving simulation and assign to output
    dso.attrs = ds.attrs
    # Add metadata
    if 'MONCOURRIEL' in os.environ:
        dso.attrs["contact"] = os.environ['MONCOURRIEL']
    dso.attrs['creation_date'] = str(date.today())
    dso.attrs["references"] = "https://doi.org/10.1175/JAMC-D-21-0202.1"

    # get list of output algorithms
    algs_out = set([var[4:] for var in dso.data_vars])
    # Create list of algorithm and algorithm descriptors for attr "algorithms"
    dso.attrs['algorithms'] = ', '.join([alg + ' : ' + alg_dict[alg] for alg in algs_out])

    tasks = []
    for var in dso.data_vars:
        # Assign variable specific attrs
        dsi = dso[[var]]
        dsi[var].attrs["algorithms"] = alg_dict[var[4:]]
        dsi[var].attrs["description"] = description_dict[var[4:]]
        dsi[var].attrs["long_name"] = long_name_dict[var[:4]]
        dsi[var].attrs["coordinates"] = "lat lon"
        dsi[var].attrs["units"] = "kg m-2 s-1"

        dsi.attrs['history'] = f"[{datetime.datetime.now()}] Computation of freezing rain with algorithm {alg_dict[var[4:]]}\n"
        click.echo(f"Outputting netcdf to {var}_{sim}_{an}_dg.nc")
        comp = dict(zlib=True, complevel=6, shuffle=True, chunksizes=dsi[var].data.chunksize, dtype='float32')
        encoding = {var: comp for var in dsi.data_vars}
        tasks.append(dsi.to_netcdf(f"{var}_{sim}_{an}_dg.nc", encoding=encoding, compute=False, format='NETCDF4_CLASSIC'))

    click.echo('On calcule et on écrit.')
    dask.compute(tasks)

    try:
        client.close()
    except TimeoutError:
        pass


if __name__ == '__main__':
    verglas_diag()
