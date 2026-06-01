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
# import netCDF4 as nc

######################################################################
# parametres


def decode_arguments():
    """fonction qui decode la arguments fournis en entree"""

    description = """
    ----------------------------------------------------------------------
    description du programme

    ***description***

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
    
    Le script utilise les modules xarray et dask qui doivent etres installes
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
        required=True,
        nargs="+",
    )

    parser.add_argument(
        '--idtime',
        dest='idtime',
        help='identificateur temporel AAAA ou AAAAMM', 
        required=True
    )

    parser.add_argument(
        "--nouveau_nom_var",
        dest="nouveau_nom_var",
        help=(
            "nom de la variable de sortie. Seulement utilise si stat_voulues ne contient "
            "qu'une seule valeur."
        ),
        default=None,
    )

    # sans effet pour le moment ...
    parser.add_argument('-v','--verbose', dest='verbose', help='rend le programme bavard',
                        action='store_true', default=False)

    # parser.add_argument('--heure_debut_jour', dest='heure_debut_jour', help="heure du debut des journee e.g. --heure_debut_jour 18" +
    #                     "pour une journee debutant a 18Z",
    #                     type=int, default=0)

    # on fait le decodage des arguments
    args = parser.parse_args()

    # check coherence de idtime
    assert(len(args.idtime) in [4,6])
    
    # on retourne les arguments
    return args

# #
# # fonctions de Pascal pour ajouter une journée
# #
# # pas necessaire avec use_cftime ...
# #
# #
# def add_a_day(time):
#     if time.dtype == "O":  # Si c'est des datetimes, O == cftime
#         return time + timedelta(days=1)
#     # else  # donc des numpy
#     return time + np.timedelta64(1, "D")

# def add_a_day2(time):
#     # Ça marche seulement si time est une coordinate ou du moins 1D
#     time_as_index = time.indexes[time.name]
#     # La version index est toujours compatible avec timedelta
#     time_plus_day = time_as_index + timedelta(days=1)
#     # On copie pour garder tous les attributs ET COORDONNÉES
#     return time.copy(data=time_plus_day)


def job_principale(
    path_fichier_entree,
    path_fichier_sortie,
    nom_var,
    stat_voulues,
    idtime, 
    nouveau_nom_var=None,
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

    # # debug
    # # on change les calendrier
    # n_cal = "standard"
    # #n_cal = '365_day'
    # #n_cal = '360_day'
    # #ds.time.attrs["calendar"] = n_cal
    # #ds.time_bnds.attrs["calendar"] = n_cal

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
    # problèmes de mémoire.
    #
    # il faut commenter cette ligne pour faire des test interactifs
    # sur beluga mais il y aura des problèmes de mémoire pour les
    # variables multi-niveaux
    #
    #da = da.chunk(chunks=dict(time=300, rlon=100, rlat=100))

    # debug
    # da = da.isel(rlat=range(100,102), rlon=range(100,102)).load()

    # on calcule les stat quotidiennes
    #
    # il y a une provision pour calculer plusieurs stat_quotidiennes
    # d'un coup mais ca ne sert pas dans le context de la postprod
    #
    l_stat = []
    da_rsp = da.resample(time="D")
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
        da_stat.attrs["cell_methods"] = f"time: {d_time_cm[nom_stat]}"
        l_stat.append(da_stat)

    # changement de nom si demande
    # valide si c'est demande et s'il n'y a qu'une stat calculee
    if nouveau_nom_var is not None and (len(stat_voulues) == 1):
        d_stat = l_stat[0]
        log.info(f"changement de nom {d_stat.name} pour {nouveau_nom_var}")
        d_stat = d_stat.rename(nouveau_nom_var)

        def get_nouv_noms_du_fichier_data(path_fichier_data):
            """fonction qui va lire le fichier .dat correspondant au nouveau nom
            de la variable et qui retourne le nouveau long_name et
            standard_name

            """
            # adaptation de https://stackoverflow.com/questions/1606795/
            # catching-stdout-in-realtime-from-subprocess
            import shlex
            import subprocess
            
            # on va lire la variable bloc_attribut dans le fichier data
            command = shlex.split((f"env -i bash -c 'source {path_fichier_data} && "
                                   f"echo $bloc_attribut'"))
            proc = subprocess.Popen(command, stdout = subprocess.PIPE)
            tampon = proc.stdout.readline()

            # on extrait les valeurs de long_name et standard_name
            for arg in str(tampon).split(";"):
                if "long_name" in arg:
                    l_name = arg.split("=")[1].strip()
                if "standard_name" in arg:
                    std_name = arg.split("=")[1].strip()
            return std_name, l_name

        # changement de long_name et standard_name selon le fichier .dat        
        path_ouralib = os.environ['OURALIB']
        path_fichier_data = os.path.join(path_ouralib, "data", f"{nouveau_nom_var}.dat")
        nouv_std_name, nouv_l_name = get_nouv_noms_du_fichier_data(path_fichier_data)
        d_stat.attrs["long_name"] = nouv_l_name
        d_stat.attrs["standard_name"] = nouv_std_name
        log.info(f"changement de {nouveau_nom_var}.long_name pour {nouv_l_name}")
        log.info(f"changement de {nouveau_nom_var}.standard_name pour {nouv_std_name}")
        
        l_stat = [d_stat]

    # on ajoute les stat au dataset de sortie
    ds_sortie = xr.Dataset()
    for da in l_stat:
        ds_sortie[da.name] = da

    # copie des attributs generaux
    ds_sortie.attrs = ds.attrs

    # ajout des time_bnds
    t1 = ds_sortie.time.values
    t2 = ds_sortie.time + timedelta(days=1)
    da_time_bnds = xr.DataArray(np.array((t1, t2)).transpose(), dims=["time", "bnds"])
    ds_sortie["time_bnds"] = da_time_bnds
    ds_sortie.time.attrs["bounds"] = "time_bnds"

    # definition de la valeur de time entre les time_bnds
    n_tval = ds_sortie.time_bnds.mean(dim="bnds").values
    ds_sortie = ds_sortie.assign_coords({"time": n_tval})

    # copie des attributs de time
    ds_sortie.time.attrs = ds.time.attrs

    # ajout de rotated_pole si necessaire
    if ( (da.attrs["grid_mapping"] == "rotated_pole") and
         ("rotated_pole" in ds) ):
        ds_sortie["rotated_pole"] = ds["rotated_pole"]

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
        encoding=d_encoding
        )

    # ne semble plus necessaire depuis que time.bounds est defini
    #
    # # patch
    # # on enleve les time_bnds.units et time_bnds.calendar s'il sont presents
    # # Ils ne devraient pas y etre mais to_netcdf les mets parfois ...
    # #
    # ds = nc.Dataset(path_fichier_sortie, mode="r+")
    # tb = ds.variables["time_bnds"]
    # for nom_attr in "calendar units".split():
    #         if nom_attr in tb.ncattrs():
    #             log.info(f"*patch cf*, on enleve {nom_attr} de time_bnds")
    #             tb.delncattr(nom_attr)
    # ds.close()

    # fin normale
    log.info(f"fin de l'ecriture de {path_fichier_sortie}")


def main():

    # decodage des aguments
    args = decode_arguments()
    path_fichier_entree = args.path_fichier_entree
    path_fichier_sortie = args.path_fichier_sortie
    nom_var = args.nom_var
    stat_voulues = list(args.stat_voulues)
    nouveau_nom_var = args.nouveau_nom_var
    idtime = args.idtime

    # on lance la job
    job_principale(
        path_fichier_entree, path_fichier_sortie, nom_var, stat_voulues,
        idtime, nouveau_nom_var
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
        nouveau_nom_var="toto",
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
