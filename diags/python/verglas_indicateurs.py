#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
indicateurs de verglas
======================
Freezing rain indicators.

Functions computing annual statistics on freezing rain events.

References:
    McCray, C. D., J. M. Thériault, D. Paquin, and É. Bresson, 2022: Quantifying the Impact of Precipitation-Type Algorithm Selection on the Representation of Freezing Rain in an Ensemble of Regional Climate Model Simulations. J. Appl. Meteor. Climatol., 61, 1107–1122, https://doi.org/10.1175/JAMC-D-21-0202.1.     
Author: Émilie Bresson and Éric Dupuis, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
import click
import dask
from dask.diagnostics import ProgressBar
import locale
import logging
from pathlib import Path

import datetime
import pandas as pd
import xarray as xr
import xclim as xc
from xclim.indices import run_length as xrl
from xclim.core import units as xcu
# To make sure month abbreviation are in english
locale.setlocale(locale.LC_TIME, "en_US")
logger = logging.getLogger(__name__)


def freezing_rain_indicators(
    prfr: xr.DataArray,
    thresh: str = "1 mm/d",
    thresh_intense: str = "10 mm",
    h_gap: int = 6,
    h_long: int = 6,
    date_bounds: tuple[str] | None = None
):
    """Compute freezing indicators.

    This compute the freezing rain indicators, aggregating the time dimension entirely.

    Parameters
    ----------
    prfr: DataArray
        Freezing rain. Should have flux units (mass / (area * time)).
        The sampling rate must be 1 hour or more.
    thresh: str
        The detection threshold (rate or flux) of freezing rain.
    thresh_intense: str
        The minimum accumulation of freezing rain for an event to be considerated "intense".
        Units should in liquid water equivalent thickness (length).
    h_gap: int
        The longest gap without freezing rain within an event.
    h_long: int
        The minimum duration (including gaps) for an event to be considerated "long".
    date_bounds: tuple of date strings (YYYY-MM-DD for example)
        A temporal selection to apply after finding events, but before aggregating the time dimension.
        Useful to consider events crossing the bounds of the period of interest.

    Returns
    -------
    xr.Dataset
        With variables:

        - prfr_total_hours : The total hours of freezing rain, no event filtering is done.
        - prfr_events_longer_{h_long}h : The number of long freezing rain events (longer than `h_long`).
        - prfr_events_above_{thresh_intense} : The number intense freezing rain events (with more than `thresh_intense` lwe ice accumulation)
    """
    date_bounds = date_bounds or (None, None)
    if date_bounds[0] is None:
        start = prfr.indexes['time'][0]
    else:
        start = pd.Timestamp(date_bounds[0])

    m, u = xcu.infer_sampling_units(prfr.time)
    src_freq = (xcu.units.Quantity(m, u) / xcu.units.Quantity(1, 'h')).m
    w_gap = h_gap // src_freq
    w_long = h_long // src_freq

    # Actual accumulation on each time steps
    prfram = xcu.rate2amount(prfr)

    t = xcu.convert_units_to(thresh, prfr, context='hydro')
    # xclim's hydro context is missing the [length] -> [amount] transformation...
    t_intense = (xcu.str2pint('10 mm') * xcu.str2pint("1000 kg m-3")).to(xcu.units2pint(prfram)).m

    # True where freezing rain is detected
    frz_steps = prfr >= t

    # Sum of all hours with freezing rain
    vg_hours = frz_steps.sel(time=slice(*date_bounds)).sum('time') * src_freq

    # Find events. Must end with more than w_gap steps of no rain
    # i.e. w_gap is the longest no-rain gap possible
    # True on such events (including gaps)
    frz_runs = xrl.runs_with_holes(frz_steps, 1, ~frz_steps, w_gap)

    # Find event lengths N. 0 where no events, N on the start of the event, nan on the rest of the event
    frz_rle = xrl.rle(frz_runs, dim='time', index='first')
    # The number of long events
    vg_long = (frz_rle >= w_long).sel(time=slice(*date_bounds)).sum('time')

    # Find event accumulations A. 0 where no events, A on the start of the event, nan on the rest of the event
    frz_rls = xrl.rle(prfram.where(frz_runs, 0), 'time', index='first')
    # The number of intense events
    vg_intense = (frz_rls >= t_intense).sel(time=slice(*date_bounds)).sum('time')

    # Attrs
    if (alg := prfr.attrs.get('algorithms')):
        alg_desc = f"Using freezing rain computed offline according to the {alg} algorithm."
    else:
        alg_desc = f"Using freezing rain computed within the model."
    vg_hours.attrs.update(
        long_name='Number of hours with freezing rain.',
        units="h",
        description=f"Annual number of hours where freezing rain exceeds {thresh}. {alg_desc}"
    )
    vg_long.attrs.update(
        long_name=f'Number of long (>= {h_long}h) freezing rain events',
        units="1",
        description=(
            f"Annual number of long (>= {h_long}h) freezing rain events. "
            f"Events are periods where freezing rain is above or equal to {thresh}. "
            f"Pauses of at most {h_gap}h are allowed within an event. {alg_desc}"
        )
    )
    vg_intense.attrs.update(
        long_name=f'Number of intense (>= {thresh_intense}) freezing rain events',
        units="1",
        description=(
            f"Annual number freezing rain events where the accumulation of liquid water equivalent tickness of freezing rain exceeds {thresh_intense}. "
            f"Events are periods where freezing rain is above or equal to {thresh}. "
            f"Pauses of at most {h_gap}h are allowed within an event. {alg_desc}"
        )
    )
    vname = prfr.name
    out = xr.Dataset({
        f'{vname}_total_hours': vg_hours,
        f'{vname}_events_longer_{h_long}h': vg_long,
        f"{vname}_events_above_{thresh_intense.replace(' ', '')}": vg_intense
    })
    return out.expand_dims(time=[start]).convert_calendar(prfr.time.dt.calendar)


class TimeSpanError(ValueError):
    pass


def get_file_list(series_dir, year, var, prev_dir):
    series_dir = Path(series_dir)
    first_available_year = int(list(sorted(series_dir.glob('????')))[0].stem)
    files = []
    for y in [year - 1, year]:
        if y < first_available_year:
            if prev_dir is None:
                raise TimeSpanError("The time span requested begins before the first available year in the series dir, and we were told to skip this year.")
            root = Path(prev_dir or "")
            if not root.is_dir():
                raise ValueError(
                    "The time span requested begins before the first available year in the series dir, "
                    "but the previous simulation's directory has not been given or can't be found."
                )
        else:
            root = Path(series_dir)
        match = list((root / str(y)).glob(f"{var}_*_{y}_*.nc"))
        if (N := len(match)) != 1:
            raise ValueError(f'{N} files found for variable {var} in folder {root} for year {y}, instead of 1')
        files.append(match[0])
    return files


@click.group()
@click.option('-v', '--verbose', count=True)
def cli(verbose):
    logging.basicConfig()
    if verbose == 1:
        logger.setLevel(logging.INFO)
    elif verbose == 2:
        logger.setLevel(logging.DEBUG)
    else:
        logger.setLevel(logging.ERROR)


@cli.command()
@click.argument("series_dir", type=click.Path(exists=True))
@click.argument("out_file", type=click.Path(exists=False))
@click.argument('year', type=int)
@click.option('--var', type=str, default='prfr', help='The variable (and file prefix) to use as the freezing rain source.', show_default=True)
@click.option('--thresh', default="1 mm/d", type=str, help='The detection threshold for freezing rain.', show_default=True)
@click.option('--thresh-intense', default="10 mm", type=str, help='The threshold of freezing accumulation over which an event is said to be "intense"', show_default=True)
@click.option(
    '--max-gap', default=6, type=int, show_default=True,
    help='The longest pause (in hours) possible within a freezing rain event. Should be a multiple of the data frequency.',
)
@click.option(
    '--thresh-long', default=6, type=int, show_default=True,
    help='The minimum duration (including gaps) of a "long" freezing rain event. Should be a multiple of the data frequency.',
)
@click.option("--prev-sim", default=None, type=str, help="Previous simulation's code (or skip)", show_default=True)
@click.option("--prev-dir", default=None, type=str, help="Path to previous simulation's series dir.", show_default=True)
@click.option("--progress", is_flag=True, help="Show dask's progress bar.")
def compute(series_dir, out_file, year, var, thresh, thresh_intense, max_gap, thresh_long, prev_sim, prev_dir, progress):
    if prev_sim is None or prev_sim == 'skip':
        prev_dir = None

    click.echo(f'Will compute the freezing rain indicators from {year - 1}-08 to {year}-07.')
    try:
        files = get_file_list(series_dir, year, var, prev_dir)
    except TimeSpanError as err:
        click.echo(err)
        exit()

    click.echo(f"Input files : {', '.join(map(str,files))}")

    ds = xr.open_mfdataset(files, chunks={'rlat': 150, 'rlon': 150, 'time': 2 * 365}, coords='minimal', data_vars='minimal', compat='override')
    ds = ds.sel(time=slice(f"{year - 1}-07", f"{year}-08"))
    click.echo('Dataset opened.')
    out = freezing_rain_indicators(ds[var], thresh, thresh_intense, max_gap, thresh_long, date_bounds=(f"{year - 1}-08", f"{year}-07"))
    click.echo('Indicators ready to compute.')
    out.attrs.update(ds.attrs)
    out.attrs['history'] = f"[{datetime.datetime.now()}] Computation of three freezing rain indicators. (xclim-{xc.__version__})\n" + out.attrs.get('history', '')
    out.attrs['creation_date'] = datetime.datetime.now().strftime('%Y-%m-%d')
    out.attrs['frequency'] = "YS-AUG"
    if progress:  # progress makes log files heavy
        ProgressBar().register()
    out_file = Path(out_file).with_suffix('.tmp')
    out.to_netcdf(out_file)
    out_file.rename(out_file.with_suffix('.nc'))


@cli.command()
@click.argument("in_files", nargs=-1, type=click.Path(exists=True))
@click.option("-o", "--out", required=True, type=click.Path(exists=True))
@click.option("-s", "--sim", required=True, type=str)
def stitch(in_files, out, sim):
    click.echo(f'Opening {len(in_files)} files.')
    ds = xr.open_mfdataset(in_files, chunks={}, decode_timedelta=False, use_cftime=xr.coders.CFDatetimeCoder(use_cftime=True)).chunk(time=250)
    start, last = ds.indexes['time'][[0, -1]].values
    time_bounds = f"{start:%Y%m}-{last.year + 1}07"

    tasks = []
    for indname in ds.data_vars.keys():
        pout = Path(out) / f"{indname}_{sim}_{time_bounds}_dg.nc"
        tasks.append(
            ds[[indname]].to_netcdf(
                pout,
                encoding={indname: {'complevel': 6, 'zlib': True, 'shuffle': True, 'dtype': 'float32'}},
                compute=False
            )
        )
        click.echo(f'Will write {pout}')
    with ProgressBar():
        dask.compute(tasks)


if __name__ == '__main__':
    cli()
