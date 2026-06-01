#! /bin/bash

######################################################################
# NOM: POST_PROD_STAT_MENS.SH  
#
# AUTEUR: OURANOS, JANV 2013  - Helene Cote
#
# REVISIONS:
# Juillet 2015  MG:   les extensions _st ==> _se pour les series temporelles
#
#
# DESCRIPTION:  Script qui active et gere le calcul des statistiques 
#               mensuelles a partir de la serie temporelle d'un mois 
#               ou d'une annee (selon le format de -temps) 
#
#                    **************************************
#                     ATTENTION: Ce script utilise des scripts
#                                et programmes python
#                    **************************************
# APPEL:
#
#            sim: (obligatoire) Identificateur de la simulation climatique MRCC5
#                 EX: bak
#
#          table: Nom de la table de gestion de la post-production correspondant 
#                 a table_postprod_${sim}
#                 EX: table_postprod_bak 
#
#          temps: Identificateur temporel de la forme AAAA ou AAAAMM correspondant
#                 au premier element de chaque ligne de la table
#
#     transitdir: Nom du repertoire ou sont archives les fichiers a
#                 traiter de la simulation climatique "sim" en format
#                 netCDF, sans eponge et sans halo.
#
#      time_incr: (obligatoire) an ou mois selon la granularite des fichiers netCDF
#                 de le repertoire de transit.
# #
#      stsources: transit, local ou multi selon l'origine des fichiers contenant
#                 les series temporelles a traiter. 
#                 DEFAUT: transit
#                 EX1: -stsources transit  lorsque les fichiers proviennent 
#                                          exclusivement du repertoire de transit
#
#                 EX2: -stsources local    lorsque les fichiers proviennent 
#                                          exclusivement du repertoire local
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#                 EX3: -stsources multi    lorsque les fichiers proviennent 
#                                          a la fois du repertoire de transit et de
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#
#         debug: oui ou non pour rendre le script bavard.
#                DEFAUT: non
#
#
# ENTREE
#
# SORTIE
#
#
######################################################################



eval `cclargs \
     -sim ",,,," ",,,," "[nom de la run]" \
     -table ",,,," ",,,," "[nom de la table de gestion ]" \
     -temps ",,,," ",,,," "[identificateur temporel associe a une ligne de la table ]" \
     -transitdir ",,,," ",,,," "[acces aux archives ]" \
     -stsources ",,,," ",,,," "[transit, local, ou multi ]" \
     -working ",,,," ",,,," \
     -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
    ++ $*`

######################################################################

set -aex
#test $debug = 'oui' && set -x
case ${debug} in
  oui ) option_verbose=' -v' ;;
  non ) option_verbose='' ;;
esac
######################################################################

jobname=`basename $0` ; banner $jobname


ici=`pwd`


case $working in
    ramdisk)
        WORKING=$RAMDISK/$sim/$temps ;;
    scratch)
        WORKING=$SCRATCH/$sim/$temps  ;;
    *)
        echo 'nous supposons le repertoire de travail est OK'
        echo 'nous avons working= $working'
        WORKING=$working ;;
#	echo "valeur de working non prevue"
#        exit 10
esac

#BIG_TMPDIR=$SCRATCH
BIG_TMPDIR=$WORKING
TMPDIR=${BIG_TMPDIR:=/tmp/$USER/$exp_$$}

#==========================================================================

#WORKING=/home/mgiguere12/postprod/bbj/tmp_statmens

if [ ! -d "$WORKING" ] 
then
    mkdir -p "$WORKING"

fi

cd ${WORKING}



#------------------------------------------------------------------------------
# creation du fichier STAT_MENS_EN_COURS avec la date et l'heure
#------------------------------------------------------------------------------
# date +%d/%m/%C%y' '%T > STAT_MENS_EN_COURS

#------------------------------------------------------------------------------
# Repertoire qui contiendra les fichiers des statistiques mensuelles
#------------------------------------------------------------------------------

# on met les stat-mens dans le repertoire transit


smdir=${transitdir}/${temps}   

#------------------------------------------------------------------------------
# Bloc de calcul des statistiques mensuelles pour le contenu de chaque 
# repertoire de series temporelle 
#------------------------------------------------------------------------------
case ${stsources} in
    local ) liste_rep_se=${transitdir}/${temps}/EXTRA_VAR ;;
#CMIK  transit ) liste_rep_se=${transitdir}/${sim}/${temps} ;;
    transit ) liste_rep_se=${transitdir}/${temps} ;;
#CMIK     multi ) liste_rep_se="${transitdir}/${sim}/${temps} ${WORKING}/${sim}/${temps}_WORK/EXTRA_VAR" ;;
    multi ) liste_rep_se="${transitdir}/${temps} ${transitdir}/${temps}/EXTRA_VAR" ;;
esac

#------------------------------------------------------------------------------
#s assure que pas de variable avec stat quotid dans le transit avant la job
#------------------------------------------------------------------------------
rm -rf ${liste_rep_se}/hursmax_${sim}_${temps}_*
rm -rf ${liste_rep_se}/hursmin_${sim}_${temps}_*
rm -rf ${liste_rep_se}/sfcWindmax_${sim}_${temps}_*
rm -rf ${liste_rep_se}/tasmax_${sim}_${temps}_*
rm -rf ${liste_rep_se}/tasmin_${sim}_${temps}_*

# for rep in ${liste_rep_se}; do
#   if ls ${rep}/*_se.nc > /dev/null
#   then
#       lance_stat_mens.py --nom_sim ${sim} --rep_se ${rep} --rep_sortie ${smdir} --idtime ${temps} ${option_verbose} > $ici/registre_${table}/out_stat_mens_${sim}_${temps} 2>&1

#   else
#       echo "FICHIERS INTROUVABLES DANS LE REPERTOIRE " ${rep}
#       exit 10
#   fi
# done # fin de la boucle sur liste_rep_se

# Bloc pour statmens en parallel
nb_job_sm=20
for rep in ${liste_rep_se}; do
   if ls ${rep}/*_se.nc > /dev/null
   then
 liste_var=`(cd ${rep} && ls *_se.nc) | cut -d '_' -f1`
 printf '%s\n' "$liste_var" | parallel -j $nb_job_sm --halt soon,fail=1 "lance_stat_mens.py --nom_sim $sim --rep_se $rep --rep_sortie $smdir --idtime $temps --var {} > $ici/registre_${table}/out_stat_mens_{}_${sim}_${temps} 2>&1"
   else
	echo "FICHIERS INTROUVABLES DANS LE REPERTOIRE " ${rep}
	exit 10
   fi  
done # fin de la boucle sur liste_rep_se

#------------------------------------------------------------------------------
# on efface le fichier STAT_MENS_EN_COURS
#------------------------------------------------------------------------------
#rm STAT_MENS_EN_COURS 
    
#------------------------------------------------------------------------------
# on va editer la table pour indiquer que post_prod_stat_mens.sh est termine
#------------------------------------------------------------------------------
cd $ici/registre_${table}
test -f out_stat_mens_${temps}.tar && rm out_stat_mens_${temps}.tar
test -f out_stat_mens_${temps}.tar.gz && rm out_stat_mens_${temps}.tar.gz
tar -cvf out_stat_mens_${temps}.tar out_stat_mens_*${temps} && rm -rf out_stat_mens_*${temps}
gzip out_stat_mens_${temps}.tar
cd $ici
#rm -rf  ${WORKING}

######################################################################
echo " $jobname" 'se termine normalement'
