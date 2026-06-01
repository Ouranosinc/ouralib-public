#! /bin/sh

# NOM: LANCE_TRAITE_ARCH_NC.SH
#
# AUTEUR: OURANOS, SEPTEMBRE 2013 - Helene Cote
#
# REVISIONS
#
# DESCRIPTION: Script de lancement pour traite_arch_sm_st_nc.sh
#              qui place dans une arborescence les fichiers netCDF 
#              contenant les statistiques mensuelles (sm) et les 
#              series temporelles a la frequence d'archivage (st)
#              d'une simulation MRCC5
#
# HYPOTHESES: Toutes les simulations traitees doivent partager les
#             valeurs pour les cles -smdir -stdir -smhost -sthost
#             -time_incr -traitedir
#
# APPEL: 
#      siminfos: Chaine de caracteres contenant l'identificateur
#                de la simulation, l'annee du debut et l'annnee
#                de la fin de la simulation separes par "_". Il
#                est possible d'enchainer plusieurs simulations
#                en separant leur chaine de caractere respectives
#                par ":"
#                EX: -siminfos bak_1992_2010
#                EX: -siminfos bak_1992_2010:bbb_1958_2100
# 
#        smdir: Repertoire ou se trouve l'arborescence ${sim}/statmens 
#               dans laquelle sont archives les tarfiles contenant les 
#               statistiques mensuelles.
#               EX: -smdir /expl5/climato/ARCH2 
#
#       smhost: Serveur qui controle le disque ou se trouve ${smdir}
#               EX: -smhost medee
#
#        stdir: Repertoire ou se trouve l'arborescence ${sim}/series 
#               dans laquelle sont archives les tarfiles contenant les 
#               series temporelles a la frequence d'archivage.
#               EX: /dmf2/climato/arch
# 
#       sthost: Serveur qui controle le disque ou se trouve ${stdir}
#               EX: -sthost hera
#
#
#    time_incr: an ou mois selon que les fichiers de statistiques
#               mensuelles contiennent les resulats pour les 12 mois
#               ou un seul. Doit correspondre a la meme valeur que
#               celle utilisee pour la table de post-production de
#               la simulation
#               EX: -time_incr mois
#
#    traitedir: Repertoire de travail pour l'execution du script
#               traite_arch_sm_st_nc.sh
#               
#       
# ENTREE:
#
# SORTIE:
#
#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

eval ` cclargs \
       -siminfos ",,,," ",,,," \
       -smdir ",,,," ",,,," \
       -stdir ",,,," ",,,," \
       -smhost ",,,," ",,,," \
       -sthost ",,,," ",,,," \
       -time_incr ",,,," ",,,," \
       -traitedir ",,,," ",,,," \
       ++ $*`

set -e

ici=`pwd`

infos_des_runs=`echo ${siminfos} | sed "s/:/ /g"`

for infos in ${infos_des_runs} ; do
  sim=`echo ${infos} | cut -d'_' -f1`
  date_ini=`echo ${infos} | cut -d'_' -f2`
  date_fin=`echo ${infos} | cut -d'_' -f3`

  traite_arch_sm_st_nc.sh \
  -sim ${sim} \
  -smdir ${smdir} \
  -stdir ${stdir} \
  -smhost ${smhost} \
  -sthost ${sthost} \
  -date_ini ${date_ini} \
  -date_fin ${date_fin} \
  -time_incr ${time_incr} \
  -traitedir ${traitedir} > ${ici}/out_traite_nc_${sim} 2>&1
done 

#-----------------------------------------------------------
echo " $jobname " ' se termine normalement '
