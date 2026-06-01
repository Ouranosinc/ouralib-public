#!/bin/sh
# ajustement de python selon la machine sur laquelle on roule
# adapte de http://stackoverflow.com/questions/18993438/shebang-env-preferred-python-version
''''test $TRUE_HOST == 'narval' && exec /cvmfs/soft.computecanada.ca/easybuild/software/2020/avx2/Core/python/3.8.10/bin/python "$0" "$@" # '''
''''exec echo "Error: I can't find python anywhere"         # '''


#  ''''test $TRUE_HOST == 'narval' && exec /cvmfs/soft.computecanada.ca/easybuild/software/2020/avx2/Core/python/3.8.10/bin/python "$0" "$@" # '''

description = \
"""
######################################################################
# S. Biner, Ouranos, fev 2016
#
# programme qui s'assure qu'il n'y a pas de pas de temps manquants dans 
# des fichiers netcdf
#
# MaJ C. Gauthier, Ouranos, Janvier 2024
# Ajout de la méthode 3 puisque la méthode 2 manquait des pdt due à 
# comment est utilisé la routine
######################################################################
"""
######################################################################
# modules
import netCDF4 as nc
import numpy as np
import glob
import os
import time
import sys
import datetime
import cftime
import calendar as cl
import argparse
######################################################################
# parametres

# gestion des arguments
parser = argparse.ArgumentParser(formatter_class = argparse.RawDescriptionHelpFormatter,
                                 description=description)
parser.add_argument('--nom_sim', dest = 'nom_sim', help = "nom de la simulation a verifier" ,
                    required = True)
parser.add_argument('--rep_archive', dest = 'rep_archive', help = ("nom du repertoire dans lequel le "
                    "programme va chercher les series. Le programme cherche dans "
                    "$rep_archive/$nom_sim/*/series."), default = '/home/simclim/Archive/')
args = parser.parse_args()
nom_sim = args.nom_sim
rep_archive = args.rep_archive

mode_debug = 1
if mode_debug : print (args)

l_rep = [ rep_archive ]

######################################################################
#
# message du debut
jobname = sys.argv[0]

print (f"debut de {jobname}")
print()
print (datetime.datetime.now())
t0 = time.time()

# on cherche les series pour la simulations
rep = None
for rep_verif in l_rep:
    #if os.path.isdir(rep_verif + '/'+ nom_sim +'/series'):

    clef_glob = rep_verif + '/'+nom_sim + '/series/*/'
    liste_fichiers = glob.glob(clef_glob + '*')
    if len(liste_fichiers) > 0:
        rep = rep_verif
        continue

if rep == None:
    msg = '  on ne trouve pas les series de ' + nom_sim + \
        ' dans ' + clef_glob
    raise RuntimeError(msg)

# on dresse la liste des variables disponibles
#tampon = os.listdir(rep + '/'+ nom_sim +'/series')[0]
#liste_fichiers = os.listdir(rep + '/'+ nom_sim +'/series/' +
#                            tampon)


liste_var = sorted(list(set([ os.path.basename(f).split('_')[0] for f in liste_fichiers])))

print()
print (f'cherche pas de temps manquants dans fichiers series')
print ()
print (f"simulation: {nom_sim}")
print (f"dans repertoire: {rep}")
print ()
print (f" {len(liste_var)} variables a verifier")
print ()
print (f'liste des variables a verifier : '),
for v in liste_var[:-1]:
    print (v , end=','),
print (liste_var[-1])

print ()


def isclose(x, y):
    sortie = np.ones_like(x)
    for i in range(x.size):
        sortie[i] = np.allclose(x[i], y)
    return np.array(sortie, dtype=bool)

def roundTime(dt=None, roundTo=60):
    """Round a datetime object to any time lapse in seconds
      dt : datetime.datetime object, default now.
      roundTo : Closest number of seconds to round to, default 1 minute.
      """
    if dt == None: dt = datetime.datetime.now()
    seconds = (dt.replace(tzinfo=None) - dt.min).seconds
    rounding = (seconds + roundTo / 2) // roundTo * roundTo
    return dt + datetime.timedelta(0, rounding - seconds, -dt.microsecond)

# boucle sur les variables
l_dates_manquantes = []
l_var_avec_problemes = []
for nom_var in liste_var:

    print()
    print ('variable : ', nom_var, ' ... '),
    t00 = time.time()

    # choix de la methode pour la verification
    methode = 3
    #
    # methode = 1 : ouverture des fichiers avec MFDataset, en un seul coup
    #
    # methode = 2 : ouverture des fichiers par paquet de 2 avec Dataset
    # methode 2 semble plus rapide en generale ... ATTENTION
    # la méthode 2 ne peut pas repérer des pdt manquants au début et à la fin de la série temporelle
    #
    # methode = 3 : ouverture des fichiers 1 à 1, le nombre de pdt attendus est inféré à partir de la fréquence
    # la méthode 3 nécéssite qu'au moins 2 pdt dans le dataset soit consécutif pour pouvoir déterminer la fréquence
    if methode == 1:
        # on fait la liste des fichiers et on les ouvre
        liste_f = sorted(glob.glob(clef_glob + nom_var + '_*.nc'))
        ds = nc.MFDataset(liste_f)

        # on va chercher la liste des pas de temps
        nc_time = ds.variables['time']

        # on s'assure que la variable time est ok
        time1 = nc.MFTime(nc_time)[:]

        # verification de la continuite des pas de temps
        time_diff2 = np.diff(time1,2)
        if np.allclose(time_diff2, 0.):
            print (' ... OK')
            print
        else:
            # on affiche les dates manquantes
            l_var_avec_problemes.append(nom_var)
            ind = np.where( (isclose(time_diff2, 0.)*1.) == 0 )[0]
            print ('\nProbleme avec *** ', len(ind)/2, ' *** dates. Il manque les dates suivantes:')
            for ii in ind[::2]:
                delta_time = time1[ii+1] - time1[ii]
                time_manquant = time1[ii+1] + delta_time

                date_manquante = nc.num2date(time_manquant, nc_time.units,
                                             calendar = nc_time.calendar)

                print (date_manquante)
                l_dates_manquantes.append(date_manquante)
            print
        # fermeture des fichiers
        ds.close()

    elif methode == 2:
        t00 = time.time()
        l_dates_manqantes_de_la_var = []
        # on fait la liste des fichiers a traiter
        liste_f = sorted(glob.glob(clef_glob + nom_var + '_*.nc'))
        # boucle sur les fichiers a coup de 2
        for i in range(len(liste_f) -1):
            f1 = liste_f[i]
            f2 = liste_f[i+1]

            if i == 0:
                ds1 = nc.Dataset(f1)
                nc_time1 = ds1.variables['time']
                dates1 = nc.num2date(nc_time1[:], nc_time1.units, nc_time1.calendar)
                units = nc_time1.units
                calendar = nc_time1.calendar
                ds1.close()
            else :
                dates1 = dates2.copy()

            ds2 = nc.Dataset(f2)
            nc_time2 = ds2.variables['time']
            dates2 = nc.num2date(nc_time2[:], nc_time2.units, nc_time2.calendar)
            if mode_debug == 2:
                if nc_time2.units != units:
                    print ("changement de time units dans ", f2)
                if nc_time2.calendar != calendar:
                    print ("changement de time calendar dans ", f2)

            ds2.close()


            # on convertie de time en date en time pour etre sur d'avoir un time.unit constant
            dates=np.hstack((dates1, dates2))
            time1 = nc.date2num(dates, units, calendar)

            #if (dates[0].year, dates[0].month) == (1952,12):
            #    1/0

            # verification de la continuite des pas de temps
            time_diff2 = np.diff(time1,2)
            if not np.allclose(time_diff2, 0.):
                # on affiche les dates manquantes
                ind = np.where( (isclose(time_diff2, 0.)*1.) == 0 )[0]
                #print '\nProbleme avec *** ', len(ind)/2, ' *** dates. Il manque les dates suivantes:'
                for ii in ind[::2]:
                    delta_time = time1[ii+1] - time1[ii]
                    time_manquant = time1[ii+1] + delta_time

                    date_manquante = nc.num2date(time_manquant, units,
                                                 calendar = calendar)
                    if date_manquante not in l_dates_manqantes_de_la_var:
                        #print date_manquante
                        l_dates_manqantes_de_la_var.append(date_manquante)

    elif methode == 3:
        l_dates_manqantes_de_la_var = []
        # on fait la liste des fichiers a traiter
        liste_f = sorted(glob.glob(clef_glob + nom_var + '_*.nc'))
        print(liste_f)

        # boucle sur les fichiers
        for i in range(len(liste_f)):
            file = liste_f[i]
            ds = nc.Dataset(file)
            nc_time = ds.variables['time']
            dates = nc.num2date(nc_time[:], nc_time.units, nc_time.calendar)
            current_year = int(os.path.basename(file).split('_')[2])
            cell_methods = ds.variables[nom_var].cell_methods
            if 'plev' in ds.variables:
                plev = True
            else:
                plev = False

            # Trouve l'heure du premier pdt theorique
            hour_vals = []
            for d in dates:
                current_hour = d.hour
                hour_vals.append(current_hour)
            min_hour = np.min(np.unique(hour_vals))

            if i == 0:
                units = nc_time.units
                calendar = nc_time.calendar
                prev_year = dates[1].year
                prev_date = dates[-1]
            timef = nc.date2num(dates, units, calendar)
            ds.close()

            # On indentifie deux pdt consecutifs qui sont bons
            time_diff = np.diff(timef, 2)
            ind = np.where((isclose(time_diff, 0.) * 1.) == 1)[0] # ou les pdt sont consecutifs
            ind1 = ind[::2][0] # indice du 1er pdt de la 1ere paire de pdt consecutifs
            ind2 = ind1 + 1    # indice du 2e pdt de la 1ere paire de pdt consecutifs

            # On trouve la frequence
            if np.isclose(timef[ind2] - timef[ind1], 1/24):     # 1 pdt a chq heure
                freq = 24  # nbr de pdt par jour
            elif np.isclose(timef[ind2] - timef[ind1], 1.0): # 1 pdt a chq jour
                freq = 1  # nbr de pdt par jour
            elif np.isclose(timef[ind2] - timef[ind1], 1/4):    # 1 pdt a chq 6hr
                freq = 4  # nbr de pdt par jour
            elif np.isclose(timef[ind2] - timef[ind1], 1/8):    # 1 pdt a chq 3hr
                freq = 8  # nbr de pdt par jour
            else:
                print ('Frequence innatendue, la frequence doit etre d\'un jour, 1hr, 3hr ou 6hr')
                freq = None

            # On identifie si des annees ont ete sautes
            if i > 0:
                if current_year - prev_year != 1:  # On a saute un an
                    prev_pdt = nc.date2num(prev_date,units,calendar)
                    current_pdt = nc.date2num(dates[0],units,calendar)
                    mois_manquants = np.arange(prev_pdt, current_pdt +(1/freq),step=1/freq)
                    mois_manquants = nc.num2date(mois_manquants,units,calendar)[1:]
                    l_dates_manqantes_de_la_var.extend(list(mois_manquants))
                prev_year = current_year
                prev_date = dates[-1]

            # Nbr de pdt attendus pour l annee
            if calendar == 'gregorian':
                daysinyear = (365 + cl.isleap(current_year))
            else:
                daysinyear = 365
            if i == 0:
                time_attendu = daysinyear * freq -1 # Temps pour l annee

                if time_attendu != len(dates):  # Si nbr de pdt != nbr de pdt attendus, on identifie les pdt manquants

                    file_start = cftime.datetime(year=current_year, month=1, day=1, hour=min_hour,
                                                   minute=dates[ind2].minute, calendar=calendar)  # début du mois
                    file_start = nc.date2num(file_start, units, calendar)
                    trans_time = np.array([file_start + 1 / freq * step for step in range(int(freq * daysinyear))])
                    time_manquant = set(np.round(trans_time, 12)).difference(np.round(timef, 12))
                    date_manquante = nc.num2date(list(time_manquant), units, calendar=calendar)
                    l_dates_manqantes_de_la_var.extend(date_manquante)

            else:
                if freq == 1:
                    time_attendu = daysinyear * freq
                    file_start = cftime.datetime(year=current_year, month=1, day=1, hour=min_hour, minute=dates[ind2].minute, calendar=calendar)  # début du mois
                    trans_time = np.array([file_start + datetime.timedelta(days=step) for step in range(time_attendu)])
                    time_manquant = np.sort(list(set(trans_time).difference(dates)))
                    l_dates_manqantes_de_la_var.extend(time_manquant)

                elif freq == 8:
                    if ('time: mean' in cell_methods) or ('time: max' in cell_methods) or ('time: min' in cell_methods):
                        time_attendu = daysinyear * freq + freq # Temps pour l annee + pdt 1er janvier annee suivante
                        file_start = cftime.datetime(year=current_year - 1, month=12, day=31, hour=min_hour + 3, minute=dates[ind2].minute,calendar=calendar)  # début du mois
                        trans_time = np.array([file_start+ datetime.timedelta(hours=step) for step in range(0,time_attendu*3 - 3,3)])
                        time_manquant = np.sort(list(set(trans_time).difference(dates)))
                        l_dates_manqantes_de_la_var.extend(time_manquant)

                    elif ('time: point' in cell_methods) or (plev==True):
                        time_attendu = daysinyear * freq + 1  # Temps pour l annee + pdt 1er janvier annee suivante
                        file_start = cftime.datetime(year=current_year, month=1, day=1, hour=min_hour, minute=dates[ind2].minute,calendar=calendar)  # début du mois
                        trans_time = np.array([file_start+ datetime.timedelta(hours=step) for step in range(0,time_attendu*3 - 3,3)])
                        time_manquant = np.sort(list(set(trans_time).difference(dates)))
                        l_dates_manqantes_de_la_var.extend(time_manquant)

                    else:
                        time_attendu = daysinyear * freq # + freq
                        file_start = cftime.datetime(year=current_year, month=1, day=1, hour=min_hour, minute=dates[ind2].minute,calendar=calendar)  # début du mois
                        trans_time = np.array([file_start+ datetime.timedelta(hours=step) for step in range(0,time_attendu*3 - 3,3)])
                        time_manquant = np.sort(list(set(trans_time).difference(dates)))
                        l_dates_manqantes_de_la_var.extend(time_manquant)

                elif freq == 24:
                    if ('time: mean' in cell_methods):
                        time_attendu = daysinyear * freq + freq
                        file_start = cftime.datetime(year=current_year - 1, month=12, day=31, hour=min_hour+1, minute=dates[ind2].minute, calendar=calendar)  # début du mois
                        trans_time = np.array([file_start + datetime.timedelta(hours=step) for step in range(time_attendu - 1)])
                        time_manquant = np.sort(list(set(trans_time).difference(dates)))
                        l_dates_manqantes_de_la_var.extend(time_manquant)
                    else:
                        time_attendu = daysinyear * freq + 1
                        file_start = cftime.datetime(year=current_year, month=1, day=1, hour=min_hour, minute=dates[ind2].minute, calendar=calendar) # début du mois
                        trans_time = np.array([file_start+ datetime.timedelta(hours=step) for step in range(time_attendu - 1)])
                        time_manquant = np.sort(list(set(trans_time).difference(dates)))
                        l_dates_manqantes_de_la_var.extend(time_manquant)


        # on a fini la boucle sur les fichiers
        if len(l_dates_manqantes_de_la_var) == 0:
            print('OK')
        else:
            l_var_avec_problemes.append(nom_var)
            l_dates_manquantes += l_dates_manqantes_de_la_var
            print('\nProbleme avec *** ', len(l_dates_manqantes_de_la_var), ' *** dates. Il manque les dates suivantes:')
            for date in l_dates_manqantes_de_la_var:
                print(date)

    if mode_debug == 1:
        print('timing : ', time.time() - t00, ' (s)')

if len(l_dates_manquantes) != 0:
    l_dates_manquantes = list(set(l_dates_manquantes))
    l_dates_manquantes.sort()
    print()
    print('*** sommaire ***')
    print(len(l_dates_manquantes),' dates manquantes :')
    for d in l_dates_manquantes:
        print(d)
    print()
    print('liste des variables avec des dates qui manquent :')
    for v in l_var_avec_problemes:
        print(v)
    print()

print('fin normale de ', jobname)
print('execution en ', time.time() - t0, ' (s)')

