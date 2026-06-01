from collections import namedtuple
import click
import pandas as pd
from pathlib import Path
import xarray as xr
import xesmf as xe
import xscen as xs
xr.set_options(keep_attrs=True)


@click.command()
@click.option(
    "-g", "--geophy", help="Fichier géophy de la simulation à faire.", required=True,
    type=click.Path(file_okay=True, dir_okay=False, exists=True, readable=True, path_type=Path)
)
@click.option(
    "--pm", help="Sample PM contenant l'heure voulue", required=True,
    type=click.Path(file_okay=True, dir_okay=False, exists=True, readable=True, path_type=Path)
)
@click.option(
    "--dm", help="Sample DM contenant l'heure voulue", required=True,
    type=click.Path(file_okay=True, dir_okay=False, exists=True, readable=True, path_type=Path)
)
@click.option(
    "-o", "--out", help="Le fichier à écrire",
    type=click.Path(file_okay=True, dir_okay=False, exists=False, writable=True, path_type=Path)
)
@click.option(
    "-t", "--temps", help="Heure et date à donner, au lieu de celles du fichier"
)
@click.option('--mask', is_flag=True, help='Mettre 0 là où URBF est 0.')
def init_teb(geophy, pm, dm, out, temps, mask):
    """Crée un fichier FST pour initialiser teb à partir des Samples d'une autre simulation sans TEB."""
    geo = xr.open_dataset(geophy, engine='fstd', vars=['URBF']).set_coords('rotated_pole')
    if mask:
        maskH = (geo.URBF > 0)
    else:
        maskH = geo.URBF.notnull()

    attrs = dict(etiket='CONST', grid_mapping='crs')
    ds_consts = xr.Dataset(coords=geo.coords).rename(rotated_pole='crs')
    ds_consts = ds_consts.assign(
        SARD=xr.where(maskH, 0.25, 0).assign_attrs(**attrs),
        SARF=xr.where(maskH, 0.25, 0).assign_attrs(**attrs),
        SDRD=xr.where(maskH, 500, 0).assign_attrs(**attrs),
        SDRF=xr.where(maskH, 300, 0).assign_attrs(**attrs),
        SERD=xr.where(maskH, 1, 0).assign_attrs(**attrs),
        SERF=xr.where(maskH, 1, 0).assign_attrs(**attrs),
        SSRD=xr.where(maskH, 268, 0).assign_attrs(**attrs),
        SSRF=xr.where(maskH, 268, 0).assign_attrs(**attrs),
        STRD=xr.where(maskH, 268, 0).assign_attrs(**attrs),
        STRF=xr.where(maskH, 273.15, 0).assign_attrs(**attrs),
        SWRD=xr.where(maskH, 0, 0).assign_attrs(**attrs),
        SWRF=xr.where(maskH, 0, 0).assign_attrs(**attrs),
        TBLD=xr.where(maskH, 297, 0).assign_attrs(**attrs),
        WSRD=xr.where(maskH, 0, 0).assign_attrs(**attrs),
        WSRF=xr.where(maskH, 0, 0).assign_attrs(**attrs),
    )

    dsdm = xr.open_dataset(dm, engine='fstd', vars=['HU', 'TT']).set_coords('rotated_pole').isel(time=0)
    if temps:
        time = pd.Timestamp(temps)
    else:
        time = dsdm.time.values
    dsdm = dsdm.drop_vars('time')
    dspm = xr.open_dataset(pm, engine='fstd', vars=['TG', 'SD']).set_coords('rotated_pole').isel(time=0, drop=True)


    # SD=(dspm.SD * 0).rename(sfctype='sfclevel6').assign_coords(sfclevel6=[1, 2, 3, 4, 5, 6, 7]).assign_attrs(grid_mapping='crs_L').sel(sfclevel6=6)
    ds_convs = xr.Dataset()
    TTk = (dsdm.TT + 273.15).squeeze('level', drop=True)
    ds_convs = ds_convs.assign(
        # SD=SD,
        QCAN=dsdm.HU.squeeze('level', drop=True).assign_attrs(etiket='fromHU', grid_mapping='crs_L'),
        TCAN=TTk.assign_attrs(etiket='fromTT', grid_mapping='crs_L'),
        TIRD=dspm.TG.assign_attrs(etiket='fromTG', grid_mapping='crs_L'),
        TLRD=dspm.TG.expand_dims(sfclevel3=[1, 2, 3]).assign_attrs(etiket='fromTG', grid_mapping='crs_L'),
        TLRF=TTk.expand_dims(sfclevel3=[1, 2, 3]).assign_attrs(etiket='fromTT', grid_mapping='crs_L'),
        TLWL=TTk.expand_dims(sfclevel3=[1, 2, 3]).assign_attrs(etiket='fromTT', grid_mapping='crs_L')
    )

    if mask:
        grid_out = xs.regrid.create_bounds_gridmapping(dsdm)
        grid_in = xs.regrid.create_bounds_gridmapping(geo)
        reg = xe.Regridder(grid_in, grid_out, method='conservative', unmapped_to_nan=True)
        maskL = reg(geo.URBF).fillna(0) > 0
        ds_convs = ds_convs.where(maskL, 0)

    ds = xr.merge([
        ds_consts,
        ds_convs.rename(rlat='rlat1', rlon='rlon1', lat='lat1', lon='lon1', rotated_pole='crs_L'),
    ])
    ds.rlat.attrs.update(ds.rlat1.attrs)
    ds.rlon.attrs.update(ds.rlon1.attrs)
    # ds.sfclevel6.attrs.update(axis='Z', standard_name='model_level_number', positive='down')
    ds.sfclevel3.attrs.update(axis='Z', standard_name='model_level_number', positive='down')
    ds = ds.expand_dims(time=[time])
    ds = ds.astype('float32').reset_coords(['crs_L', 'crs']).drop_vars('rotated_pole')

    ds.to_fstd(out)


if __name__ == '__main__':
    init_teb()
