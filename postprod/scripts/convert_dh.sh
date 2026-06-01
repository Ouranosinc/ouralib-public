#!/bin/bash

# Michel Giguere                            Mars 2013
#
# script transformant le fichier "dp" de gemclim utilisant le format rpn en
# un ensemble de fichiers (1 par variable) utilisant le format netcdf
#
# Revision 
# Novembre 2014    Michel Giguere
#                  Ajout du cas calendar=365_day
#                   porte le code sur guillimin     
# Juillet 2015     _st ==> _se   (MG)
#

# Janvier 2017     M. Giguere
#                  restructuration pour la version OURALIB 1.4
#
# fvrier 2019     M. Giguere  
#                  Restructuration et forcer le travail par mois.
#
# Juin 2023       Version  MRCC6 et aggregation journaliere en netcdf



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



set -a
set -x

at1=$OURALIB/data/attribut_base_dp.dat
ud1=$OURALIB/data/udunits.dat 

year1=1989
year2=1990

ici=`pwd`
attrdir="$ici"


DATE_FORMAT='YYYYMMDDHHMMSS'

arch1=/dmf2/climato/gemclim

eval `cclargs -exp ,,,, ,,,, \
     -attr ${at1} ${at1} \
     -udunits ${ud1} ${ud1} \
     -startyear ${year1} ${year1} \
     -endyear ${year2} ${year2} \
     -archdir_S ${arch1} ${arch1} \
     -destdir ${des1} ${des1} \
     -calendar 'gregorian' 'gregorian' \
     -I1 0 0 \
     -I2 0 0 \
     -J1 0 0 \
     -J2 0 0 \
     -months '' '' \
     -serie 'annuelle' 'mensuelle' \
     -varname ,,,, ,,,, \
     -working ,,,, ,,,, \
     ++ $*`


set -e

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
    #   rm -rf  "$WORKING"/*
fi


year=${startyear}
longliste=''

chaine1="analogue_rpn='"
chaine2="'"

#definir le nom netcdf pour var (utiliser le fichier .dat en cherchant analogue_rpn)

var=$varname
line="$chaine1$var$chaine2"

set +e
# On fouine dans les fichiers .dat pour retrouver la bonne variable 
# BEWARE: aux variable communes a dp et dm (ex: TT) en rpn

datfile=$(grep -l "intrants_nc=''" $(grep -l "gem_basefile='dh'" $(grep -l ${line} $attrdir/*.dat)))

if [ -z "${datfile}" ]
then
    attrdir="$OURALIB/data"
    datfile=$(grep -l "intrants_nc=''" $(grep -l "gem_basefile='dh'" $(grep -l ${line} $attrdir/*.dat)))
fi


# si pas de datfile, sortir sans erreur
if [ -z $datfile ]
then
    echo 'pas de fichier .dat pour la variable '$variable
    exit 0
fi

set -e
. $datfile

sn=`basename $datfile .dat`		    
longliste="$longliste $sn"

cp $attr  $WORKING/${sn}_zzzz
echo "${bloc_attribut}" > $WORKING/${sn}_yyyy

attr=$WORKING/attr_$var

cat $WORKING/${sn}_zzzz $WORKING/${sn}_yyyy  > $attr
rm $WORKING/${sn}_zzzz $WORKING/${sn}_yyyy


while [ "${year}" -le "${endyear}" ] 
do
    # Convert to NetCDF et les resultats par annee dans un sous-repertoire
    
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

        tsfile=${WORKING}/${sn}_${exp}_${year}${MM}_se.rpn
        netfile=${WORKING}/${sn}_${exp}_${year}${MM}_se.nc
        rm -f $tsfile  $netfile

        maindir=${archdir_S}/${ExEc}_${year}${MM}
	nbre_jour=`nb_jours_ds_mois $calendar $year $MM`

	
	if [ ! -d ${maindir} ]
	then
	    echo pas de repertoire $maindir
	    echo probleme
	    exit 9
	else

	    # Nous allons dans le repertoire de sortie du modele (fichier RPN)

	    cd $maindir  

	    #
	    #       Si la variable est GZ, il y aura dans le fichier les niveaux thermo. et momentums.
	    #       faire l'inventaire de TT pour les obtenir la liste des niveaux thermo.
	    
	    if [ "${var}" = 'GZ' ]
	    then
		liste_th=`r.fstliste -izfst  dh*_${year}${MM}01d -nomvar TT -col 3 | tr ' ' ','`
		liste_mom=`r.fstliste -izfst dh*_${year}${MM}01d -nomvar UU -col 3 | tr ' ' ','`
	    fi
	    
	    liste_jr=`eval echo {01..${nbre_jour}}`

	    for JJ in ${liste_jr}
	    do
		file=`ls dh*_${year}${MM}${JJ}d`
		file_dm=`ls dm*_${year}${MM}${JJ}d`
		echo "desire(-1,['^^','>>'])"  | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		echo "desire(-1,'P0')"         | ${EDITFST} -s ${file_dm} -d ${tsfile} -nobox
		echo "desire(-1,['HY','!!'])"  | ${EDITFST} -s ${file} -d ${tsfile} -nobox

		if [ "${var}" = 'GZ' ]
		then
		    echo "desire(-1,'GZ',-1,-1,[${liste_mom}])" | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		else
		    echo "desire(-1,'${varname}')" | ${EDITFST} -s ${file} -d ${tsfile} -nobox
		fi
		
		
		if [ "$J1" -eq 0 -o "$J2" -eq 0 -o "$I1" -eq 0 -o "$I2" -eq 0 ]
		then
		    :
		elif [ \( "$J1" == "$J2" \) -a \( "$I1" == "$I2" \) -a \( "$J2" == "$I2" \) -a  \( "$J2" -gt 0 \) ]
		then
		    nji=`${RDIAG} invntry "$tsfile" | grep -v ^0 | tail -1 | awk '{print $7}'`
		    njs=`${RDIAG} invntry "$tsfile" | grep -v ^0 | tail -1 | awk '{print $8}'`
		    
		    DI1=`echo $zone | awk '{print $1 + 1 }' `
		    DJ1=`echo $zone | awk '{print $1 + 1 }' `
		    
		    DI2=`echo $zone $nis | awk '{print $2 - $1 }' `
		    DJ2=`echo $zone $njs | awk '{print $2 - $1 }' `
		    
		    ${RDIAG}  window "$tsfile" $WORKING/$$_file -dlat1 $DJ1 -dlat2 $DJ2 -dlon1 $DI1 -dlon2 $DI2
		    mv  $WORKING/$$_file "$tsfile"
		else
		    ${RDIAG} window "$tsfile" $TMPDIR/$$_file -dlat1 $J1 -dlat2 $J2 -dlon1 $I1 -dlon2 $I2
		    mv  $TMPDIR/$$_file "$tsfile"
		fi
		
		workfile=$WORKING/${sn}_${year}${MM}${JJ}.nc
		rm -f ${workfile}
		
		# si un $TMPDIR/zcrochets est present, cela peut faire planter cdf2rpn
		
		rm -f $TMPDIR/zcrochets
		
		${CDF2RPN} \
		    -info \
		    -cdf ${workfile} \
		    -rpn ${tsfile} \
		    -attr ${attr} \
		    -dir \
		    -timdesc days \
		    -udunits ${udunits} \
		    -npack 2 -lev "$LEVEL" -calendar ${calendar}
		
		rm -f ${tsfile}
		
            done  # sortie traduction journaliere de rpn vers netcdf

	    rm -f ${attr}


	fi	   #fin merge des jours du mois

	#	tout a ete traduit en netcdf
	
	# sauvegarder le dernier jour de mois en prevision du mois suivant

	cp $workfile $destdir/initfiles/${sn}_${year2}${MM1}00.nc


	# ramener le dernier jour de mois precedent

	toadd=0
	day0=01
	if [ -f $destdir/initfiles/${sn}_${year}${MM}00.nc ]
	then
	    cp $destdir/initfiles/${sn}_${year}${MM}00.nc $WORKING
	    toadd=1
	    day0=00
	fi

	add=$((nbre_jour + $toadd))
	
	# aggregation des jours du mois
    	ncrcat -7 --no_cell_methods -p $WORKING -n $add,8,1 ${sn}_${year}${MM}${day0}.nc  $netfile
	
	# Arrondir pour prevenir rouding error
        ncap2 -O -s "time=double(round(time*86400))/86400.0" ${netfile} ${netfile}
	
	rm -f $WORKING/${sn}_${year}${MM}*.nc
	
        workfile=$netfile
	
	
	ncatted -h -O -a _FillValue,${sn},d,, ${workfile}	
        ncatted -h -O -a actual_range,time,d,,  ${workfile}
        ncatted -h -O -a delta_t,time,d,,  ${workfile}
	
	# efface actual_range et missing si present
	# impose grid_mapping et enleve grid_desc
	
        ncatted -h -O -a actual_range,$sn,d,,  ${workfile}
        ncatted -h -O -a calendar,time,o,c,$calendar  ${workfile}
        ncatted -h -O -a grid_mapping,$sn,c,c,rotated_pole  ${workfile}
        ncatted -h -O -a grid_desc,$sn,d,,  ${workfile}

        ncap2 -O -s 'rotated_pole=""' ${workfile} ${workfile}

# 	cp ${workfile} /home/michel/post_prod_SACHR/NWQ1/work
	
	# Nous ne traitons que des variables dynamiques alors time=point pour cell_method

	eval `ncdump -h ${workfile} | grep ${sn}:cell_methods | cut -f2 -d= | sed 's/time: /ztime=/'g | sed 's/"//g'`
	methods=${ztime:=max}
	
	if  [ "${methods}" != 'point' ]
	then
	    # arret car cell_method != point !!!
	    echo 'cas impossible pour ce script'
	    exit 9          
	fi
	
	# fichier de sortie: fichier netcdf4
	
	dirfile2=${destdir}/niveaux_modele/$IDTIME

	if [ ! -d "$dirfile2" ]
	then
	    mkdir -p "$dirfile2"
	fi

	
	tmpfile2=$dirfile2/${sn}_${exp}_${IDTIME}_se.nc

	# selection de ce qui est necessaire et compression
	ncks -O -h -u -d time,"${year}-${MM}-01","${year2}-${MM1}-01" --baa=8 --ppc default=12 --cmp=dfl,6 ${workfile} ${tmpfile2}
        
	rm  ${workfile}
    done
    
    longliste=''

    year=$(( ${year} + 1 ))

done

#rm -rf $WORKING

echo fin

