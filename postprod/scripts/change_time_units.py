#! /usr/bin/env python
import sys
import os
import shutil
import netCDF4 as nc
import cftime
import logging as log
import argparse
import datetime
import time

log.basicConfig(level=log.INFO)


def decode_arguments():
    """fonction qui decode la arguments fournis en entree"""

    description = """
    ----------------------------------------------------------------------
    description du programme
    
    programme qui change les time units d'une fichier netcdf
    
    
    taper l'option -h pour avoir des details sur les clefs utilisees
    
    S. Biner, Ouranos, 2021/06
    ----------------------------------------------------------------------
    """

    epilogue = """
    ----------------------------------------------------------------------
    Notes : 
    ----------------------------------------------------------------------
    
    exemple d'appel:
    
    change_time_unit_nc.py --fichier_entree tsmax_cai_197901_se.nc 
      --fichier_sortie out.nc --nouveau_time_units "days since 1950-01-01 00:00"
        
    
    
    ----------------------------------------------------------------------
    """

    ######################################################################
    # definition des arguments
    parser = argparse.ArgumentParser(
        formatter_class=argparse.RawDescriptionHelpFormatter,
        description=description,
        epilog=epilogue,
    )

    parser.add_argument(
        "-i",
        "--fichier_entree",
        dest="f_nc_entree",
        help="path du fichier d'entree",
        required=True,
    )

    parser.add_argument(
        "-o",
        "--fichier_sortie",
        dest="f_nc_sortie",
        help="path du fichier de sortie",
        required=True,
    )

    parser.add_argument(
        "--nouveau_time_units",
        dest="n_time_units",
        help=("nouveau time units (p.ex 'days since 1950-01-01 00:00')"),
        required=True,
        type=str,
    )

    # on fait le decodage des arguments
    args = parser.parse_args()

    # on retourne les arguments
    return args


def main():

    args = decode_arguments()

    f_nc_entree = args.f_nc_entree
    n_time_units = args.n_time_units
    f_nc_sortie = args.f_nc_sortie

    # on informe l'usager
    log.info(f"changement des time.units pour {f_nc_entree}.")
    log.info(f"nouveau time.units: {n_time_units}.")

    # copie de travail du fichier original et creation du repertoire de sortie
    # si necessaire
    f_tmp = f_nc_sortie + ".tmp"
    rep_sortie = os.path.dirname(os.path.abspath(f_nc_sortie))
    if not os.path.exists(rep_sortie):
        os.makedirs(rep_sortie)
    if os.path.exists(f_tmp):
        os.remove(f_tmp)
    shutil.copy(f_nc_entree, f_tmp)

    # ouverture du dataset
    ds = nc.Dataset(f_tmp, mode="a")

    # on extrait les time.units et time.bnds
    log.info("conversion de time ...")
    nct = ds.variables["time"]
    tu = nct.getncattr("units")
    if "calendar" in nct.ncattrs():
        tc = nct.getncattr("calendar")
    else:
        tc = "standard"

    # conversion avec les nouvelles time_units
    dates = cftime.num2date(nct[:], units=tu, calendar=tc)
    ntv = cftime.date2num(dates, units=n_time_units, calendar=tc)

    # on assigne le nouveau time.units et time values
    nct.setncattr("units", n_time_units)
    nct[:] = ntv
    ds.sync()

    # check coherence
    dates2 = cftime.num2date(nct[:], units=n_time_units, calendar=tc)
    assert (dates == dates2).all()

    # traitement des time_bnds si necessaire
    if "time_bnds" in ds.variables:
        log.info("conversion des time_bnds ...")
        nctb = ds.variables["time_bnds"]

        # on defini les units et calendar de time_bnds
        if "units" in nctb.ncattrs():
            tbu = nctb.getncattr("units")
            # patch
            tbu = tbu.replace('"', "").strip()
        else:
            tbu = tu
        if "calendar" in nctb.ncattrs():
            tbc = nctb.getncattr("calendar")
        else:
            tbc = tc

        # conversion avec les nouvelles time_units
        dates = cftime.num2date(nctb[:], units=tbu, calendar=tbc)
        ntbv = cftime.date2num(dates, units=n_time_units, calendar=tbc)

        # check coherence
        nctb[:] = ntbv
        dates2 = cftime.num2date(nctb[:], units=n_time_units, calendar=tc)
        assert (dates == dates2).all()

        # on enleve les attributs time_bnds.units et time_bnds.calendar si necessaire
        for nca_a_enlever in "units calendar".split():
            if nca_a_enlever in nctb.ncattrs():
                log.info(f"on enleve time_bnds.{nca_a_enlever}")
                nctb.delncattr(nca_a_enlever)
        ds.sync()

    ds.close()

    # on copie le fichier de travail avec le path final
    shutil.move(f_tmp, f_nc_sortie)

    log.info(f"nouveau fichier cree: {f_nc_sortie}")


if __name__ == "__main__":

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

    main()

    ######################################################################
    # fin
    log.info("*" * 70)
    log.info(f"fin normale de {path_job}")
    log.info("temps d'execution : {:6.2f} (s)".format(time.time() - t_deb_prog))
    log.info("*" * 70)
    ######################################################################
