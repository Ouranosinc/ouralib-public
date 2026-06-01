#! /bin/sh

# NOM: TERMES_BILAN_RADIATIF
#
# AUTEUR: OURANOS, OCTOBRE 2012 - HELENE COTE
#
# REVISIONS
# Août    2024, Pascal Bourgault : MRCC6 - Codage en dur des variables à caculer
#
# Decembre 2016, Helene Cote 
#                                1) Refonte majeure
#                                    le calcul de tous les termes est controler a partir des 
#
# Fevrier 2016, Helene Cote : Ajout du calcul de rsus (rsus=rss-rsds) qui ne sera plus
#                             une soirtie brute de MRCC5
#
# Janvier 2016, Helene Cote  : 1) Ajout du calcul de rlus (rlus=rlds-rls) qui ne sera plus
#                                                      une sortie brute de MRCC5
#                                                  2) Modification du calcul de rlaa (rlaa=rls-rlut) pour reduire
#                                                      le nombre de i/o
# Decembre 2015, Helene Cote : Modifier le script pour tenir compte du fait que 
#                                                 les variables peuvent etre compressees.
#
# Octobre 2015, Helene Cote :  Remplacer les calculs fait par des commandes cdo qui 
#                                              altrent certains attributs par leur equivalent nco
# Juillet 2015   MG   les extensions  _st  ==> _se  pour les series temporelles
#
# DESCRIPTION: Generer les termes manquants du bilan radiatif a partir des autres 
#              variables deja disponibles.
#              Les calculs sont effectues sur des series temporelles archivees a une frequence
#              de quelques heures qui varie selon l'origine des donnees.
#              Les termes manquants sont generes a condition que tous leurs intrants
#              soient archives a la meme frequence.
# 
#         Pour modifier la liste des variables calculées ici, il faut modifier
#         la variable "RADIATION_VARS" donnée au début du script.
#                        
# HYPOTHESES 
#
# APPEL:
#
# ENTREE: Series de variables du bilan radiatif en format netCDF 
#         disponible a la frequence d'archivage
# 
#
# SORTIE:
#
#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

#----------------------------------------------------------------
# Liste des variables voulues pour le bilan radiatif en format netCDF
#-----------------------------------------------------------------
# Aussi possible : rst rnt rns, rlaa
# Les intrants sont rss, rsds, rls, rlds, rsut et/ou rlut
RADIATION_VARS='rsus rlus rsaa'

#=====================================================
#  Debut du traitement
#=====================================================
eval `cclargs \
    -exp ,,,, ,,,, \
    -IDTIME ,,,, ,,,, \
    -archdir ,,,, ,,,, \
    -destdir ,,,, ,,,, \
    -dirvarlists ,,,, ,,,, \
    -working ,,,, ,,,, \
    ++ $*`

set -e

dollar='$'
cd $working
ici=`pwd`
SIM=$exp
#  liste_de_base=${variables_connues}
CHEMIN_ENTREE=${archdir}/${IDTIME}
CHEMIN_SORTIE=${destdir}/${IDTIME}

#mik   OURALIB=/home/prod/OURALIB/versions/V1.4.0

#----------------------------------------------------------
# Verification des repertoires et des variables d'environnement
#----------------------------------------------------------
if [ -z "${SIM}" ] ; then
  echo 'Identification de la simulation inconnue' ; exit 10
fi

if [ -z "${IDTIME}" ] ; then
  echo 'Identification temporelle inconnue pour les fichiers a traiter' ; exit 11
fi

if [ ! -d "${CHEMIN_ENTREE}" ] ; then 
  echo "REPERTOIRE $CHEMIN_ENTREE INEXISTANT" ;  exit 12
fi

if [ ! -d "${CHEMIN_SORTIE}" ] ; then
    echo "CREATION DU REPERTOIRE $CHEMIN_SORTIE/${IDTIME}"
    mkdir -m 755 -p "${CHEMIN_SORTIE}"
fi

if [ ! -d "${dirvarlists}" ] ; then
    echo "REPERTOIRE DES DIVERSES LISTES DE VARIABLES INACCESSIBLE ${dirvarlists}"
    exit 13 
fi

#-----------------------------------------------------------
# La liste des variables secondaires 
# a calculer. Si elles se trouvent dans le repertoire 
# de travail ou dans de repertoire de sortie, elles doivent
# etre eliminees.
# On dresse la liste des intrants requis pour le calcul de 
# ces variables secondaires
#-----------------------------------------------------------
VAR_TO_GET="${RADIATION_VARS}"

tmp_intrants=''

for vvv in ${VAR_TO_GET} ; do
  touch ${ici}/${vvv}_${SIM}_${IDTIME}_se.nc
  rm ${ici}/${vvv}_${SIM}_${IDTIME}_se.nc
  touch ${CHEMIN_SORTIE}/${vvv}_${SIM}_${IDTIME}_se.nc
  rm ${CHEMIN_SORTIE}/${vvv}_${SIM}_${IDTIME}_se.nc
  intrants=`cat ${OURALIB}/data/${vvv}.dat | grep "intrants_nc" | cut -d'=' -f2 | sed "s/'//g" `
  tmp_intrants="${tmp_intrants}${intrants} "
done

all_intrants=`echo ${tmp_intrants} | tr ' ' '\12' | sort -u | tr '\12' ' '`

#------------------------------------------------------------
# Verifier l'acces aux intrants ainsi et verifier 
# qu'ils ont ete archives a la meme frequence
#------------------------------------------------------------
for iii in ${all_intrants} ; do
  if [ -s ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc ] ; then

#      echo "frequence_${iii}="`cdo -b 32 showtime ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc | awk '{print $2-$1}'` >> ${ici}/FREQUENCES_PRIMAIRES_${IDTIME}

      tocheck=${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc
      
      date1=`cdo -b 32 showtimestamp $tocheck | grep -v cdo | head -1 | awk '{ print $1}' | sed 's/T/ /g'`
      date2=`cdo -b 32 showtimestamp $tocheck | grep -v cdo | head -1 | awk '{ print $2}' | sed 's/T/ /g'`
      
      STARTTIME=$(date -d "${date1} UTC" +%s)
      ENDTIME=$(date -d "${date2} UTC" +%s)

      echo "frequence_${iii}=$((ENDTIME-STARTTIME))"  >> ${ici}/FREQUENCES_PRIMAIRES_${IDTIME}

  else
     echo "${jobname} : "" LA VARIABLE PRIMAIRE " ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc " EST INTROUVABLE "
     echo " CERTAINES VARIABLES LIEES AU BILAN RADIATIF NE POURRONT PAS ETRE CALCULEES "
     exit 30
  fi
done

nb_freq_prim=`cat ${ici}/FREQUENCES_PRIMAIRES_${IDTIME} | cut -d'=' -f2 | sort -u | wc -w | awk '{print $1}'`
if [ ${nb_freq_prim} -ne 1 ] ; then
 echo " LES VARIABLES UTILISEES EN INTRANT NE SONT PAS TOUTES ARCHIVEES A LA MEME FREQUENCE "
 exit 40
fi

#-------------------------------------------------
# Calcul des variables de la liste VAR_TO_GET avec 
# mise a jour des attributs dans les fichiers crees 
# Toutes les infos relatives a la variable, incluant la formule,
# sont extraites du fichier var.dat
#-------------------------------------------------
if [ -n "${VAR_TO_GET}" ]  ; then
  for sss in ${VAR_TO_GET} ; do

     fich_sortie=${CHEMIN_SORTIE}/${sss}_${SIM}_${IDTIME}_se.nc
     vardat=${OURALIB}/data/${sss}.dat
     intrants_sss=`cat $vardat | grep intrants_nc | cut -d'=' -f2 | sed "s/'//g"`
     no_intr=1

     for intrant in ${intrants_sss} ; do
        if [ ${no_intr} -eq 1 ] ; then
           cp ${CHEMIN_ENTREE}/${intrant}_${SIM}_${IDTIME}_se.nc ${ici}/all_intrants_${sss}_${SIM}_${IDTIME}_se.nc
        else
           ncks -A -v ${intrant} ${CHEMIN_ENTREE}/${intrant}_${SIM}_${IDTIME}_se.nc ${ici}/all_intrants_${sss}_${SIM}_${IDTIME}_se.nc
        fi
        no_intr=`expr ${no_intr} + 1 `
       done # fin de la boucle sur les intrants de sss

       formule=`cat $vardat | grep "formule=" | sed 's/formule=//g' |sed "s/ //g" | sed "s/'//g"`
 
       ncap2 -s "${formule}" -v --coords ${ici}/all_intrants_${sss}_${SIM}_${IDTIME}_se.nc ${ici}/${sss}_${SIM}_${IDTIME}_se.nc
     
     #------------------------------
     # Inclure les variables qui definissent 
     # la grille regionale a partir du fichier du
     # dernier intrant
     #----------------------------
       ncks -3 -A -v lat,lon,rotated_pole ${CHEMIN_ENTREE}/${intrant}_${SIM}_${IDTIME}_se.nc ${ici}/${sss}_${SIM}_${IDTIME}_se.nc

# GEM              ncks -3 -A -v lat,lon,rotated_pole,time_bnds ${CHEMIN_ENTREE}/${intrant}_${SIM}_${IDTIME}_se.nc ${ici}/${sss}_${SIM}_${IDTIME}_se.nc
      
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   
      ncatted -a cell_measures,${sss},o,c,"${cellmeasures}" -a long_name,${sss},o,c,"${longname}" -a standard_name,${sss},o,c,"${stdname}" -a units,${sss},o,c,"${units}" ${ici}/${sss}_${SIM}_${IDTIME}_se.nc

      cp ${ici}/${sss}_${SIM}_${IDTIME}_se.nc ${fich_sortie}

      rm -rf ${ici}/${sss}_${SIM}_${IDTIME}_se.nc
      rm -rf ${ici}/all_intrants_${sss}_${SIM}_${IDTIME}_se.nc
      rm -rf ${ici}/formule_${sss}_${SIM}_${IDTIME}.nco

  done # fin de la boucle sur VAR_TO_GET
fi #fin du test existence VAR_TO_GET

rm -f ${ici}/FREQUENCES_PRIMAIRES_${IDTIME}

#======= Fin du traitement ====================================
echo " $jobname " ' se termine normalement '
