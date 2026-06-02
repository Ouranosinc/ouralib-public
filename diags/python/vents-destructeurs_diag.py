#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
vents-destructeurs_diag
============
Function to compute three indices related to strong gusts and winds:
1) The number of hours with gusts exceeding a specified threshold.
2) The number of days with maximum gusts exceeding a specified threshold.
3) The number of hours with surface winds exceeding a (different) specified threshold.

Ouranos has not yet publied any research papers using this diagnostic.

Author: Olivier Asselin, Ouranos
License: Apache 2.0
Contact: asselin.olivier@ouranos.ca
"""
import click
import datetime
import os
from pathlib import Path
import xarray as xr
import xclim as xc
import numpy as np
import dask
from dask.distributed import Client
import logging


logger = logging.getLogger(__name__)
xc.set_options(as_dataset=True)
xr.set_options(keep_attrs=True)


@click.command()
@click.argument("in_dir", type=click.Path(exists=True))
@click.argument("sim", type=str)
@click.option(
    "--thresh_gust",
    type=float,
    multiple=True,
    default=[50, 70, 90],
    show_default=True,
    help="Gust threshold(s) in km/h.",
)
@click.option(
    "--thresh_wind",
    type=float,
    multiple=True,
    default=[30, 40, 50],
    show_default=True,
    help="Wind threshold(s) in km/h.",
)

@click.option("-W", "--workers", type=int, nargs=2, default=(10, 3))
def get_gusts_and_winds_above(in_dir, sim, thresh_gust, thresh_wind, workers):
    
    date = datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")

    jobs = []

    mem_limit = f"{80 / workers[0]:.0f} GB"
    client = Client(n_workers=workers[0], threads_per_worker=workers[1], memory_limit=mem_limit)
    click.echo(f"Dask travaille sur : {client.dashboard_link}")

    in_file_gust = sorted(Path(in_dir).rglob(f'wgs10m_{sim}_*_se.nc'))
    in_file_wind = sorted(Path(in_dir).rglob(f'sfcWind_{sim}_*_se.nc'))

    if len(in_file_gust) == 0:
        # pour gere le nouveau nom
        in_file_gust = sorted((Path(in_dir) / 'series').rglob(f'wsgs_{sim}_*_se.nc'))
        var_gust='wsgs'
    else:
        var_gust='wgs10m'
        
    ds_gust = xr.open_mfdataset(
        in_file_gust,
        parallel=True,
        chunks={},
        coords="minimal",
        data_vars="minimal",
        compat="override",
        drop_variables=["time_bnds"],
        engine="h5netcdf",
    )
    ds_gust = ds_gust.chunk(time=xr.groupers.TimeResampler('YS'))


    ds_wind = xr.open_mfdataset(
        in_file_wind,
        parallel=True,
        chunks={},
        coords="minimal",
        data_vars="minimal",
        compat="override",
        drop_variables=["time_bnds"],
        engine="h5netcdf",
    )
    ds_wind = ds_wind.chunk(time=xr.groupers.TimeResampler('YS'))

    #Fix for some MRCC6 runs
    ds_gust['time'] = ds_gust.time.dt.round('s')
    ds_wind['time'] = ds_wind.time.dt.round('s')

    #Retrieve gust time series and get daily max
    gust_daily_max = ds_gust[var_gust].resample(time="1D").max()
    
   
    #ind1==Number of hours with gusts exceeding {threshold}
    ind1 = xc.core.indicator.ResamplingIndicator(
        identifier="gust_counts_above",
        realm="atmos",
        units="hours",
        compute=xc.indices.generic.count_occurrences,
        long_name="Hours with gusts exceeding {threshold}",
        description="Number of hours with gusts exceeding {threshold}",
        input={"data": "wsgsmax"},
        parameters={"op": ">="},
        missing="skip",
    )

    #ind2==Number of days with maximum gust exceeding {threshold}
    ind2 = xc.core.indicator.ResamplingIndicator(
        identifier="gust_days_above",
        realm="atmos",
        units="days",
        compute=xc.indices.generic.count_occurrences,
        long_name="Days with max gust exceeding {threshold}",
        description="Number of days with maximum gust exceeding {threshold}",
        input={"data": "wsgsmax"},
        parameters={"op": ">="},
        missing="skip",
    )

    #ind3==Number of hours with surface winds exceeding {threshold}
    ind3 = xc.core.indicator.ResamplingIndicator(
        identifier="wind_counts_above",
        realm="atmos",
        units="hours",
        compute=xc.indices.generic.count_occurrences,
        long_name="Hours with surface winds exceeding {threshold}",
        description="Number of hours with surface winds exceeding {threshold}",
        input={"data": "sfcWind"},
        parameters={"op": ">="},
        missing="skip",
    )

    for seuil in thresh_gust:

        ##############
        #Indicateur 1#
        ##############    

        varname_ind1  = f"wsgs_hours_above_{seuil:g}kmh"
        filename_ind1 = f"{varname_ind1}_{sim}_dg.nc"
        
        ds_out_ind1 = (
            ind1(wsgsmax=var_gust, freq="MS", threshold=f"{seuil} km/h", ds=ds_gust)
            .chunk(time=-1)
            .rename(gust_counts_above=varname_ind1)
        )

        # Gestion attributs
        if 'MONCOURRIEL' in os.environ:
            ds_out_ind1.attrs["contact"] = os.environ['MONCOURRIEL']
        ds_out_ind1.attrs["contact"] = contact
        ds_out_ind1.attrs["creation_date"] = date
        ds_out_ind1[varname_ind1].attrs.update(
            threshold=f"{seuil:g} km/h",
        )

        jobs.append(ds_out_ind1.to_netcdf(
                    filename_ind1,
                    encoding={
                        varname_ind1: {
                            "chunksizes": (365, 100, 100),
                            "complevel": 3,
                            "shuffle": True,
                            "zlib": True,
                            "dtype": "float",
                        }
                    },
                    compute=False,
                    format="NETCDF4_CLASSIC",
                )
        )

        ##############
        #Indicateur 2#
        ##############

        varname_ind2  = f"wsgs_max_days_above_{seuil:g}kmh"
        filename_ind2 = f"{varname_ind2}_{sim}_dg.nc"
        ds_out_ind2 = (
            ind2(wsgsmax=gust_daily_max, freq="MS", threshold=f"{seuil} km/h")
            .chunk(time=-1)
            .rename(gust_days_above=varname_ind2)
        )

        # Gestion attributs
        if 'MONCOURRIEL' in os.environ:
            ds_out_ind2.attrs["contact"] = os.environ['MONCOURRIEL']
        ds_out_ind2.attrs["creation_date"] = date
        ds_out_ind2[varname_ind2].attrs.update(
            threshold=f"{seuil:g} km/h",
        )

        jobs.append(ds_out_ind2.to_netcdf(
                    filename_ind2,
                    encoding={
                        varname_ind2: {
                            "chunksizes": (365, 100, 100),
                            "complevel": 3,
                            "shuffle": True,
                            "zlib": True,
                            "dtype": "float",
                        }
                    },
                    compute=False,
                    format="NETCDF4_CLASSIC",
                )
        )
        
        
    for seuil in thresh_wind:

        ##############
        #Indicateur 3#
        ##############    

        varname_ind3  = f"sfcWind_hours_above_{seuil:g}kmh"
        filename_ind3 = f"{varname_ind3}_{sim}_dg.nc"
        
        ds_out_ind3 = (
            ind3(sfcWind='sfcWind', freq="MS", threshold=f"{seuil} km/h", ds=ds_wind)
            .chunk(time=-1)
            .rename(wind_counts_above=varname_ind3)
        )

        # Gestion attributs
        if 'MONCOURRIEL' in os.environ:
            ds_out_ind3.attrs["contact"] = os.environ['MONCOURRIEL']
        ds_out_ind3.attrs["creation_date"] = date
        ds_out_ind3[varname_ind3].attrs.update(
            threshold=f"{seuil:g} km/h",
        )

        jobs.append(ds_out_ind3.to_netcdf(
                    filename_ind3,
                    encoding={
                        varname_ind3: {
                            "chunksizes": (365, 100, 100),
                            "complevel": 3,
                            "shuffle": True,
                            "zlib": True,
                            "dtype": "float",
                        }
                    },
                    compute=False,
                    format="NETCDF4_CLASSIC",
                )
         )
        
    dask.compute(*jobs)
    
if __name__ == "__main__":
    get_gusts_and_winds_above()
