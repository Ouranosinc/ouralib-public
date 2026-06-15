#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
tempetes
========
Functions for preparing datasets before finding cyclones with tempestextremes

The code uses the `scipy.ndimage.gaussian_filter` function to apply the smoothing operation.
The smoothing operation is parallelizable using `dask` and `xarray.apply_ufunc`.

Python functions:
- `smooth_data`: Applies the smoothing operation to the dataset.
   It calculates the appropriate window size for the smoothing operation based on the provided window size in kilometers and the mean grid spacing in the dataset.
- `calculate_mean_dx_dy`: Calculates the mean grid spacing in the dataset.
- `get_bbox` : Gets the bounding box in a datasets native coordinates after removing a "halo" on each side.

CLI entries:
- `smooth_dataset`
- `extract_windspeed`
- `bbox`
- `fix_node_coords`
- `stitch2nc`
See their docs.

Author: Christoper McCray, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
import click
from datetime import datetime
import dask
from dask.distributed import Client
from dask.diagnostics import ProgressBar
import os
from pathlib import Path
from typing import Optional
import logging


import cf_xarray as cfxr  # noqa
from cartopy.crs import RotatedPole, PlateCarree
import numpy as np
import pandas as pd
from metpy.calc import lat_lon_grid_deltas
from scipy import ndimage
import xarray as xr

logger = logging.getLogger(__name__)


def get_coord_names(ds: xr.Dataset):
    """Extract the longitude, latitude, X and Y coordinate names."""
    lon = ds.cf["longitude"].name
    lat = ds.cf["latitude"].name
    if "X" in ds.cf:
        # Necessaire quand l'axe X n'est nécessairement la longitude
        # ex: rotated_pole
        X = ds.cf["X"].name
        Y = ds.cf["Y"].name
    else:
        X = lon
        Y = lat
    return lon, lat, X, Y


def calculate_mean_dx_dy(ds: xr.Dataset):
    """
    Calculate the area-weighted dx/dy for the dataset in meters.

    Parameters
    ==========
    ds: xarray.Dataset or xarray.DataArray
        Input dataset containing longitude and latitude coordinates.

    Returns
    =======
    dx: xarray.DataArray
        The grid spacing in the x (longitude) direction.
    dy: xarray.DataArray
        The grid spacing in the y (latitude) direction.
    dx_mean: float
        The area-weighted mean grid spacing in the x direction.
    dy_mean: float
        The area-weighted mean grid spacing in the y direction.

    See also
    ========
    metpy.calc.lat_lon_grid_deltas
    """
    lon_var, lat_var, _, _ = get_coord_names(ds)
    dx, dy = lat_lon_grid_deltas(ds[lon_var], ds[lat_var])

    # Remove one x/y so dx and dy are same size for Area calculation
    dx = abs(dx[:-1, :])
    dy = abs(dy[:, :-1])
    areas = (dx * dy).magnitude
    areas[areas < 0] = 0

    logger.debug(f"dx (lon) min/max: {dx.min()} / {dx.max()}")
    logger.debug(f"dy (lat) min/max: {dy.min()} / {dy.max()}")
    dx_mean = (dx * areas / areas.sum()).sum().magnitude
    dy_mean = (dy * areas / areas.sum()).sum().magnitude
    return dx.magnitude, dy.magnitude, dx_mean, dy_mean


def smooth_data(
    da: xr.DataArray,
    window_km: float,
    global_regional: str = "regional",
    filter_type: str = "gaussian",
    sigma_gaussian: float = 8,
    out_suffix: str = "smoothed",
):
    """
    Smooth a variable by filtering with a convolution filter.

    Parameters
    ==========
    da: xr.DataArray
        Input variable to smooth. CF conventions are required to find the coordinates.
    window_km: float
        Radius of the smoothing kernel in km
    global_region: {'global', 'regional'}
        Whether the data is a global or regional dataset.
    filter_type : {'gaussian', 'uniform'}
        Filter type.
    sigma_gaussian: float
        For the Gaussian filter type, the standard deviation of the kernel shape, in km.
    out_suffix: str
        A suffix added to the variable name in the output.

    See also
    ========
    scipy.ndimage.gaussian_filter
    scipy.ndimage.uniform_filter
    """
    lon_var, lat_var, lon_coord, lat_coord = get_coord_names(da)

    # Calculer dx/dy pour le nombre de points de grille de la fenêtre
    dx, dy, dx_mean, dy_mean = calculate_mean_dx_dy(da)

    x_radius = int(window_km / (dx_mean / 1000.0))  # east-west window in n gridpoints
    y_radius = int(window_km / (dy_mean / 1000.0))  # north-south window in n gridpoints
    filter_size = (y_radius, x_radius)
    logger.debug(f"x: {x_radius} / y: {y_radius} grid points")
    if global_regional == "global":
        # filter_mode = ('reflect', 'wrap')
        filter_mode = ("nearest", "wrap")
    elif global_regional == "regional":
        # filter_mode = ('reflect', 'reflect')
        filter_mode = ("nearest", "nearest")
    logger.debug(f"Mode for borders: {filter_mode}")

    # New version with apply_ufunc
    kwargs = dict(
        x_radius=x_radius, y_radius=y_radius, filter_type=filter_type, filter_mode=filter_mode, sigma=sigma_gaussian
    )

    if filter_type == "uniform":
        kwargs = {
            "size": filter_size,
            "mode": filter_mode,
        }
        func = ndimage.uniform_filter
        filter_attr = (
            f"scipy.ndimage.uniform_filter spatial filter, {window_km} km radius "
            f"[{x_radius} points in x, {y_radius} points in y], borders mode {filter_mode[0]} in x, {filter_mode[1]} in y"
        )
    elif filter_type == "gaussian":
        kwargs = {"sigma": sigma_gaussian, "radius": filter_size, "mode": filter_mode}
        func = ndimage.gaussian_filter
        filter_attr = (
            f"scipy.ndimage.gaussian_filter spatial filter, sigma = {sigma_gaussian}, {window_km}km radius "
            f"[{x_radius} points in x, {y_radius} points in y], borders mode {filter_mode[0]} in x, {filter_mode[1]} in y"
        )
    else:
        raise ValueError("filter_type must be one of 'gaussian' or 'uniform'")

    da_smoothed = xr.apply_ufunc(
        func,
        da,
        input_core_dims=[[lat_coord, lon_coord]],
        vectorize=True,
        kwargs=kwargs,
        output_core_dims=[[lat_coord, lon_coord]],
        output_dtypes=[da.dtype],
        dask="parallelized",
    )

    # Add metadata etc
    # Copy attributes from original
    da_smoothed.attrs = da.attrs
    da_smoothed.attrs["long_name"] = f"Smoothed {da.attrs['long_name']}"
    history = f"{datetime.now():%a %b %d %H:%M:%S %Y}: variable {da.name} smoothed with {filter_attr}"
    dsout = da_smoothed.rename(f"{da.name}_{out_suffix}").to_dataset()
    dsout.attrs["history"] = history
    return dsout


def get_bbox(
    ds: xr.Dataset,
    halo: Optional[tuple[int, int, int, int]] = None,
) -> tuple[float, float, float, float]:
    """Return the bounding box of a dataset, optionnally removing a number of points on each side.

    This only works in grid coordinate, so "rlon/rlat" for rotated pole grids.

    Parameters
    ==========
    ds: xr.Dataset
        The dataset.
    halo: sequence of 4 integers
        The number of grid cells to remove from the bounding box in the order:
        left/west, right/east, bottom/south, top/north

    Returns
    =======
    xmin, xmax, ymin, ymax : float
        The grid coordinates of a bounding box for the dataset minus the specified halo.
        The coordinate given is an estimate of the grid's edge, so the middle point between
        the two points on each side of the halo's boundary.
    """
    h = halo or [0, 0, 0, 0]

    _, _, X, Y = get_coord_names(ds)

    # sorted just in case the coordinate is not sorted in ascending order
    # happens often with latitude
    X0, X0p, X1p, X1 = sorted(ds[X].values[[h[0], h[0] + 1, -h[1] - 2, -h[1] - 1]])
    Y0, Y0p, Y1p, Y1 = sorted(ds[Y].values[[h[2], h[2] + 1, -h[3] - 2, -h[3] - 1]])
    # We give the approximate middle between the last removed point and the first non-removed.
    Xmin = X0 - (X0p - X0) / 2
    Xmax = X1 + (X1 - X1p) / 2
    Ymin = Y0 - (Y0p - Y0) / 2
    Ymax = Y1 + (Y1 - Y1p) / 2
    return Xmin, Xmax, Ymin, Ymax


@click.group()
def cli():
    pass


@cli.command()
@click.argument("in_file", type=click.Path(exists=True))
@click.argument("out_file", type=click.Path(exists=False))
@click.option("-v", "--var", default=None, help="Variable to smooth. Can be fnferred from the CRCM file name.")
@click.option(
    "--freq",
    default=None,
    type=str,
    help="If required, slice the temporal axis to this frequency. Must be a multiple of hourly ([N]h).",
)
@click.option(
    "--globe",
    is_flag=True,
    help="If the data covers the whole globe. This changes the boundary conditions for the smoother.",
)
@click.option("--levels", default=None, type=str, help="Comma separated list of verical coordinates.")
@click.option("--drop-orig", is_flag=True, help="Drop the original variable from the output.")
@click.option(
    "--per-day", is_flag=True, help="Divide the output with one file per day (_YYYYMMDD added before the extension)"
)
@click.option(
    "--filter-type",
    default="gaussian",
    type=click.Choice(["gaussian", "uniform"]),
    help="Filter type.",
    show_default=True,
)
@click.option("--window", default=400, type=float, help="Window size in km", show_default=True)
@click.option("--suffix", default="smooth", help="Suffix to add to the smoothed variable.", show_default=True)
@click.option("--sigma", default=8, type=float, help="Shape parameter of the gaussian filter.", show_default=True)
@click.option(
    "-W",
    "--workers",
    default=8,
    type=int,
    help="Number of dask threads to use. Will try to chunk the time dimensions with this number if possible.",
    show_default=True,
)
def smooth_dataset(
    in_file, out_file, var, freq, globe, levels, drop_orig, per_day, filter_type, window, suffix, sigma, workers
):
    """Smooth a dataset"""
    click.echo(f"Opening {in_file}")
    time_coder = xr.coders.CFDatetimeCoder(use_cftime=True)
    ds = xr.open_dataset(in_file, chunks={}, decode_times=time_coder)

    _, _, Xname, Yname = get_coord_names(ds)
    ds = ds.chunk({Xname: -1, Yname: -1})

    if var is None:
        var = Path(in_file).stem.split("_")[0]

    if levels:
        click.echo(f"Slicing on {ds.cf['Z'].name} = {levels}")
        ds = ds.sel({ds.cf["Z"].name: levels})

    if freq:
        freq_int = int(freq[:-1])
        ds = ds.sel(time=ds.time.dt.hour % freq_int == 0)

    if np.prod(list(map(len, ds[var].chunks))) == 1 and "time" in ds[var].dims:
        ds = ds.chunk(time=np.ceil(ds.time.size / workers))

    with dask.config.set(num_workers=workers):
        click.echo("Preparing smoothing.")
        dso = smooth_data(
            ds[var],
            window,
            global_regional="global" if globe else "regional",
            filter_type=filter_type,
            sigma_gaussian=sigma,
            out_suffix=suffix,
        )

        if not drop_orig:
            dso = dso.assign({var: ds[var]})

        click.echo(f"Computing and writing {list(dso.data_vars.keys())} to {out_file}.")
        with ProgressBar():
            if per_day:
                out_file = Path(out_file)
                futures = []
                for dt, slc in ds.resample(time="D").groups.items():
                    futures.append(
                        dso.isel(time=slc).to_netcdf(
                            out_file.parent / f"{out_file.stem}_{dt:%Y%m%d}.nc",
                            encoding={var: {"zlib": True, "complevel": 1} for var in dso.data_vars},
                            compute=False,
                        )
                    )
                dask.compute(futures)
            else:
                dso.to_netcdf(
                    out_file, encoding={var: {"zlib": True, "complevel": 1} for var in dso.data_vars}, compute=True
                )


@cli.command()
@click.argument("in_folder", type=click.Path(exists=True))
@click.argument("out_file", type=click.Path(exists=False))
@click.option("--freq", default=None, type=str, help="If required, slice the temporal axis to this frequency.")
@click.option(
    "--levels",
    default="10m,850hPa",
    type=str,
    help="Comma separated list of verical coordinates. Accepts pressure coords (ex: 850hPa) or 10m for the surface.",
)
@click.option(
    "--per-day", is_flag=True, help="Divide the output with one file per day (_YYYYMMDD added before the extension)"
)
@click.option(
    "-W",
    "--workers",
    default=8,
    type=int,
    help="Number of dask threads to use. Will try to chunk the time dimensions with this number if possible.",
    show_default=True,
)
def extract_wind_speed(in_folder, out_file, freq, levels, per_day, workers):
    """Extract the wind speed at different levels and resampling freq."""
    in_folder = Path(in_folder)
    levels = levels.split(",")
    time_coder = xr.coders.CFDatetimeCoder(use_cftime=True)
    with dask.config.set(num_workers=workers):
        out = xr.Dataset()
        if "10m" in levels:
            click.echo(f"Opening uas and vas in {in_folder}")

            uas = xr.open_dataset(list(in_folder.glob("uas_*_se.nc"))[0], chunks={}, decode_times=time_coder).uas
            vas = xr.open_dataset(list(in_folder.glob("vas_*_se.nc"))[0], chunks={}, decode_times=time_coder).vas

            if freq is not None:
                freq_int = int(freq[:-1])
                uas = uas.sel(time=uas.time.dt.hour % freq_int == 0)
                vas = vas.sel(time=vas.time.dt.hour % freq_int == 0)

            out = out.assign(wind_speed_10m=np.sqrt(uas**2 + vas**2))
            levels.remove("10m")

        if levels:
            click.echo(f"Opening ua and va in {in_folder}")
            ua = xr.open_dataset(list(in_folder.glob("ua_*_se.nc"))[0], chunks={}, decode_times=time_coder).ua
            va = xr.open_dataset(list(in_folder.glob("va_*_se.nc"))[0], chunks={}, decode_times=time_coder).va
            if freq is not None:
                ua = ua.sel(time=ua.time.dt.hour % freq_int == 0)
                va = va.sel(time=va.time.dt.hour % freq_int == 0)

            for lvl in levels:
                lvlval = int(lvl[:-3]) * 100
                ual = ua.sel({ua.cf["Z"].name: lvlval}, drop=True)
                val = va.sel({va.cf["Z"].name: lvlval}, drop=True)
                out = out.assign({f"wind_speed_{lvl}": np.sqrt(ual**2 + val**2)})

        click.echo(f"Computing and writing {list(out.data_vars.keys())} to {out_file}.")
        with ProgressBar():
            if per_day:
                out_file = Path(out_file)
                futures = []
                for dt, slc in out.resample(time="D").groups.items():
                    futures.append(
                        out.isel(time=slc).to_netcdf(
                            out_file.parent / f"{out_file.stem}_{dt:%Y%m%d}.nc",
                            encoding={var: {"zlib": True, "complevel": 1} for var in out.data_vars},
                            compute=False,
                        )
                    )
                dask.compute(futures)
            else:
                out.to_netcdf(
                    out_file, encoding={var: {"zlib": True, "complevel": 1} for var in out.data_vars}, compute=True
                )


@cli.command()
@click.argument("in_file", type=click.Path(exists=True))
@click.option("--halo", default=None, nargs=4, type=int)
def bbox(in_file, halo):
    """Retrieve the grid corner coordinates."""
    with xr.open_dataset(in_file) as ds:
        box = get_bbox(ds, halo)
    click.echo(" ".join(map("{:.4f}".format, box)))


@cli.command()
@click.argument("grid_path", type=click.Path(exists=True))
@click.argument("node_file", type=click.File("r"))
@click.argument("out_file", type=click.File("w"))
def fix_node_coords(grid_path, node_file, out_file):
    """Transform node coordinates from grid coordinates to real ones."""
    with xr.open_dataset(grid_path) as ds:
        # lon = ds.cf['longitude'].load()
        # lat = ds.cf['latitude'].load()
        RP = RotatedPole(
            pole_longitude=ds.rotated_pole.grid_north_pole_longitude,
            pole_latitude=ds.rotated_pole.grid_north_pole_latitude,
            central_rotated_longitude=ds.rotated_pole.north_pole_grid_longitude,
        )
        PC = PlateCarree()

    for n, line in enumerate(node_file):
        if line.startswith("#"):
            if n < 2:
                out_file.write(line)
            else:
                continue
        elif len(line) > 20:
            split_line = line.split()
            try:
                rlon = split_line[2]
                rlat = split_line[3]
                lon, lat = PC.transform_point(float(rlon), float(rlat), RP)
            except ValueError as err:
                print(n, line)
                raise err
            lon = format(lon, ".6f")
            lat = format(lat, ".6f")
            new_line = line.replace(rlon, str(lon))
            new_line = new_line.replace(rlat, str(lat))
            out_file.write(new_line)
        else:
            out_file.write(line)


@cli.command()
@click.argument("stitch_file", type=click.Path(exists=True, dir_okay=False))
@click.option(
    "--template",
    "-t",
    type=click.Path(exists=True, dir_okay=False),
    help="NetCDF file from which to read the calendar and the global attributes.",
)
@click.option(
    "--out",
    "-o",
    type=click.Path(exists=False),
    help="NetCDF file to write, or folder where to write cyclones_SIM_START-END_dg.nc",
    required=True,
)
@click.option(
    "--attr",
    "-a",
    type=str,
    help="Global attribute(s) to add to the netCDF. Two elements : key, value, can be repeated.",
    nargs=2,
    multiple=True,
)
@click.option(
    "--compress-by-gathering",
    is_flag=True,
    help="Use CF's compress by gathering method to express the Multi-index nature of track_step x track_id.",
)
def stitch2nc(stitch_file, template, out, attr, compress_by_gathering):
    """Convert the CSV stitch output to netCDF."""
    click.echo(f"Opening {stitch_file}")
    # StitchNode uses ", " as sep (extra space). Default pandas will be ok with numbers, but will not strip the extra space from strings or "nan" values.
    # engine='python' to squash a warning (default engine can't work with multi-char sep)
    df = pd.read_csv(stitch_file, sep=", ", engine="python")
    df["time"] = pd.to_datetime(df[["year", "month", "day", "hour"]])
    df = df.drop(columns=["year", "month", "day", "hour"])
    ds = df.to_xarray().set_coords(["track_id"])

    if template:
        click.echo(f"Getting global attributes and calendar from {template}.")
        dsT = xr.open_dataset(template, chunks={}, drop_variables=["time_bnds"])
        calendar = dsT.time.dt.calendar
        # This line is a bit complicated because xarray < 2024.09.0 has trouble converting the calendar of a non-dimensional coordinate
        # here we have time(index) (instead of time(time) ), so this works around
        ds["time"] = ds.time.copy(
            data=ds[["time"]].swap_dims(index="time").convert_calendar(calendar, use_cftime=True).time.values
        )

        ds.attrs.update(dsT.attrs)
    else:
        logger.warning("Without a template netCDF, we can't ensure the time data is using the proper calendar.")

    if 'MONCOURRIEL' in os.environ:
        ds.attrs["contact"] = os.environ['MONCOURRIEL']
    ds.attrs["creation_date"] = f"{pd.Timestamp.now():%Y-%m-%d}"
    ds.attrs["history"] = (
        f"[{pd.Timestamp.now()}] Computation of cylcone trajectories using TempestExtreme from smoothed psl.\n"
        + ds.attrs.get("history", "")
    )

    # Add user-defined attributes (hopefully containing the parameters!)
    for key, val in attr:
        ds.attrs[key] = val

    click.echo("Adding track_step.")
    # track_step is the index of the step within the trajectory
    # 1 on the first step of each ID
    firsts = ds.track_id.copy(data=np.concatenate([[1], ds.track_id.diff("index")]))
    # just an int range
    arange = ds.track_id.copy(data=np.arange(ds.track_id.size))
    track_step = arange - (arange * firsts).where(firsts > 0).ffill("index").astype(int)
    ds = ds.assign_coords(track_step=track_step)

    if compress_by_gathering:
        click.echo("Compressing multi-index by gathering.")
        crd = xr.Coordinates.from_pandas_multiindex(
            pd.MultiIndex.from_arrays([ds.track_id.values, ds.track_step.values], names=["track_id", "track_step"]),
            "index",
        )
        ds = cfxr.encode_multi_index_as_compress(ds.assign_coords(crd))
        ds.index.attrs.update(long_name="Compressed index into the track_id x track_step product.")
    else:
        ds = ds.drop_vars("index")

    # Variable attributes
    click.echo("Adding attributes to variables.")
    ds.track_step.attrs.update(long_name="Step index within each trajectory")
    ds.track_id.attrs.update(long_name="Trajectory ID")
    ds.i.attrs.update(long_name="Index into the X dimension of the original data")
    ds.j.attrs.update(long_name="Index into the Y dimension of the original data")
    ds.lon.attrs.update(long_name="Longitude of the cyclone's centre", units="degrees_east", standard_name="longitude")
    ds.lat.attrs.update(long_name="Latitude of the cyclone's centre", units="degrees_north", standard_name="latitude")
    ds.psl_smooth.attrs.update(
        long_name="Smoothed air pressure at sea level", units="Pa", standard_name="air_pressure_at_mean_sea_level"
    )
    ds.psl.attrs.update(
        long_name="Air pressure at sea level", units="Pa", standard_name="air_pressure_at_mean_sea_level"
    )
    ds.orog.attrs.update(long_name="Surface altitude", units="m", standard_name="surface_altitude")
    for vv in ds.data_vars.keys():
        if vv.startswith("wind_speed"):
            _, _, height, op, rnge = vv.split("_")
            ds[vv].attrs.update(
                long_name=f"{op.capitalize()} of {height} wind speed in a range of {rnge} around the cyclone's centre.",
                standard_name="wind_speed",
                unnits="m s-1",
            )

    out = Path(out)
    if out.is_dir():
        if not template:
            raise ValueError(
                "If only an output directory is given, a template netcdf is needed to guess the output's name."
            )
        sim = dsT.attrs["ouranos_experiment_name"].strip()
        # There's a slight chance that we do not get the actual range with this technique, but that would be surprising.
        start = ds.time.min().dt.strftime("%Y%m").item()
        end = ds.time.max().dt.strftime("%Y%m").item()
        out = out / f"cyclones_{sim}_{start}-{end}_dg.nc"

    click.echo(f"Writing to {out}.")
    encoding = {v: {"complevel": 6, "zlib": True, "shuffle": True} for v, da in ds.data_vars.items()}
    print(encoding)
    with ProgressBar():
        ds.to_netcdf(out, encoding=encoding)


if __name__ == "__main__":
    cli()
