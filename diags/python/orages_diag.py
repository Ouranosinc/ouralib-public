#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
orages_diag
===========
Storm diagnostics.

Binary indicators indicating the presence of convective storms based on the shear, CAPE and, optionnally, the convective precipitation.

Ouranos has not yet publied any research papers using this diagnostic.

References:
    Taszarek, M., Allen, J.T., Marchio, M. et al. Global climatology and trends in convective environments from ERA5 and rawinsonde data. npj Clim Atmos Sci 4, 35 (2021). https://doi.org/10.1038/s41612-021-00190-x
Author: Christoper McCray, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
import click
import dask
from dask.diagnostics import ProgressBar
import datetime
import os
from pathlib import Path
from numba import float32, float64, guvectorize
import numpy as np
import xarray as xr
import xclim as xc


@click.command()
@click.argument("in_dir", type=click.Path(exists=True))
@click.argument("inv_dir", type=click.Path(exists=True))
@click.argument("an", type=str)
@click.argument("sim", type=str)
@click.option("--prc_thresh", default=0.125, type=float, show_default=True, help="Minimum convective precipitation, in mm/3h.")
@click.option("--cape_thresh", default=150, type=float, show_default=True, help='Minimum CAPE value, in J/kg.')
@click.option("--bs06_thresh", default=10, type=float, show_default=True, help='Minimum wind shear between 6 km and 10 m, in m/s.')
@click.option("--wmaxshear_thresh", default=500, type=float, show_default=True, help='Minimum wmaxshear, in m2/s2.')
def output_convective_params_and_indicators(
    in_dir,
    inv_dir,
    an,
    sim,
    prc_thresh=0.125,  # mm/3h
    cape_thresh=150,  # J/kg
    bs06_thresh=10,  # m/s
    wmaxshear_thresh=500,  # m2/s2
):
    """
    Computes convective parameters and thunderstorm indicators.

    ARGUMENTS
    =========
    IN_DIR : the series root folder of the simulation using the SAC structure.
    INV_DIR : the fixed fields folder of the simulation
    AN : The year on which to compute
    SIM : Three letter code identifying the simulation.

    OUTPUTS
    =======
    The convective paramters computed are:
        bs06: Shear between surface (winds at 10m) and 6km, computed from an interpolation of 3D winds.
        wmaxshear: bs06 * sqrt(2*cape)
    And the binary indicators are:
        thunderstorm
        severe
        thunderstorm_noprc
        severe_noprc
    """
    output_jobs = []
    date = datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")

    # Gather needed vars in a single monthly dataset
    ds_in = single_inputs_dataset(Path(in_dir), Path(inv_dir), an, sim)
    # Compute parameters and output to zarr
    z_agl = ds_in["zg"] - ds_in["orog"]

    us = ds_in["uas"]
    vs = ds_in["vas"]
    u = ds_in["ua"]
    v = ds_in["va"]

    u_6000 = xr.apply_ufunc(
        interp_1d_np,
        z_agl,
        u,
        6000.0,
        input_core_dims=[["plev"], ["plev"], []],  # Interpolate along 'plev'
        output_core_dims=[[]],  # Scalar output (plev disappears)
        dask="parallelized",  # Works with Dask
        output_dtypes=[np.float32],  # Keep original dtype
    )

    v_6000 = xr.apply_ufunc(
        interp_1d_np,
        z_agl,
        v,
        6000.0,
        input_core_dims=[["plev"], ["plev"], []],
        output_core_dims=[[]],
        dask="parallelized",
        output_dtypes=[np.float32],
    )

    # Calculate the shear
    # Add the shear as a new variable to the dataset
    ds_in = ds_in.assign(bs06=np.sqrt((u_6000 - us) ** 2 + (v_6000 - vs) ** 2))
    ds_in = ds_in.assign(wmaxshear=np.sqrt(2 * ds_in["cape"]) * ds_in["bs06"])

    # Define attrs for params
    param_description_dict = {
        "bs06": "0–6 km above ground level bulk wind difference (shear) calculated using winds at 10 m and winds on pressure levels interpolated to 6 km above ground level",
        "wmaxshear": "bs06 multipled by the square root of 2*cape (Taszarek et al. 2017)",
    }
    param_units_dict = {"bs06": "m s-1", "wmaxshear": "m2 s-2"}

    for var, da in ds_in[["bs06", "wmaxshear"]].data_vars.items():
        ds = da.rename(var).to_dataset(promote_attrs=True)
        if 'MONCOURRIEL' in os.environ:
            ds.attrs["contact"] = os.environ['MONCOURRIEL']
        ds.attrs["creation_date"] = date
        ds[var].attrs["description"] = param_description_dict[var]
        ds[var].attrs["units"] = param_units_dict[var]

        # Output params to netcdf file
        click.echo(f"Will write parameter netcdf to {var}_{sim}_{an}_dg.nc")
        # click.echo(ds)
        compression = dict(zlib=True, complevel=6)
        encoding = {var: compression for var in ds.data_vars}
        output_jobs.append(
            ds.to_netcdf(f"{var}_{sim}_{an}_dg.nc", encoding=encoding, compute=False)
        )

    # Calculate indicators
    # Taszarek et al. 2021 indicators

    thunder_mask_noprc = ds_in["cape"] > cape_thresh
    severe_mask_noprc = (
        (ds_in["cape"] > cape_thresh)
        & (ds_in["bs06"] > bs06_thresh)
        & (ds_in["wmaxshear"] > wmaxshear_thresh)
    )
    thunder_mask = thunder_mask_noprc & (ds_in["prc"] > prc_thresh)
    severe_mask = severe_mask_noprc & (ds_in["prc"] > prc_thresh)

    # Convert boolean masks to 0 and 1 integers
    inds = {
        "thunderstorm": thunder_mask.astype(np.uint8),
        "severe": severe_mask.astype(np.uint8),
        "thunderstorm_noPrc": thunder_mask_noprc.astype(np.uint8),
        "severe_noPrc": severe_mask_noprc.astype(np.uint8),
    }

    # Define attrs for indicators
    ind_long_name_dict = {
        "thunderstorm": "Thunderstorm indicator",
        "severe": "severe Thunderstorm indicator",
        "thunderstorm_noPrc": "Thunderstorm indicator - no precipitation criteria",
        "severe_noPrc": "Severe thunderstorm indicator - no precipitation criteria",
    }
    ind_description_dict = {
        "thunderstorm": f"Binary indicator (1/0) of a thunderstorm environment when cape > {cape_thresh} J/kg and prc > {prc_thresh} mm/3h (Taszarek et al. 2021)",
        "severe": f"Binary indicator (1/0) of a severe convective thunderstorm prone environment when cape > {cape_thresh} J/kg, BS06 > {bs06_thresh} m/s, WMAXSHEAR > {wmaxshear_thresh} m2/m2, and prc > {prc_thresh} mm/3h (Taszarek et al. 2021)",
        "thunderstorm_noPrc": f"Binary indicator (1/0) of a thunderstorm environment when cape > {cape_thresh} J/kg (Taszarek et al. 2021)",
        "severe_noPrc": f"Binary indicator (1/0) of a severe convective thunderstorm prone environment when cape > {cape_thresh} J/kg, BS06 > {bs06_thresh} m/s, and WMAXSHEAR > {wmaxshear_thresh} m2/m2 (Taszarek et al. 2021)",
    }

    for var, da in inds.items():
        ds = da.rename(var).to_dataset(promote_attrs=True)
        if 'MONCOURRIEL' in os.environ:
            ds.attrs["contact"] = os.environ['MONCOURRIEL']
        ds.attrs["creation_date"] = date
        ds[var].attrs["description"] = ind_description_dict[var]
        ds[var].attrs["long_name"] = ind_long_name_dict[var]
        ds[var].attrs["units"] = "1"
        compression = dict(zlib=True, complevel=6)
        encoding = {var: compression for var in ds.data_vars}

        # Output indicators to netcdf file
        click.echo(f"Will write parameter netcdf to {var}_flag_{sim}_{an}_dg.nc")
        # click.echo(ds)
        output_jobs.append(
            ds.to_netcdf(f"{var}_flag_{sim}_{an}_dg.nc", encoding=encoding, compute=False)
        )

    click.echo(f"On écrit tout. ({len(output_jobs)} fichiers)")
    with ProgressBar():
        dask.compute(output_jobs)


@guvectorize(
    [(float64[:], float64[:], float64, float32[:])], "(p), (p), () -> ()", nopython=True
)
def interp_1d_np(h, var, target_height, out):
    """Vectorized interpolation using numpy"""
    # Reverse if heights are descending
    if h[0] > h[-1]:
        h = h[::-1]
        var = var[::-1]

    if target_height <= h[0]:
        out[0] = var[0]
    elif target_height >= h[-1]:
        out[0] = var[-1]
    else:
        out[0] = np.interp(target_height, h, var)


def single_inputs_dataset(in_dir, inv_dir, yyyy, sim):
    """output single dataset containing variables needed for thunderstorm indicators

    Parameters
    ==========
    in_dir: Path
        Path to input files (series)
    inv_dir: Path
        Path to invariant fields.
    yyyy: string
        Year e.g. 1995.
    sim: string
        Simulation code e.g. cak.

    Returns
    =======
    ds: xr.Dataset
        Dataset containing merged variables.
    """
    click.echo("Opening datasets")

    paths_3h = [in_dir / f"{yyyy}" / f"{var}_{sim}_{yyyy}_se.nc" for var in ["ua", "va", "zg"]]
    ds3h = xr.open_mfdataset(
        paths_3h,
        chunks={'time': -1, 'rlat': 150, 'rlon': 150, 'plev': -1},
        parallel=True,
        coords='minimal', data_vars='minimal', compat='override',
        drop_variables=["height", "bnds", "time_bnds"],
    )

    dscape = xr.open_dataset(
        in_dir / f"{yyyy}" / f"cape_{sim}_{yyyy}_se.nc",
        chunks={'time': -1, 'rlat': 150, 'rlon': 150},
        drop_variables=["height", "bnds", "time_bnds"],
    )

    paths_1h = [in_dir / f"{yyyy}" / f"{var}_{sim}_{yyyy}_se.nc" for var in ["uas", "vas"]]
    ds1h = xr.open_mfdataset(
        paths_1h,
        chunks={'time': -1, 'rlat': 150, 'rlon': 150},
        parallel=True,
        coords='minimal', data_vars='minimal', compat='override',
        drop_variables=["height", "bnds", "time_bnds"],
    )

    # Add orography
    dsorog = xr.open_dataset(inv_dir / f"orog_{sim}_fx.nc")

    # Calculate precipitation totals from hourly rates
    dsprc = xr.open_dataset(
        in_dir / f"{yyyy}" / f"prc_{sim}_{yyyy}_se.nc",
        chunks={'time': -1, 'rlat': 150, 'rlon': 150},
        drop_variables=["height", "bnds", "time_bnds"],
    )
    dsprc = (
        xc.core.units.rate2amount(dsprc.prc, out_units="mm")
        .resample(time='3h').sum()
        .chunk(time=-1)
        .rename('prc')
        .to_dataset()
    )

    ds = xr.merge([ds3h, dscape, ds1h, dsorog, dsprc], join='inner', compat='override')

    click.echo("Datasets opened")
    return ds


if __name__ == "__main__":
    output_convective_params_and_indicators()
