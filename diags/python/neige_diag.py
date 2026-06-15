#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
neige_diag
==========
Snow "storm" diagnostic. 

Compute the number of days with fallen snow above a specified threshold (in liquid water equivalent thickness).

The code first converts prsn from kg m-2 s-1 to mm day-1.
Then the number of days with a SWE above a specified threshold are counted and outputed to a netcdf file

Ouranos has not yet publied any research papers using this diagnostic.

Author: Christoper McCray, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
import click
import datetime
import os
import xarray as xr
import xclim as xc
import numpy as np
import dask
from dask.distributed import Client
import logging


logger = logging.getLogger(__name__)
xc.set_options(as_dataset=True, keep_attrs=True)


@click.command()
@click.argument("in_dir", type=click.Path(exists=True))
@click.argument("sim", type=str)
@click.option("--thresh", type=float, multiple=True, help="Snow fall threshold(s) (in lwe mm/d)")
@click.option("-W", "--workers", type=int, nargs=2, default=(6, 3), help="Number of workers and threads for the dask client")
def get_events_geq_n(in_dir, sim, thresh, workers):
    """
    Computes the daily snow flux prsn and computes the number of snow events with SWE >= X mm. 10 mm SWE is aprox. 10 cm of snow
    
    IN_DIR : the series root folder of the simulation using the SAC structure.
    SIM : Three letter code identifying the simulation.
    """
    date = datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    jobs = {}

    client = Client(n_workers=workers[0], threads_per_worker=workers[1])
    click.echo(f"Dask travaille sur : {client.dashboard_link}")

    thresh = thresh or [1, 5, 10, 15, 20, 30]

    in_files = f"{in_dir}/*/prsn_*.nc"
    ds = xr.open_mfdataset(
        in_files,
        chunks={"rlat": 50, "rlon": 50},
        parallel=True,
        coords="minimal",
        data_vars="minimal",
        compat="override",
        drop_variables=["time_bnds"],
        engine="h5netcdf",
    )

    # Get daily prsn
    tchunk = {"noleap": 365 * 4, "360_day": 360 * 4}.get(ds.time.dt.calendar, 365 * 4 + 1)
    prsn_daily = ds.prsn.resample(time="1D").mean().transpose("time", "rlat", "rlon").chunk(time=tchunk)

    # Save in 5-year blocks according to CORDEX specs
    years = np.unique(ds.time.dt.year.data)
    prev_ind = -1
    for y in range(0, len(years)):
        if years[y] % 5 == 0 or y == len(years) - 1:
            ind = y
            list_years = years[prev_ind + 1 : ind + 1]
            prsn_5yr = prsn_daily.sel(time=prsn_daily.time.dt.year.isin(list_years))

            # Generate attrs
            ds_prsn_5yr = prsn_5yr.to_dataset(name="prsn")
            ds_prsn_5yr.attrs = ds.attrs
            if 'MONCOURRIEL' in os.environ:
                ds_prsn_5yr.attrs["contact"] = os.environ['MONCOURRIEL']
            ds_prsn_5yr.attrs["creation_date"] = date
            # Save to netcdf
            click.echo(f"Will write to prsn_{sim}_{list_years[0]}-{list_years[-1]}_dg.nc")
            jobs[y] = ds_prsn_5yr.to_netcdf(
                f"prsn_{sim}_{list_years[0]}-{list_years[-1]}_dg.nc",
                compute=False,
                encoding={"prsn": {"zlib": True, "complevel": 6, "chunksizes": (250, 50, 50)}},
                format="NETCDF4_CLASSIC",
            )
            prev_ind = ind

    # Compute days above thresholds
    prswe_daily = xc.core.units.convert_units_to(prsn_daily, "mm/d")

    ind = xc.core.indicator.ResamplingIndicator(
        identifier="prswe_days_above",
        realm="atmos",
        units="days",
        compute=xc.indices.generic.count_occurrences,
        input={"data": "pr"},
        parameters={"op": ">="},
        missing="skip",
    )

    for seuil in thresh:
        varname = f"prsn_days_above_{seuil}mm"
        ds_out = (
            ind(pr=prswe_daily, freq="MS", threshold=f"{seuil} mm/d").chunk(time=-1).rename(prswe_days_above=varname)
        )
        # Gestion attributs
        if 'MONCOURRIEL' in os.environ:
            ds_out.attrs["contact"] = os.environ['MONCOURRIEL']
        ds_out.attrs["creation_date"] = date
        ds_out[varname].attrs.update(
            threshold=f"{seuil} mm",
            long_name=f"Days with snowfall water equivalent of at least {seuil} mm",
            description=f"Days with snowfall water equivalent greater than or equal to {seuil} mm",
        )
        click.echo(f"Will write to prsn_days_above_{seuil}mm_{sim}_{years[0]}-{years[-1]}_dg.nc")
        jobs[seuil] = ds_out.to_netcdf(
            f"prsn_days_above_{seuil}mm_{sim}_{years[0]}-{years[-1]}_dg.nc",
            encoding={
                varname: {
                    "chunksizes": (250, 50, 50),
                    "complevel": 3,
                    "shuffle": True,
                    "zlib": True,
                    "dtype": "float",
                }
            },
            compute=False,
            format="NETCDF4_CLASSIC",
        )

    dask.compute(jobs)


if __name__ == "__main__":
    get_events_geq_n()
