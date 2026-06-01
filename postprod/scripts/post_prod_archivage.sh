#! /bin/bash

#  Version Mars 2024

#  concatenation par an

######################################################################
# NOM: POST_PROD_ARCHIVAGE.SH
#
# AUTEUR: OURANOS JANVIER 2013 - HELENE COTE
#                                 
# REVISIONS:
#
# Juillet 2015     MG    _st ==> _se pour les series temporelles
# Janvier 2017     MG     chmod 700 pour controler les acces aux Archives 
#
#********* 2014/01/15: Attention les commentaires de sont pas a jour ***
# DESCRIPTION: Script qui archive les resultats generes par les 
#              differentes composantes de la chaine de post-production
#              d'une simulation climatique produite a l'aide de MRCC5.
#
#              Selon le contenu du(des) fichier(s) USAGER_*, ce script
#              generera des tarfiles qui seront  
#  genere un fichier dm${run}.tar dont le contenu correspond a celui
#  du ${PATHDM} a l'exception du sous-repertoire series, un fichier 
#  series_${run}.tar contenant un sous-ensemble de ${PATHDM}/series,
#  galchen_${run}.tar contenant un sous-ensemble de ${PATHM} pour chaque
#  mois de la simulation climatique. Les tableaux suivants decrivent
#  les differentes possibilites:
#
#  Dans les cas d'archivage partiel, les listes de variables a
#  conserver se trouvent selon les cas dans les fichier
#   ${BNAME}/DIRECTIVES_SERIES_PRESSION
#   ${BNAME}/DIRECTIVES_DM
#  dont la creation est generee par prepare_prod_diag.sh
#  Ces fichiers respectent la syntaxe suivante          
#   1ere ligne: entete
#   autre(s) ligne(s) : nom du suffixe du fichier USAGER_* suivi
#                       de la liste des fichiers,le tout separe par ":"
#  exemple:
# NOM DU PROJET     FICHIERS
# hydrologie:p1stmn:p1stmx:p1pcp:p1pcpn:p1sno:p1wf:p1wl:p1rnff:p1qfs:p1qfn:p1gt
# scenario:ppshum:ppv:p1su:p1pcp
# associes a USAGER_HYDROLOGIE et USAGER_SCENARIOS  
#
# Un sous-ensemble des fichiers du  ${PATHM} sont conserves pour les 
# calculs du mois suivant ssi fait_bilans=ou et/ou ${BNAME}/QUOTID_GMT
# a ete cree par le extremes_quotid appele via sort_mrc et 
# serie_sort_mrc.sh
#
# HYPOTHESES: 1) le(s) fichier(s) USAGER_* se trouve(nt) dans le
#               repertoire ${BNAME}
#
#     ------------- partie suivante a jour ----------------             
# CLES D'APPEL:
#    sim : Obligatoire. Code d'indentification de la simulation
#
#      temps : Obligatoire. Identificateur temporel pour acceder aux
#              des archives de la simulation climatique. 
#              Format AAAA ou AAAAMM en accord avec la granularite
#              temporelle des archives et par consequent l'increment
#               dans la table.
# 
#      table : Obligatoire. Nom complet de la table de post-production
#
#   stsources: Indique la provenance des fichiers *_st.nc a traiter. 
#              Cette cle peut prendre les valeurs suivantes
#              transit: si les fichiers ne provienent que de 
#                       ${transitdir}/${temps}
#CMIK                        ${transitdir}/${sim}/${temps}
#              local: si les fichiers ne provienent que du repertoire
#                     ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#              multi: combinaison des options transit et local
#              Valeur de defaut: transit
#
#  transitdir: Obligatoire. Repertoire ou se trouve l'arborescence
#              des series temporelles brutes du modele
#              Defaut: /dmf2/climato/transit
# 
#    postdir : Obligatoire. Nom du repertoire contenant tous les fichiers
#              et sous-repertoires de travail nessaire a la chaine de
#              post-production de la simulation.
#              EX: /expl5/prod1/postprod
#
#      tchunk : Obligatoire. Parametre pour le chunking en fonction
#               du temps. 
#               Defaut: 250
#
#    lonchunk : Obligatoire. Parametre pour le chunking en fonction
#               de la longitude. 
#               Defaut: 50
#
#    latchunk : Obligatoire. Parametre pour le chunking en fonction
#               de la latitude. 
#               Defaut: 50
#
#      zchunk : Obligatoire. Parametre pour le chunking en fonction
#               de la verticale. 
#               Defaut: 1
#
#  efface_original : Active le menage des sous-reportoires temporaires
#                    Defaut: oui
#
#  debug : rend le script bavard (set -x). Defaut non 
#
###################################################################### 

eval `cclargs \
     -sim ",,,," ",,,," "[nom de la run]" \
     -temps ",,,," ",,,," "[identificateur temporel AAAA ou AAAAMM]" \
     -stsources "transit" "transit" "[transit, local ou multi ]" \
     -transitdir "/dmf2/climato/transit" "/dmf2/climato/transit" "[ repertoire archives en transit ]" \
     -rep_archivage  ",,,," ",,,," \
     -working ",,,," ",,,," \
     -file ",,,," ",,,," \
     -table ",,,," ",,,," "[nom de la table de gestion ]" \
     -tchunk "250" "250" "[reglage du chunking selon interval archivage ]" \
     -lonchunk "50" "50" "[reglage du chunking selon la longitude ]" \
     -latchunk "50" "50" "[reglage du chunking selon la latitude ]" \
     -zchunk "1" "1" "[reglage du chunking selon la verticale ]" \
     -debug "non" "non" "[si = oui, rend le script bavard (i.e. set -x)]" \
     -efface_original "oui" "oui" "[menage de tous les sous-repertoires]" \
    ++ $*`

######################################################################

set -ae

test $debug = 'oui' && set -x

HOST=`hostname | cut -d'.' -f1`

######################################################################
# Bloc de definition de fonctions

#----------------------------------------
# Definir si c'est une annee bissextile
#   Entree   : annee
#   Sortie   : 1/0 bissextile/non bissextile
#   appel    : bissextile annee
#-----------------------------------------
bissextile ()
{
  date=$1
  i=`echo $date | cut -c1-4`
  r_4=`echo $i | awk '{print $1 % 4}'`
  r_100=`echo $i | awk '{print $1 % 100}'`
  r_400=`echo $i | awk '{print $1 % 400}'`
  if [ $r_4 -eq 0 -a $r_100 -ne 0 -o $r_400 -eq 0 ] ; then
    echo 1
  else
    echo 0
  fi
}

#----------------------------------------
# A partir du type de calendrier defini selon
# les standard "NetCDF Climate and Forecast (CF)
# Metadata Conventions", de l'annee et du mois,
# obtenir le bon nombre de jour dans le mois
#
#  calendriers supportes: gregorian, standard
#                        noleap, 365_day, 360_day
#  annee: format AAAA
#   mois: format MM
#----------------------------------------------
nb_jours_ds_mois ()
{
  calendrier=$1
  annee=$2
  mois=$3

  case ${mois} in
    01 | 03 | 05 | 07 |\
         08 | 10 | 12 ) if [ "${calendrier}" = "360_day" ]; then
                          nbjours=30
                        else
                          nbjours=31
                        fi ;;

   04 | 06 |  09 | 11 ) nbjours=30 ;;

                   02 ) case ${calendrier} in
                       '360_day' ) nbjours=30 ;;
                       'noleap' |\
                        '365_day') nbjours=28 ;;  
                    'gregorian' |\
                    'gregorien' |\
                      'standard' ) if [ `bissextile ${annee}` -eq 1 ]
                                   then
                                     nbjours=29
                                   else
                                     nbjours=28
                                   fi ;;
                        esac ;;
  esac
  echo $nbjours
}


function prepare_export {
set -e


    stfile=${new_file}
    prefix=${stfile%_${temps}_se.nc}
  
    #--------------------------
    # selection temporelle
    #--------------------------
    for mois in ${liste_mois}; do

	annee=`echo ${mois} | cut -c1-4`
	month=`echo ${mois} | cut -c5-6`
	lastday=`nb_jours_ds_mois ${calendrier} ${annee} ${month}`

	cdo selyear,${annee}   ${rep}/${stfile} ${WORKING}/trim_${stfile}

	mv  ${WORKING}/trim_${stfile} ${WORKING}/nc4c_${stfile}


	#nouveau

	if ncks --cdl -m ${WORKING}/nc4c_${stfile} | cut -d ':' -f 1 | cut -d '=' -s -f 1  | sed -e 's/^ *//' | grep "^lev"
	then

	    echo "$stfile has lev"

	    # Convert to NC3 because ncrename cant rename a coord in nc4 (the bug is ~10 yrs old)

# 	    ncks -r
	    ncks -5 -O ${WORKING}/nc4c_${stfile} ${WORKING}/tmp_$stfile

	    ncrename -O -h -v lev,sfctype -d lev,sfctype ${WORKING}/tmp_$stfile  ${WORKING}/tmp2_$stfile
	    mv  ${WORKING}/tmp2_$stfile  ${WORKING}/tmp_$stfile

	    #  	    ncrename -O -h -v lev,sfctype ${WORKING}/tmp_$stfile  ${WORKING}/tmp2_$stfile
	    #	    ncrename -O -h -d lev,sfctype  ${WORKING}/tmp2_$stfile  ${WORKING}/tmp_$stfile

	    ncatted -h -a long_name,sfctype,o,c,"Surface type" -a axis,sfctype,d,, -a coordinate_defines,sfctype,d,, -a standard_name,sfctype,o,c,"area_type" -a units,sfctype,d,, -a positive,sfctype,d,, -a flag_values,sfctype,c,d,"1.,2.,3.,4.,5.,6.,7." -a flag_meanings,sfctype,c,c,"ice_free_land land_ice ice_free_sea sea_ice all_area_types urban fresh_free_water" ${WORKING}/tmp_$stfile

	    # revenir en netcdf4

	    ncks -O --fl_fmt=netcdf4  ${WORKING}/tmp_$stfile ${WORKING}/nc4c_${stfile}
            rm ${WORKING}/tmp_$stfile

	fi


	#nouveau


	if [ "${zchunk}" -gt 0 -o "${lonchunk}" -gt 0 -o  "${latchunk}" -gt 0 -o  "${tchunk}" -gt 0 ]
	then

	    #------------------------
	    # Chunking et compression
	    #------------------------

	    ncks -O --chunk_policy g3d --cnk_dmn plev,${zchunk} --cnk_dmn rlon,${lonchunk} --cnk_dmn rlat,${latchunk} --cnk_dmn time,${tchunk} --cnk_dmn sdepth,1 --cnk_dmn sfctype,1 --baa=8 --ppc default=12 --cmp=dfl,6 ${WORKING}/nc4c_${stfile} ${WORKING}/${stfile}

	    rm ${WORKING}/nc4c_${stfile}
	else
	    ncks -O --baa=8 --ppc default=12 --cmp=dfl,6 ${WORKING}/nc4c_${stfile}  ${WORKING}/${stfile}
	fi

	#------------------------
	# modification du time units
	#------------------------

	if [ -n "$NOUV_TIME_UNITS" ]
	then

	    # si NOUV_TIME_UNITS est defini on change le time_units

	    change_time_units.py -i ${WORKING}/${stfile} -o ${WORKING}/${stfile}_se_nouv_time_units.nc  --nouveau_time_units "$NOUV_TIME_UNITS"

	    mv ${WORKING}/${stfile}_se_nouv_time_units.nc ${WORKING}/${stfile}
	fi


	mv  ${WORKING}/${stfile}  ${rep}




    done


}


######### Fin des fonctions ####################################

jobname=`basename $0` ; banner $jobname


rep_sortie=${homedir}/registre_table_postprod_${sim}

#------------------------------------------------------------------------------
# Generalites
#------------------------------------------------------------------------------

robodir=${rep_archivage}

timesize=`echo ${temps} | wc -c | awk '{print $1 -1}'`

case ${timesize} in 
    6) liste_mois=${temps} ;;
    *) echo 'format YYYYMM obligatoire ; exit' ; exit 2

esac

mois=`echo ${temps} | cut -c5-6`
an=`echo ${temps} | cut -c1-4`

WORKING=$working

# attention, ici decembre ou dernier mois
# faire un liste de $transitdir pour la variable mais tous les mois

VAR=`basename $file  | cut -f1 -d_ `
listeFILE=`ls -x ${transitdir}/$an??/${VAR}_*_se.nc`
new_file=${VAR}_${sim}_${an}_se.nc
first=`echo $listeFILE | awk '{print $1}'`

eval `ncks  -m -v time ${first} | grep "calendar"| cut -f2 -d: | sed 's/ //g'`
calendrier=$calendar


# il faut avoir une dimension "record"  sur le premier fichier (dans notre cas time)

ncks -O -h --mk_rec_dmn time $first $first


# Concatenation  des mois pour l'annee
# cdo empeche les doublons avec la variable SKIP_SAME_TIME=1
# -f format netcdf4-classic -O overwrite

export SKIP_SAME_TIME=1

rep="${transitdir}/${an}"

rm -f "${rep}/${new_file}"
cdo -O -f nc4c mergetime  $listeFILE   "${rep}/${new_file}"

echo " apres cdo mergetime"

# a la fin, toutes les series devraient etre a un seul endroit: $rep/series


prepare_export




exit 0

######################################################################
echo " $jobname" 'se termine normalement'
