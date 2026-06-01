#!/usr/bin/env python
######################################################################
# S.Biner, Ouranos, Date
#
# description/commentaires
#
######################################################################
# import
import sys
import datetime
import time
import numpy as np
import logging as log
import os
import argparse
import xarray as xr
from datetime import timedelta
from dask.diagnostics import ProgressBar

######################################################################
# parametres


def decode_arguments():
    """fonction qui decode la arguments fournis en entree"""

    description = """
    ----------------------------------------------------------------------
    description du programme

    programme qui calcule les statistiques mensuelles des variables du MRCC5
    qui sont dans des fichiers NetCDF

    taper l'option -h pour avoir des details sur les clefs utilisees
    
    S. Biner, Ouranos, juin 2021
    ----------------------------------------------------------------------
    """

    epilogue = """
    ----------------------------------------------------------------------
    Notes : 
    ----------------------------------------------------------------------
    
    Pour le developpement, si on met un argument --debug la fonction main_debug 
    est utilisee au lieu de main
    
    Le script utilise les modules xarray et dask qui doivent êtres installés
    dans l'environnement.
    
    
    ----------------------------------------------------------------------
    """

    # init du parser
    parser = argparse.ArgumentParser(
        formatter_class=argparse.RawDescriptionHelpFormatter,
        description=description,
        epilog=epilogue,
    )

    # definition et decodage des arguments

    parser.add_argument(
        "-i",
        "--fichier_entree",
        dest="path_fichier_entree",
        help="path du fichier netcdf a traiter",
        required=True,
    )

    parser.add_argument(
        "-o",
        "--fichier_sortie",
        dest="path_fichier_sortie",
        help="path du fichier netcdf de sortie",
        required=True,
    )

    parser.add_argument(
        "--nom_var",
        dest="nom_var",
        help="nom de la variable dont on veut faire les statistiques",
        required=True,
    )

    parser.add_argument(
        "--stat_voulues",
        dest="stat_voulues",
        help="nom des stat voulues parmi min, max, moy, std  e.g. --stat_voulues min moy ",
        default=["moy", "std", "min", "max"],
        nargs="+",
    )

    parser.add_argument(
        '--idtime',
        dest='idtime',
        help='identificateur temporel AAAA ou AAAAMM', 
        required=True
    )

    # sans effet pour le moment ... 
    parser.add_argument('-v','--verbose', dest='verbose', help='rend le programme bavard',
                        action='store_true', default=False)

    # on fait le decodage des arguments
    args = parser.parse_args()

    # check coherence de idtime
    assert(len(args.idtime) in [4,6])
    
    # on retourne les arguments
    return args


def job_principale(
    path_fichier_entree,
    path_fichier_sortie,
    nom_var,
    stat_voulues,
    idtime
):

    # ouverture du dataset
    log.info(f"traitement de {path_fichier_entree}")
    ds = xr.open_dataset(path_fichier_entree, decode_times=False)

    # patch pour les time_bnds.units avec des '"'
    if "time_bnds" in ds.variables:
        if "units" in ds.time_bnds.attrs:
            units = ds.time_bnds.attrs["units"]
            if units.find('"') != -1:
                log.info("on doit traiter les units de time_bnds")
                # on doit enlever les " de trop
                n_units = units.replace('"', "").strip()
                ds.time_bnds.attrs["units"] = n_units

    # on change les calendrier
    # n_cal = "standard"
    # n_cal = '365_day'
    # n_cal = '360_day'
    # ds.time.attrs["calendar"] = n_cal
    # ds.time_bnds.attrs["calendar"] = n_cal

    # decodage des dates
    ds = xr.decode_cf(ds, use_cftime=True)

    # ouverture du DataArray
    da = ds[nom_var]

    # selection des dates voulues
    if len(idtime) == 6:
        date_lim = f"{idtime[:4]}-{idtime[4:]}"
    else:
        date_lim = idtime
    da = da.sel(time=slice(date_lim, date_lim))

    # on impose des chunks pour rlat, rlon et time pour éviter les
    # problèmes de mémoire
#    da = da.chunk(chunks=dict(time=300, rlon=100, rlat=100))
    
    # debug
    # da = da.isel(rlat=range(100,102), rlon=range(100,102)).load()

    # on calcule les stat quotidiennes
    l_stat = []
    da_rsp = da.resample(time="MS")
    for nom_stat in stat_voulues:
        # on fait l'operation
        d_op = {
            "moy": da_rsp.mean(dim="time"),
            "min": da_rsp.min(dim="time"),
            "max": da_rsp.max(dim="time"),
            "std": da_rsp.std(dim="time"),
        }

        # changement de nom et d'attributs
        da_stat = d_op[nom_stat]
        da_stat = da_stat.rename(f"{da_stat.name}_{nom_stat}")
        da_stat.attrs = da.attrs

        # traitement de cell_methods
        d_time_cm = dict(
            zip("min max moy std".split(), "minimum maximum mean std".split())
        )
        da_stat.attrs["cell_methods"] = f"time: {d_time_cm[nom_stat]} over days"
        l_stat.append(da_stat)

    # on ajoute les stat au dataset de sortie
    ds_sortie = xr.Dataset()
    for da in l_stat:
        ds_sortie[da.name] = da

    # copie des attributs generaux
    ds_sortie.attrs = ds.attrs

    # ajout des time_bnds
    t1 = ds_sortie.time.values
    # on trouve le premier jour du mois suivant
    l_jpm = [d.daysinmonth for d in ds_sortie.time.values]
    t2 = [
        ds_sortie.time[ii] + timedelta(days=l_jpm[ii])
        for ii in range(ds_sortie.time.size)
    ]
    t3 = np.stack(t2, axis=0)
    da_time_bnds = xr.DataArray(np.array((t1, t3)).transpose(), dims=["time", "bnds"])
    ds_sortie["time_bnds"] = da_time_bnds
    ds_sortie.time.attrs["bounds"] = "time_bnds"

    # ajout de rotated_pole si necessaire
    if ( (da.attrs["grid_mapping"] == "rotated_pole") and
         ("rotated_pole" in ds) ) :
        ds_sortie["rotated_pole"] = ds["rotated_pole"]

    # Partie suivante commentée car on laisse la valeur de time comme
    # le premier du mois afin de pouvoir comparer les différents
    # calendriers entre eux
    #
    # # definition de la valeur de time come la moyenne entre les time_bnds
    # n_tval = ds_sortie.time_bnds.mean(dim="bnds").values
    # ds_sortie = ds_sortie.assign_coords({"time": n_tval})

    # definition de l'encodage des donnees
    d_encoding = {}
    for nom_var in "time time_bnds".split():
        dd = dict(dtype="float64")
        d_encoding[nom_var] = dd
    l_nom_var = [da.name for da in l_stat]
    for nom_var in l_nom_var:
        dd = dict(dtype="float32", zlib=True, complevel=6)
        d_encoding[nom_var] = dd

    # on force time et time_bnds a avoir le meme units
    # l'unite est le debut de l'annee de la premiere date de ds_sortie.time
    yyyy = ds_sortie.time.dt.year.values[0].item()
    time_units = f"days since {yyyy}-01-01 00:00:00"
    d_encoding['time']['units']=time_units
    d_encoding['time_bnds']['units']=time_units
        
    # on prepare le repertoire de sortie
    rep_sortie = os.path.dirname(os.path.abspath(path_fichier_sortie))
    if not os.path.exists(rep_sortie):
        os.makedirs(rep_sortie)

    # ecriture du fichier de sortie
    #
    # retrait du ProgressBar qui pollue l'output ..
    # dj = ds_sortie.to_netcdf(
    #     path_fichier_sortie,
    #     format="NETCDF4_CLASSIC",
    #     encoding=d_encoding,
    #     compute=False,
    # )
    # with ProgressBar():
    #     res = dj.compute()

    ds_sortie.to_netcdf(
        path_fichier_sortie,
        format="NETCDF4_CLASSIC",
        encoding=d_encoding)

    # fin normale
    log.info(f"fin de l'ecriture de {path_fichier_sortie}")
        

def main():

    # decodage des aguments
    args = decode_arguments()
    path_fichier_entree = args.path_fichier_entree
    path_fichier_sortie = args.path_fichier_sortie
    nom_var = args.nom_var
    stat_voulues = list(args.stat_voulues)
    idtime = args.idtime

    # on lance la job
    job_principale(
        path_fichier_entree, path_fichier_sortie, nom_var, stat_voulues, idtime
    )


def main_debug():

    log.info("entree dans main_debug()")
    path_fichier_entree = "data_de_beluga/tsmax_cai_197901_se.nc"
    path_fichier_sortie = "out_stat_quotid.nc"
    nom_var = "tsmax"
    stat_voulues = "max".split()

    # on fait la job princale
    job_principale(
        path_fichier_entree,
        path_fichier_sortie,
        nom_var,
        stat_voulues,
        idtime
    )


def main_wrapper():
    """fonction qui decide si on appelle main ou main_debug selon les arguments"""

    # on fait un tour des fonctions definies dans ce module
    log.basicConfig(level=log.INFO)

    # ######################################################################
    # # debut
    log.info("*" * 70)
    log.info(datetime.datetime.now().strftime("%Y/%m/%d %X"))
    t_deb_prog = time.time()
    path_job = os.path.abspath(sys.argv[0])
    log.info(f"debut de {path_job}")
    log.info("*" * 70)
    # ######################################################################
    # code ...

    mode_debug = "--debug" in sys.argv
    if mode_debug:
        main_debug()
    else:
        main()

    ######################################################################
    # fin
    log.info("*" * 70)
    log.info(f"fin normale de {path_job}")
    log.info("temps d'execution : {:6.2f} (s)".format(time.time() - t_deb_prog))
    log.info("*" * 70)
    ######################################################################


# execution du script
if __name__ == "__main__":
    main_wrapper()
