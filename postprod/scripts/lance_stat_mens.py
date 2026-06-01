#!/usr/bin/env python

# #!/bin/sh
# # ajustement de python selon la machine sur laquelle on roule
# # adapte de http://stackoverflow.com/questions/18993438/shebang-env-preferred-python-version
# ''''test `hostname` == 'neree.ouranos.ca' && exec /usr/local/Python-2.7.11/bin/python "$0" "$@" # '''
# ''''test $TRUE_HOST == 'guillimin' && exec /software/CentOS-6/tools/python-2.7.3/bin/python "$0" "$@" # '''
# ''''test $TRUE_HOST == 'beluga' && exec /cvmfs/soft.computecanada.ca/easybuild/software/2017/Core/python/2.7.14/bin/python "$0" "$@" # '''
# ''''exec echo "Error: I can't find python anywhere"         # '''

import os.path
import os
import glob
import sys
import argparse
import sys
import subprocess
import shutil

######################################################################
# config
# Definition des arguments
#parser=argparse.ArgumentParser(formatter_class=argparse.RawDescriptionHelpFormatter,
#                               description=description)
parser=argparse.ArgumentParser()
parser.add_argument('--nom_sim', dest='nom_sim', 
                    help='nom de la simulation',required=True)
parser.add_argument('--rep_se', dest='rep_se', 
                    help='repertoire contenant les fichiers *_se.nc a traiter',required=True)
parser.add_argument('--rep_sortie', dest='rep_sortie', help='repertoire pour les resultats', 
                    required=True)
parser.add_argument('--idtime', dest='idtime', help='identificateur temporel AAAA ou AAAAMM', 
                    required=True)
parser.add_argument('--var', dest='var', help='Nom de la variable',
                    required=True)
parser.add_argument('-v','--option_verbose', dest='option_verbose', help='rend le programme bavard',
                    action='store_true', default=False)
args = parser.parse_args()

######################################################################
def recence_rep(rep) :
    """
    fonction qui retourne la liste des variables et des temps (AAAA ou AAAAMM)
    dans un repertoire

    hypothese : les fichier ont le format var_annee_se.nc

    """
    liste_f=glob.glob(rep+'/*_se.nc')
    liste_f.sort()

    liste_f=[ os.path.basename(f) for f in liste_f]

    liste_var=[ s.split('_')[0] for s in liste_f ]
    print(f"traitement  : {liste_var}")
    print(f"traitement 2 : {liste_f}")
  
    liste_var=set(liste_var)
    liste_var=list(liste_var)
    liste_var.sort()

#MG changer s.split par s.rsplit au cas ou '_' serait utilise plus d'une fois
    
#    liste_temps=[ int(s.split('_')[1]) for s in liste_f ]
#    liste_temps=[ int(s.split('_')[2]) for s in liste_f ]

    liste_temps=[ int(s.rsplit('_',2)[1]) for s in liste_f ]
    liste_temps=set(liste_temps)
    liste_temps=list(liste_temps)
    liste_temps.sort()

    return liste_temps, liste_var

######################################################################
# specification des champs dont on fait les stat quotidiennes avant de faire les stat mensuelles
# on specifie les stat quotidiennes a faire ainsi que les stat mensuelles a faire

nd_champs_quotidiens = {}

#-------------------------------
# tsmax : max quotidien et min, max, moy et std mensuels
#-------------------------------
nd_champs_quotidiens['tsmax'] = {}
nd_champs_quotidiens['tsmax']['stat_quotid'] = 'max'
nd_champs_quotidiens['tsmax']['stat_mens'] = 'min max moy std'
nd_champs_quotidiens['tsmax']['nom_var_quotid'] = 'tasmax'

#-------------------------------
# tsmin : min quotidien et min, max, moy et std mensuels
#-------------------------------
nd_champs_quotidiens['tsmin'] = {}
nd_champs_quotidiens['tsmin']['stat_quotid'] = 'min'
nd_champs_quotidiens['tsmin']['stat_mens'] = 'min max moy std'
nd_champs_quotidiens['tsmin']['nom_var_quotid']='tasmin'

#-------------------------------
# hrmax : max quotidien et min, max, moy et std mensuels
#-------------------------------
nd_champs_quotidiens['hrmax'] = {}
nd_champs_quotidiens['hrmax']['stat_quotid'] = 'max'
nd_champs_quotidiens['hrmax']['stat_mens'] = 'min max moy std'
nd_champs_quotidiens['hrmax']['nom_var_quotid'] = 'hursmax'

#-------------------------------
# hrmin : min quotidien et min, max, moy et std mensuels
#-------------------------------
nd_champs_quotidiens['hrmin'] = {}
nd_champs_quotidiens['hrmin']['stat_quotid'] = 'min'
nd_champs_quotidiens['hrmin']['stat_mens'] = 'min max moy std'
nd_champs_quotidiens['hrmin']['nom_var_quotid']='hursmin'

#-------------------------------
# uvmax : max quotidien et min, max, moy et std mensuels 
#-------------------------------
nd_champs_quotidiens['uvmax'] = {}
nd_champs_quotidiens['uvmax']['stat_quotid']='max'
nd_champs_quotidiens['uvmax']['stat_mens']='max moy std'
nd_champs_quotidiens['uvmax']['nom_var_quotid']='sfcWindmax'

# 
# liste des variables constantes pour lesquelles nous ne faisons
# pas les statmens
#
liste_var_constantes = 'bedrock clayfrac sftlaf sandfrac sftgif orog vegFrac orog sftlf depthl areacella'.split()

######################################################################

nom_sim=args.nom_sim
rep_se=args.rep_se
rep_sortie=args.rep_sortie
idtime=args.idtime
var=args.var

if args.option_verbose :
   active_verbose=' -v'
else :
   active_verbose=''


if args.option_verbose : print(args)

#rep_sortie=rep_sortie+'/'+nom_sim+'/'+idtime

# boucle sur les repetoire transit et var_extra

#for rep in [ rep_se+'/'+nom_sim+'/'+idtime ] :
#for rep in [ rep_se ] :

print(f"traitement du repertoire : {rep_se}")

#-----------------------------------------------
# on fait le recensement des annees et variables dans le repertoire
#-----------------------------------------------
liste_temps, liste_var = recence_rep(rep_se)
liste_temps=[liste_temps[0]]

    #-----------------------------------------------
    # boucle sur les fichiers
    #-----------------------------------------------

# on ne traite pas les variables constantes dans le temps
if var in liste_var_constantes:
    exit()

fichier_a_traiter = var+'_'+nom_sim+'_'+str(idtime)+'_se.nc'
path_fichier_a_traiter = os.path.join(rep_se, fichier_a_traiter)

# il me semble que ce "if" n'est pas necessaire ...
if os.path.exists(path_fichier_a_traiter) :

    print(f"traitement du fichier : {fichier_a_traiter}")

    #-----------------------------------------------
    # on verifie si une stat quotidienne doit etre faite avant de faire les stat mensuelles
    #-----------------------------------------------
    liste_var_stat_quotid = nd_champs_quotidiens.keys()
    if var in liste_var_stat_quotid:
    
        #-----------------------------------------------
        # cas ou il faut faire des stat quotidiennes avant
        #-----------------------------------------------
        stat_quotid=nd_champs_quotidiens[var]['stat_quotid']

        #-----------------------------------------------
        # on fait les stat quotidiennes
        #-----------------------------------------------
        # cmd='fait_stat_quotid_mrcc5.py -i '+rep+' -o .  --variable '+var+' --fichiers ' + \
        #     fichier_a_traiter+' --idtime '+idtime+' --stat_voulues '+stat_quotid+active_verbose

        nouveau_nom_var_nc =  nd_champs_quotidiens[var]['nom_var_quotid']
        nom_fichier_quotid = nouveau_nom_var_nc+'_'+nom_sim+'_'+str(idtime)+'_se.nc'
        path_fichier_quotid = os.path.join(rep_se, nom_fichier_quotid)
        
        cmd = (f"fait_stat_quotid.py -i {path_fichier_a_traiter} -o {path_fichier_quotid} --nom_var {var} "
                f" --stat_voulues {stat_quotid} {active_verbose} --nouveau_nom_var {nouveau_nom_var_nc} "
                f" --idtime {idtime}")

        if args.option_verbose:
            print(f"lancement de la commande: \n{cmd}")
        # PATCH PYTHON 3.11 ERREUR -6
        count = 0
        max_essai = 5
        while count <= max_essai:
            out = subprocess.run(cmd.split())
            #print('RETURN CODE MENS IS: ', out.returncode)
            if out.returncode == -6:
                print('ERREUR -6 MENS, ON RELANCE')
                count += 1
            else:
                break
            if count == max_essai:
                sys.exit(out)
        # FIN PATCH

        # #-----------------------------------------------
        # # changement du nom de la variable pour les champ quotidiens
        # #-----------------------------------------------

        # vieux_nom_var_nc = var + '_' + stat_quotid
        # nouveau_nom_var_nc =  nd_champs_quotidiens[var]['nom_var_quotid']
        # vieux_nom_fichier = var+'_'+nom_sim+'_'+str(temps)+'_quotid.nc'


        # #MIK
        # #MIK mettre en netcdf 3  car probleme avec ncrename entre version 4.00 et 4.6.2
        # #MIK voir doc nco

        # #MIK  nouveau_nom_fichier = nouveau_nom_var_nc + '_'+nom_sim+'_'+str(temps)+'_se.nc'
        # nouveau_nom_fichier = nouveau_nom_var_nc+'_'+nom_sim+'_'+str(temps)+'_se.nc_tmp'


        # cmd = 'ncrename -O -v ' + vieux_nom_var_nc + ',' + nouveau_nom_var_nc + ' ' + vieux_nom_fichier + ' ' + nouveau_nom_fichier

        # #  cmd = 'ncrename -v ' + vieux_nom_var_nc + ',' + nouveau_nom_var_nc + ' ' + vieux_nom_fichier + ' ' + nouveau_nom_fichier
        
        # subprocess.check_call(cmd.split())
        # os.remove(vieux_nom_fichier)

        # nouveau_nom_fichier2 = nouveau_nom_var_nc+'_'+nom_sim+'_'+str(temps)+'_se.nc'

        # cmd = 'ncks -3  ' + nouveau_nom_fichier + ' ' + nouveau_nom_fichier2                    
        # subprocess.check_call(cmd.split())
        # os.remove(nouveau_nom_fichier)

        # nouveau_nom_fichier = nouveau_nom_var_nc+'_'+nom_sim+'_'+str(temps)+'_se.nc'
        # # MIK fin modif.
        

        
        #-----------------------------------------------
        # on fait les stat mensuelles
        #-----------------------------------------------
        stat_mens=nd_champs_quotidiens[var]['stat_mens']
        path_fichier_mens = path_fichier_quotid.replace("_se.nc", "_sm.nc")
        
        # cmd='fait_stat_mens_mrcc5.py -i . -o ' + rep_sortie + ' --variable ' + nouveau_nom_var_nc + \
        #     ' --fichiers '+ nouveau_nom_fichier +' --idtime ' + idtime+' --stat_voulues ' + \
        #     stat_mens+active_verbose
        
        cmd = (f"fait_stat_mens.py -i {path_fichier_quotid}  -o {path_fichier_mens} --nom_var {nouveau_nom_var_nc} "
                f"--stat_voulues {stat_mens} {active_verbose} --idtime {idtime}")
        if args.option_verbose:
            print(f"lancement de la commande: \n{cmd}")

        # PATCH PYTHON 3.11 ERREUR -6
        count = 0
        max_essai = 5
        while count <= max_essai:
            out = subprocess.run(cmd.split())
            #print('RETURN CODE MENS IS: ', out.returncode)
            if out.returncode == -6:
                print('ERREUR -6 MENS, ON RELANCE')
                count += 1
            else:
                break
            if count == max_essai:
                sys.exit(out)
        # FIN PATCH
        #------------- ---------------------------------
        # on deplace le fichier des series quotidiennes 
        # dans le repertoire contenant les series
        #-----------------------------------------------
        
        # shutil.move(nouveau_nom_fichier, os.path.join(rep_se,nouveau_nom_fichier)) 

    else :
        #-----------------------------------------------
        # cas standard
        # on fait les stat mensuelles
        #-----------------------------------------------
        # cmd='fait_stat_mens_mrcc5.py -i ' + rep + ' -o ' + rep_sortie + ' --variable ' + var + ' --fichiers ' \
        #     + fichier_a_traiter + ' --idtime ' + idtime + active_verbose

        path_fichier_mens = path_fichier_a_traiter.replace("_se.nc", "_sm.nc")
        
        cmd = (f"fait_stat_mens.py -i {path_fichier_a_traiter}  -o {path_fichier_mens} --nom_var {var} "
                f"{active_verbose} --idtime {idtime}")

        if args.option_verbose:
            print(f"lancement de la commande: \n{cmd}")
        # PATCH PYTHON 3.11 ERREUR -6
        count = 0
        max_essai = 5
        while count <= max_essai:
            out = subprocess.run(cmd.split())
            #print('RETURN CODE MENS IS: ', out.returncode)
            if out.returncode == -6:
                print('ERREUR -6 MENS, ON RELANCE')
                count += 1
            else:
                break
            if count == max_essai:
                sys.exit(out)
        # FIN PATCH

print("fin normale de lance_stat_mens.py")
