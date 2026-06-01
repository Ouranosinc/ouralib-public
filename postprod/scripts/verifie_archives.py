#!/bin/sh
# ajustement de python selon la machine sur laquelle on roule
# adapte de http://stackoverflow.com/questions/18993438/shebang-env-preferred-python-version
''''test `hostname` == 'neree.ouranos.ca' && exec /usr/local/Python-2.7.11/bin/python "$0" "$@" # '''
''''test $TRUE_HOST == 'narval' && exec /cvmfs/soft.computecanada.ca/easybuild/software/2020/avx2/Core/python/3.8.10/bin/python "$0" "$@" # '''
''''exec echo "Error: I can't find python anywhere"         # '''



description = \
"""
######################################################################
# S.Biner, Ouranos, mai 2016
#
# description/commentaires
#
# fait plusieurs verifcations pour chaque mois des archives :
# 
# 1) veirifie la constance des variables dans series et stat
# 2) verifie que les variables dans series et non dans stat
#    font bien partie d'une liste prevue
# 3) verifie que les variables dans stat sont aussi dans series
# 4) verifie que les fichiers stat sont plus vieux que les fichiers
#    series
#
# 
les variables qui sont
# dans les series vs celle qui sont dans les stat
#
#
######################################################################
"""
# import
import sys
import datetime
import time
import glob
import os
import argparse
import subprocess
######################################################################
# parametres

# gestion des arguments
parser = argparse.ArgumentParser(formatter_class = argparse.RawDescriptionHelpFormatter,
                                 description=description)
parser.add_argument('--nom_sim', dest = 'nom_sim', help = ("nom de la simulation " 
                                                           "a verifier") ,
                    required = True)
parser.add_argument('--rep_archive', dest = 'rep_archive', help = ("nom du repertoire " 
                    "dans lequel se situent les archives."), 
                    default = '/home/simclim/Archive/')       

args = parser.parse_args()
nom_sim = args.nom_sim
rep_archive = os.path.join(args.rep_archive, nom_sim)

mode_debug = 1
if mode_debug : print (args)

###################################################################### 
# fonctions

######################################################################
# debut

print ()
print (datetime.datetime.now())
t00 = time.time()
nom_job = sys.argv[0]
print ()
print (f"debut de: {nom_job}")
print ()
######################################################################
# code ...
print (f"On scan les archives dans: {rep_archive}" )

liste_mois = sorted(os.listdir(os.path.join(rep_archive,'stat/')))
liste_annee = sorted(os.listdir(os.path.join(rep_archive,'series/')))

mois0 = liste_mois[0]
c_annee = 0 # Compteur annee
for mois in liste_mois:
    print (mois),
    if mois[-2:] == '01': # Nouvelle annee
        annee = liste_annee[c_annee]
        clef_se = os.path.join(rep_archive,'series/',annee,'*_se.nc')
        liste_var_se = sorted(glob.glob(clef_se))
        liste_var_se = [os.path.basename(f).split('_')[0] for f in liste_var_se]
        c_annee += 1
    clef_sm = os.path.join(rep_archive,'stat/',mois,'*_sm.nc')

    liste_var_sm = sorted(glob.glob(clef_sm))
    liste_var_sm =[ os.path.basename(f).split('_')[0] for f in liste_var_sm]

    if mois == mois0:
        liste_var_se_ref = liste_var_se
        liste_var_sm_ref = liste_var_sm

    liste_var_se_seul =  list(set.difference(set(liste_var_se), set(liste_var_sm)))
    liste_var_sm_seul =  list(set.difference(set(liste_var_sm), set(liste_var_se)))
    liste_var_communes = list(set.intersection(set(liste_var_sm), set(liste_var_se)))

    liste_var_sans_statmens = 'hrmin hrmax tsmin tsmax uvmax '.split()
    liste_var_constantes = 'areacella clayfrac cropFrac dtb grassFrac ksat nolklandFrac sandfrac sftgif sftlaf sfturf treeFracPrimDec treeFracPrimEver wetlandFrac'.split()
    liste_var_sans_statmens += liste_var_constantes

    n_se_seul = len(liste_var_se_seul)
    n_sm_seul = len(liste_var_sm_seul)

    # ajout  michel

    liste_var_se_comm = list(set.intersection(set(liste_var_se), set(liste_var_constantes)))
    if mois == mois0:
        liste_var_se_ref =  list(set.difference(set(liste_var_se_ref), set(liste_var_se_comm)))
        print (f"liste_var_se_comm: {liste_var_se_comm}" )
        print (f"liste_var_se_ref_clean: {liste_var_se_ref}")
        print ( )

    liste_var_se =  list(set.difference(set(liste_var_se), set(liste_var_se_comm)))
    # fin michel

    # on fait les verifications
    ok = True

    # check constance des variables series
    if liste_var_se.sort() != liste_var_se_ref.sort():
        print (f" *** probleme : variables series differentes p/r a {mois0}")
        s1 = set(liste_var_se_ref)
        s2 = set(liste_var_se)
        print (f"variables problems : {set.symmetric_difference(s1,s2)}")
        ok = False
    # check constance des variables stat
    if liste_var_sm.sort() != liste_var_sm_ref.sort():
        print (f" *** probleme : variables stat differentes p/r a {mois0}")
        s1 = set(liste_var_sm_ref)
        s2 = set(liste_var_sm)
        print (f"variables problems : {set.symmetric_difference(s1,s2)}")
        ok = False
    # check que les variables dans series et non dans stat sont bien dans la liste des variables attendues 
    if len(set.difference(set(liste_var_se_seul),set(liste_var_sans_statmens))) != 0:
        print (f"*** probleme, manque des statmens p/r aux series *** ")
        print (f"variables louche seulement dans se : {set.difference(set(liste_var_se_seul),set(liste_var_sans_statmens))}")
        ok = False
    # check que toutes les variables stat sont dans series
    if n_sm_seul > 0:
        print (f"*** probleme, manque des series p/r aux statmens ***")
        ok = False
    # verification que pour chaque variable les series sont plus vieilles que les statmens
    check_time = True
    if check_time:
        for nom_var in liste_var_communes:
            clef_se = os.path.join(rep_archive,'series/',annee,nom_var+'_*_se.nc')
            f1 = glob.glob(clef_se)[0]
            clef_sm = os.path.join(rep_archive,'stat/',mois,nom_var+'_*_sm.nc')
            f2 = glob.glob(clef_sm)[0]
            t1 = os.path.getmtime(f1)
            d1 = datetime.datetime.fromtimestamp(t1)
            t2 = os.path.getmtime(f2)
            d2 = datetime.datetime.fromtimestamp(t2)
            # assert(d1 > d2)
            if (d1 < d2):
                ok = False

    if ok:
        print (f" {len(liste_var_se)} fichiers series, ", end='')
        print (f"{len(liste_var_sm)} fichiers stat, ", end='')
        if check_time:
            print (f"check timing se vs sm, ", end='' )
        print ("OK")
        print()
	
    else:
        print (f" {len(liste_var_se)} fichiers series, ", end='')
        print (f" {len(liste_var_sm)} fichiers stat, ", end='')
        print ('Attention!!!!  verifier pourquoi les dates entre les series et les stat sont incoherentes  ')
        print ('Attention!!!!  Correction a posteriori?  ' )

verifie_pdt_manquants = False

if verifie_pdt_manquants:
    print ('on verifie les pdt manquants dans les series')
    
    cmd = 'cherche_pdt_manquants.py --nom_sim ' + nom_sim + \
        ' --rep_archive ' + args.rep_archive + '/'
    #print cmd.split()
    tampon = subprocess.Popen(cmd.split(), stdout = subprocess.PIPE)
    sortie = tampon.stdout.read()
    print ({sortie})




######################################################################
# fin

print (f"fin normale de  {nom_job}")

print (f"temps d'execution : {(time.time() - t00):2.4f} (s) ")

print("mois et annee verifie:")
print(" ".join(liste_annee))
print(" ".join(liste_mois))
