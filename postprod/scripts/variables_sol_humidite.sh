#! /bin/sh

# NOM: VARIABLES_SOL_HUMIDITE.SH
#
# AUTEUR: OURANOS, JANVIER  2016 - HELENE COTE
#   ***** LES COMMENTAIRES NE SONT PAS A JOUR ******
# REVISIONS
# Ouranos, Août      2024 - Pascal Bourgault
#                           MRCC6 - Codage en dur des variables calculées.
#
# Ouranos, Octobre 2016 - Helene Cote
#                            Refonte majeure
#                            1. Introdution 
#
# Ouranos, Mars      2016 - Helene Cote
#                           1) Ajout du calcul de mrsos qui correspondant  la
#                               a la plus haute couche de 10 cm (uppermost 10 cm)
#
# Ouranos, Fevrier   2016 - Helene Cote
#                           1) lwsl change pour mrsll
#                           2) fwsl change pour mrsfl
#                           3) Ajout de mrfso (mrfso=mrsfl.total(lev))
#                           4) Ajout de mrlso (mrlso=mrsll.total(lev))
#   
# DESCRIPTION: Calcul de diverses variables secondaires reliees 
#              a l'humidite dans le sol a partir de d'autres variables netcdf 
#              primaires deja disponibles.
# 
#              Les calculs sont effectues sur des series temporelles archivees a une frequence
#              de quelques heures qui varie selon l'origine des donnees.
#              Les termes manquants sont generes a condition que tous leurs intrants
#              soient archives a la meme frequence.
# 
#              Relations entre les diverses variables
#              **********************************
#              mrsol = mrsll + mrsfl
#              mrso = mrsol.total(lev)
#              mrfso = mrsfl.total(lev)
#              mrlso = mrsll.total(lev)
#              mrsos = mrsol(lev[17])
#              **********************************
#                        
#         Pour modifier la liste des variables calculées ici, il faut modifier
#         la variable "SOIL_MOISTURE_VARS" donnée au début du script.
#
# HYPOTHESES 
#
# APPEL:
#
# ENTREE: Series de variables d'humidite dans le sol en format netCDF 
#         disponibles a la frequence d'archivage
# 
#
# SORTIE:
#
#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

set -e

#----------------------------------------------------------------
# Liste des variables voulues en format netCDF
#-----------------------------------------------------------------
# Aussi possible : mrsll mrlso
# Toutes ont comme intrants volmrsll et/ou volmrsfl
SOIL_MOISTURE_VARS='mrsfl mrsol mrso mrfso mrsos' 

#=====================================================
#  Debut du traitement
#=====================================================
dollar='$'
 
eval `cclargs \
    -exp ",,,," ",,,," \
    -IDTIME ",,,," ",,,," \
    -archdir ",,,," ",,,," \
    -destdir ",,,," ",,,," \
    -dirvarlists ",,,," ",,,," \
    -gemclimsetdir ",,,," ",,,," \
    -working ",,,," ",,,," \
    ++ $*`

cd $working
ici=`pwd`

#OURALIB=/home/prod/OURALIB/versions/V1.4.0

CONFIG=$gemclimsetdir/configexp.cfg

SIM=$exp
CHEMIN_ENTREE=${archdir}/${IDTIME}
CHEMIN_SORTIE=${destdir}/${IDTIME}

. ${CONFIG}
AAAA=`echo ${CLIMAT_startdate} | cut -c 1-4`
MM=00
IDTIME0="$AAAA$MM"
BEDROCK=$HOME/${archdir}/${IDTIME0}/dtb_${SIM}_fx.nc \
 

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
    exit 10 
fi

if [ ! -s "${gemclimsetdir}/gem_settings.nml" ] ; then
#    if [ ! -s "${gemclimsetdir}/gemclim_settings.nml" ] ; then
    echo "FICHIER  ${demclimsetdir}/gemclim_settings.nml  INACCESSIBLE "
    exit 20 
fi

#-----------------------------------------------------------
# La liste des variables secondaires
# a calculer. Si elles se trouvent dans le repertoire 
# de travail ou dans de repertoire de sortie, elles doivent
# etre eliminees.
# On dresse la liste des intrants requis pour le calcul de 
# ces variables secondaires
#-----------------------------------------------------------
VAR_TO_GET=${SOIL_MOISTURE_VARS}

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
      
      STARTTIME=$(date -d "${date1}" +%s)
      ENDTIME=$(date -d "${date2}" +%s)

      echo "frequence_${iii}=$((ENDTIME-STARTTIME))"  >> ${ici}/FREQUENCES_PRIMAIRES_${IDTIME}

     
  else
     echo "${jobname} : "" LA VARIABLE PRIMAIRE " ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc " EST INTROUVABLE "
     echo " CERTAINES VARIABLES LIEES AU CONTENU EN DU SOL NE POURRONT PAS ETRE CALCULEES "
     exit 30
  fi
done

nb_freq_prim=`cat ${ici}/FREQUENCES_PRIMAIRES_${IDTIME} | cut -d'=' -f2 | sort -u | wc -w | awk '{print $1}'`
if [ ${nb_freq_prim} -ne 1 ] ; then
 echo " LES VARIABLES UTILISEES EN INTRANT NE SONT PAS TOUTES ARCHIVEES A LA MEME FREQUENCE "
 exit 40
fi

#--------------------------------------------------------------
# Si les intrants sont des fractions volumetriques
# (m3/m3) on doit les convertir en contenu en eau
# exprime en kg/m2) en tenant compte de la profondeur
# du bedrock
#--------------------------------------------------------------

for iii in ${all_intrants} ; do
 if [ ${iii} = 'volmrsll' -o ${iii} = 'volmrsfl' ] ; then
   if [ ! -s ${gemclimsetdir}/${SIM}_coeff_conv_eau_couches_sol.nc ] ; then
     coeff_conv_eau_couches_sol.sh \
     -moistfile ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc \
     -bedrockfile ${BEDROCK} \
     -gemclimsetfile ${gemclimsetdir}/gemclim_settings.nml \
     -sim ${SIM} \
     -dirout ${ici}

#          coeff_conv_eau_couches_sol.sh \
#     -moistfile ${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc \
#     -bedrockfile ${CHEMIN_ENTREE}/bedrock_${SIM}_${IDTIME}_se.nc \
#     -gemclimsetfile ${gemclimsetdir}/gemclim_settings.nml \
#     -sim ${SIM} \
#     -dirout ${ici}

     if [ ! -s ${gemclimsetdir}/${SIM}_coeff_conv_eau_couches_sol.nc ] ; then
      cp ${ici}/${SIM}_coeff_conv_eau_couches_sol.nc ${gemclimsetdir}
     fi
     coefficient=${ici}/${SIM}_coeff_conv_eau_couches_sol.nc 
   else
     coefficient=${gemclimsetdir}/${SIM}_coeff_conv_eau_couches_sol.nc
   fi

   # Effectuer la conversion
   fich_ori=${CHEMIN_ENTREE}/${iii}_${SIM}_${IDTIME}_se.nc
   cp ${gemclimsetdir}/${SIM}_coeff_conv_eau_couches_sol.nc coeff4${iii}_${SIM}_${IDTIME}.nc
   ncks -A ${fich_ori} coeff4${iii}_${SIM}_${IDTIME}.nc
   case ${iii} in
    volmrsfl ) ncap2 -O -s 'mrsfl=volmrsfl*coeff' -v --coords coeff4${iii}_${SIM}_${IDTIME}.nc ${ici}/mrsfl_${SIM}_${IDTIME}_se.nc ;;
    volmrsll ) ncap2 -O -s 'mrsll=volmrsll*coeff' -v --coords coeff4${iii}_${SIM}_${IDTIME}.nc ${ici}/mrsll_${SIM}_${IDTIME}_se.nc ;;
   esac
   watcont_iii=`echo ${iii} | sed "s/vol//g"`
   ncks  -A -v lat,lon,rotated_pole ${fich_ori} ${ici}/${watcont_iii}_${SIM}_${IDTIME}_se.nc
   unites=`cat $OURALIB/data/${watcont_iii}.dat | grep units | sed 's/;//g' | cut -d'=' -f2`
   ncatted -a units,${watcont_iii},o,c,"${unites}" ${ici}/${watcont_iii}_${SIM}_${IDTIME}_se.nc
 fi
 rm -rf coeff4${iii}_${SIM}_${IDTIME}.nc
done

#-------------------------------------------------
# Calcul des variables de la liste FINAL avec 
# mise a jour des attributs dans les fichiers crees 
#-------------------------------------------------
if [ -n "${VAR_TO_GET}" ]  ; then
  for sss in ${VAR_TO_GET} ; do

    if [ "${sss}" = "mrsol" -o "${sss}" = "mrso" -o "${sss}" = "mrsos" ] ; then
      in_mrsol=${ici}/mrsol_${SIM}_${IDTIME}_se.nc

      if [ ! -s ${in_mrsol} ] ; then 
        in_mrsll=${ici}/mrsll_${SIM}_${IDTIME}_se.nc
        in_mrsfl=${ici}/mrsfl_${SIM}_${IDTIME}_se.nc

        cp ${in_mrsll} ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc
        ncks -A -v mrsfl ${in_mrsfl} ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc

        ncap2 -O -s "mrsol=mrsll+mrsfl" -v --coords ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc ${ici}/mrsol_${SIM}_${IDTIME}_se.nc
        ncks -3 -A -v lat,lon,rotated_pole ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc ${ici}/mrsol_${SIM}_${IDTIME}_se.nc
#bel        ncks -4 -A -v lat,lon,rotated_pole ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc ${ici}/mrsol_${SIM}_${IDTIME}_se.nc
        rm -rf ${ici}/mrsll_mrsfl_${SIM}_${IDTIME}.nc
      fi 
    fi 
    
    #-----------------------------------
    #  mrsol : finir
    #-----------------------------------
    if [ "${sss}" = "mrsol" ] ; then
      in_mrsol=${ici}/mrsol_${SIM}_${IDTIME}_se.nc
      fich_mrsol=${CHEMIN_SORTIE}/mrsol_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrsol.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   

      ncatted -a cell_measures,mrsol,o,c,"${cellmeasures}" -a long_name,mrsol,o,c,"${longname}" -a standard_name,mrsol,o,c,"${stdname}" -a units,mrsol,o,c,"${units}" ${ici}/mrsol_${SIM}_${IDTIME}_se.nc

      #BELUGA<                                                                                                                                                                               # probleme car a ce niveau mrsfl est en netcdf4 et dans stat_mens(partie python)  probleme, mettre en netcdf-3                                                                    
      file1=${ici}/mrsol_${SIM}_${IDTIME}_se.nc
      ncks -3 $file1 ./TmPfIlE_$$
      mv TmPfIlE_$$ $file1
      #BELUGA>           

      cp ${ici}/mrsol_${SIM}_${IDTIME}_se.nc ${fich_mrsol}
    fi # fin du calcul de sss=mrsol  

    #-----------------------------------
    #  mrsos : calculer et finir
    #-----------------------------------
    if [ "${sss}" = "mrsos" ] ; then    
      fich_mrsos=${CHEMIN_SORTIE}/mrsos_${SIM}_${IDTIME}_se.nc
      in_mrsol=${ici}/mrsol_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrsos.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   

      #---------------------------------------------------------
      # On selectionne la couche la plus pres de la surface par la
      # valeur de son niveau plutot que par son indice afin de garantir
      # le succes de l'operation meme si on change la coordonnee verticale
      # ou l'ordre d'enregistrement du fichier
      #---------------------------------------------------------
      upmost10cm=`cdo showlevel ${in_mrsol} | tr ' ' '\12' | sort -n | tr '\12' ' ' | awk '{printf "%.2f", $1}'` 
      ncks -d sdepth,${upmost10cm},${upmost10cm} ${in_mrsol} ${ici}/mrsos_${SIM}_${IDTIME}_se.nc
#MIK      ncks -d lev,${upmost10cm},${upmost10cm} ${in_mrsol} ${ici}/mrsos_${SIM}_${IDTIME}_se.nc
      ncrename -v mrsol,mrsos ${ici}/mrsos_${SIM}_${IDTIME}_se.nc
      ncatted -a cell_measzures,mrsos,o,c,"${cellmeasures}" -a long_name,mrsos,o,c,"${longname}" -a standard_name,mrsos,o,c,"${stdname}" -a units,mrsos,o,c,"${units}" ${ici}/mrsos_${SIM}_${IDTIME}_se.nc

      # Eliminer du resultat final, la dimension verticale et les attributs associes
      ncwa -O -a sdepth -d sdepth,0,0 ${ici}/mrsos_${SIM}_${IDTIME}_se.nc ${fich_mrsos}
#MIK      ncwa -O -a lev -d lev,0,0 ${ici}/mrsos_${SIM}_${IDTIME}_se.nc ${fich_mrsos}
    fi  # Fin du calcul de sss=mrsos

    #-----------------------------------
    #  mrso : calculer et finir
    #-----------------------------------
    if [ "${sss}" = "mrso" ] ; then    
      fich_mrso=${CHEMIN_SORTIE}/mrso_${SIM}_${IDTIME}_se.nc
      in_mrsol=${CHEMIN_SORTIE}/mrsol_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrso.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   

#MIK      ncap2 -s 'mrso=mrsol.total($lev)' -v --coords ${in_mrsol} ${ici}/mrso_${SIM}_${IDTIME}_se.nc
      ncap2 -s 'mrso=mrsol.total($sdepth)' -v --coords ${in_mrsol} ${ici}/mrso_${SIM}_${IDTIME}_se.nc
      ncks -3 -A -v lat,lon,rotated_pole ${in_mrsol} ${ici}/mrso_${SIM}_${IDTIME}_se.nc
#bel      ncks -4 -A -v lat,lon,rotated_pole ${in_mrsol} ${ici}/mrso_${SIM}_${IDTIME}_se.nc
      ncatted -a cell_measures,mrso,o,c,"${cellmeasures}" -a long_name,mrso,o,c,"${longname}" -a standard_name,mrso,o,c,"${stdname}" -a units,mrso,o,c,"${units}" ${ici}/mrso_${SIM}_${IDTIME}_se.nc

      # Eliminer du resultat final, la dimension verticale et les attributs associes
      ncwa -O -a sdepth -d sdepth,0,0 ${ici}/mrso_${SIM}_${IDTIME}_se.nc ${fich_mrso}
#MIK      ncwa -O -a lev -d lev,0,0 ${ici}/mrso_${SIM}_${IDTIME}_se.nc ${fich_mrso}
    fi  # Fin du calcul de sss=mrso

    #-----------------------------------
    #  mrsfl : finir
    #-----------------------------------
    if [ "${sss}" = "mrsfl" ] ; then
      in_mrsfl=${ici}/mrsfl_${SIM}_${IDTIME}_se.nc
      fich_mrsfl=${CHEMIN_SORTIE}/mrsfl_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrsfl.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   

      ncatted -a cell_measures,mrsfl,o,c,"${cellmeasures}" -a long_name,mrsfl,o,c,"${longname}" -a standard_name,mrsfl,o,c,"${stdname}"  -a units,mrsfl,o,c,"${units}" ${ici}/mrsfl_${SIM}_${IDTIME}_se.nc
      #BELUGA<
      # probleme car a ce niveau mrsfl est en netcdf4 et dans stat_mens(partie python)  probleme, mettre en netcdf-3
      file1=${ici}/mrsfl_${SIM}_${IDTIME}_se.nc
      ncks -3 $file1 ./TmPfIlE_$$
      mv TmPfIlE_$$ $file1
      #BELUGA>
      cp ${ici}/mrsfl_${SIM}_${IDTIME}_se.nc ${fich_mrsfl}
    fi # fin du calcul de sss=mrsfl  

    #-----------------------------------
    #  mrfso : calculer et finir
    #-----------------------------------
    if [ "${sss}" = "mrfso" ] ; then    
      fich_mrfso=${CHEMIN_SORTIE}/mrfso_${SIM}_${IDTIME}_se.nc
      in_mrsfl=${ici}/mrsfl_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrfso.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   
     
      ncap2 -s 'mrfso=mrsfl.total($sdepth)' -v --coords ${in_mrsfl} ${ici}/mrfso_${SIM}_${IDTIME}_se.nc 
#MIK      ncap2 -s 'mrfso=mrsfl.total($lev)' -v --coords ${in_mrsfl} ${ici}/mrfso_${SIM}_${IDTIME}_se.nc 
      ncks -A -v lat,lon,rotated_pole ${in_mrsfl} ${ici}/mrfso_${SIM}_${IDTIME}_se.nc 
      ncatted -a cell_measures,mrfso,o,c,"${cellmeasures}" -a long_name,mrfso,o,c,"${longname}" -a standard_name,mrfso,o,c,"${stdname}" -a units,mrfso,o,c,"${units}" ${ici}/mrfso_${SIM}_${IDTIME}_se.nc

      # Eliminer du resultat final, la dimension verticale et les attributs associes
      ncwa -O -a sdepth -d sdepth,0,0 ${ici}/mrfso_${SIM}_${IDTIME}_se.nc ${fich_mrfso}
#MIK      ncwa -O -a lev -d lev,0,0 ${ici}/mrfso_${SIM}_${IDTIME}_se.nc ${fich_mrfso}
    fi  # Fin du calcul de sss=mrfso

    #-----------------------------------
    #  mrsll: finir
    #-----------------------------------
    if [ "${sss}" = "mrsll" ] ; then
      in_mrsll=${ici}/mrsll_${SIM}_${IDTIME}_se.nc
      fich_mrsll=${CHEMIN_SORTIE}/mrsll_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrsll.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   

      ncatted -a cell_measures,mrsll,o,c,"${cellmeasures}" -a long_name,mrsll,o,c,"${longname}" -a standard_name,mrsll,o,c,"${stdname}"  -a units,mrsll,o,c,"${units}" ${ici}/mrsll_${SIM}_${IDTIME}_se.nc
      cp ${ici}/mrsll_${SIM}_${IDTIME}_se.nc ${fich_mrsll}
    fi # fin du calcul de sss=mrsol  

    #-----------------------------------
    #  mrlso : calculer et finir
    #-----------------------------------
    if [ "${sss}" = "mrlso" ] ; then    
      fich_mrlso=${CHEMIN_SORTIE}/mrlso_${SIM}_${IDTIME}_se.nc
      in_mrsll=${ici}/mrsll_${SIM}_${IDTIME}_se.nc
      vardat=${OURALIB}/data/mrlso.dat
      cellmeasures=`cat ${vardat} | grep cell_measures | sed 's/;//g' | cut -d'=' -f2`
      longname=`cat ${vardat} | grep long_name | sed 's/;//g' | cut -d'=' -f2`   
      stdname=`cat ${vardat} | grep standard_name | sed 's/;//g' | cut -d'=' -f2`   
      units=`cat ${vardat} | grep units | sed 's/;//g' | cut -d'=' -f2`   
     
      ncap2 -s 'mrlso=mrsll.total($sdepth)' -v --coords ${in_mrsll} ${ici}/mrlso_${SIM}_${IDTIME}_se.nc 
#MIK      ncap2 -s 'mrlso=mrsll.total($lev)' -v --coords ${in_mrsll} ${ici}/mrlso_${SIM}_${IDTIME}_se.nc 
      ncks -A -v lat,lon,rotated_pole ${in_mrsll} ${ici}/mrlso_${SIM}_${IDTIME}_se.nc 
      ncatted -a cell_measures,mrlso,o,c,"${cellmeasures}" -a long_name,mrlso,o,c,"${longname}" -a standard_name,mrlso,o,c,"${stdname}" -a units,mrlso,o,c,"${units}" ${ici}/mrlso_${SIM}_${IDTIME}_se.nc

      # Eliminer du resultat final, la dimension verticale et les attributs associes

#BELUGA      ncwa -O -a sdepth -d sdepth,0,0 ${ici}/mrlso_${SIM}_${IDTIME}_se.nc ${fich_mrlso}
      ncwa -3 -O -a sdepth -d sdepth,0,0 ${ici}/mrlso_${SIM}_${IDTIME}_se.nc ${fich_mrlso}
#MIK      ncwa -O -a lev -d lev,0,0 ${ici}/mrlso_${SIM}_${IDTIME}_se.nc ${fich_mrlso}
    fi  # Fin du calcul de sss=mrlso
  done # Fin de la boucle variable de FINAL

  #--------------------------------------------
  # Eliminer les fichiers locaux temporaires
  #--------------------------------------------
  echo 'nettoyage des fichiers locaux temporaires'
  test -s ${ici}/mrsll_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrsll_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrsfl_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrsfl_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrsol_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrsol_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrsos_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrsos_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrso_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrso_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrfso_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrfso_${SIM}_${IDTIME}_se.nc
  test -s ${ici}/mrlso_${SIM}_${IDTIME}_se.nc && rm -rf ${ici}/mrlso_${SIM}_${IDTIME}_se.nc

fi # fin du test existance de VAR_TO_GET

#======= Fin du traitement ====================================
echo " $jobname " ' se termine normalement '
