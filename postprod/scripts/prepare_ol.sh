#!/bin/bash

# Octobre 2024       Version  MRCC6

#preparation des fichier du repertoire Samples/ol.....
#attention: si PR est present, il sera probablement nul
# et donc aller chercher une copie dans Samples/pm....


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


set -ax

year1=1989
year2=1990

ici=`pwd`

DATE_FORMAT='YYYYMMDDHHMMSS'

arch1=/dmf2/climato/gemclim

eval `cclargs -months ,,,, ,,,, \
     -exp ,,,, ,,,, \
     -startyear ${year1} ${year1} \
     -endyear ${year2} ${year2} \
     -archdir_S ${arch1} ${arch1} \
     -destdir ${des1} ${des1} \
     -serie 'annuelle' 'mensuelle' \
     -varname ,,,, ,,,, \
     -working ,,,, ,,,, \
     ++ $*`





echo 'months='$months


monthslist="01 02 03 04 05 06 07 08 09 10 11 12"
months=${months:=$monthslist}

RDIAG=${RDIAG:=r.diag}
EDITFST=${EDITFST:=editfst_6.18}
CDF2RPN=${CDF2RPN:=cdf2rpn_2.1.4}

export DATE_FORMAT=YYYYMMDDHH

dateo=${startyear}

nexp=${exp}_${startyear}_$varname

case $working in
    ramdisk)
	WORKING=$RAMDISK/$nexp ;;
    lscratch)
	WORKING=$LSCRATCH/$nexp ;;
    *)
	echo "valeur de working non prevue"
        echo nous travaillons dans le repertoire $working
        WORKING=$working ;;

#	exit 10
esac
BIG_TMPDIR=$WORKING
TMPDIR=${BIG_TMPDIR:=/tmp/$USER/$exp_$$}

#==========================================================================

if [ ! -d "$destdir" ] 
then
   mkdir -p "$destdir"
fi

if [ ! -d "$WORKING" ] 
then
   mkdir -p "$WORKING"
else
    :

fi


year=${startyear}
longliste=''


while [ "${year}" -le "${endyear}" ] 
do
    
    for month in ${months}
    do
	MM=${month}

	# definition temporelle

	IDTIME="${year}${MM}"
#	MM1a=$(( ${MM} + 1 ))
	MM1a=$(( 10#${MM} + 1 ))
	year2=${year}
	
	if [ "$MM1a" -eq 13 ]
	then
	    MM1=01
	    year2=$(( ${year} + 1 ))
	else
 	    MM1=`printf "%02d" $MM1a`
	fi

        # Faire ici boucle des jours  et traduction sur base journaliere (merge en netcdf au lieu de rpn)
	# par defaut archdir_S pointe sur Samples au lieu de OFFLINE

	var=${varname}
	
	if [ ${var} = 'PR' ]
	then
	    prefix=pm
            maindir=${archdir_S}/${ExEc}_${year}${MM}
	    varname=PR0
	else
	    prefix=ol
	    maindir=`echo ${archdir_S}/${ExEc}_${year}${MM} | sed 's/Samples/Offline/'`
	fi
	

	nbre_jour=`nb_jours_ds_mois $calendar $year $MM`
	
	if [ ! -d ${maindir} ]
	then
	    echo pas de repertoire $maindir
	    echo probleme
	    exit 9
	else
	    
#	    cd $maindir
	    

	    liste_jr=`eval echo {01..${nbre_jour}}`
	    for JJ in ${liste_jr}
	    do
		
		tsfile=${WORKING}/${varname}_${exp}_${year}${MM}${JJ}_se.rpn
		rm -f $tsfile
		
		
		ls `echo "${maindir}/${prefix}*_${year}${MM}${JJ}d"` > $WORKING/input_$$
                file=`cat $WORKING/input_$$`
		rm -f $WORKING/input_$$
		
		echo "desire(-1,['^^','>>'])" | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		echo "desire(-1,'${var}')"    | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		echo "desire(-1,'HY')"    | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		

		# si PR alors le transformer en PR0
		#  PR0=PR*3600.
		
		if [ ${var} = 'PR' ]
		then
		    
		    r.diag xlin ${tsfile} ${tsfile}_$$  -a 3600.0 -b 0.0 -name PR0
		    mv ${tsfile}_$$  ${tsfile} 
		fi	    

            done  # sortie traduction journaliere de rpn vers netcdf
	    
	fi
    done

    year=$(( ${year} + 1 ))

done


echo fin

