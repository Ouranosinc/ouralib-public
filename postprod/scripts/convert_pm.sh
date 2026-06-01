#!/bin/bash

# Michel Giguere                         Octobre 2012
#
# script transformant le fichier "pm" de gemclim en format rpn en
# un ensemble de fichiers (1 par variable) en format netcdf
#
# Utilise pour la version 3.3.3 et 3.3.3.1
#
# Revision 
# Novembre 2014    Michel Giguere
#                  Ajout du cas calendar=365_day
#                  si nous pilotons par le CanESM
# Fevrier 2015     Dominique Paquin
#                  modification bilan humidite pour flux d'humidite cumule et variables
#                  de precipitation / convection
# Avril 2016       Michel Giguere ajout attribut a time_bnds
# Janvier 2017     M. Giguere
#                  restructuration pour la version OURALIB 1.4
#

# Juin 2023       Version  MRCC6 et aggregation journaliere en netcdf  


#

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


set -ae
set -x


at1=$OURALIB/data/attribut_base_pm.dat
ud1=$OURALIB/data/udunits.dat 

year1=1989
year2=1990

attrdir="$IcI"

DATE_FORMAT='YYYYMMDDHHMMSS'

arch1=/dmf2/climato/transit
des1=$ici


eval `cclargs -exp ,,,, ,,,, \
     -attr ${at1} ${at1} \
     -udunits ${ud1} ${ud1} \
     -startyear ${year1} ${year1} \
     -endyear ${year2} ${year2} \
     -year0 ${year0} ${year0} \
     -archdir_S ${arch1} ${arch1} \
     -destdir ${des1} ${des1} \
     -calendar 'gregorian' 'gregorian' \
     -serie 'mensuelle' 'mensuelle' \
     -I1 0 0 \
     -I2 0 0 \
     -J1 0 0 \
     -J2 0 0 \
     -months '' '' \
     -bilan_hum 'non' 'non' \
     -res '' '' \
     -varname ,,,, ,,,, \
     -working ,,,, ,,,, \
     ++ $*`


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


monthslist='01 02 03 04 05 06 07 08 09 10 11 12'

months=${months:=$monthslist}

RDIAG=${RDIAG:=r.diag}
EDITFST=${EDITFST:=editfst_6.18}
CDF2RPN=${CDF2RPN:=cdf2rpn_2.1.4}

export DATE_FORMAT=YYYYMMDDHH

dateo=${startyear}0101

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
#    rm -rf  "${WORKING}"/*
fi


ici=`pwd`
attrdir="$ici"

cd $destdir

# cp $ici/attr* $WORKING


year=${startyear}
longliste=''


#different de la switch en appel qui indique si bilan_hum est deja fait
#repertoire pour bilan_humidite

bildir=${destdir}/split

BILAN_HUM=${BILAN_HUM:-0}

if [ "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "OUI" -o \
     "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "YES" -o \
     "${BILAN_HUM}"                               =  "1" ]; then BILAN_HUM="1"
    
    # fait auparavant en RPN si appel apres bilan_hum dans convert_pm.sh

    var_bilhum=${varname}
fi

chaine1="analogue_rpn='"
chaine2="'"

#definir le nom netcdf pour var (utiliser le fichier .dat en cherchant analogue_rpn)

var=$varname
line="$chaine1$var$chaine2"

# ATTENTION
#  exemple T5 sortie brut gemclim  a tsmin.dat comme fichier .dat et NON tasmin.dat

set +e



# enlever gem_basefile si on regarde localement

datfile=$(grep -l "extra_nc=''"  $(grep -l ${line} $attrdir/*.dat))
# datfile=$(grep -l "extra_nc=''" $(grep -l "gem_basefile='pm'" $(grep -l ${line} $attrdir/*.dat)))
# datfile=$(grep -l "gem_basefile='pm'" $(grep -l ${line} $attrdir/*.dat))

if [ -z "${datfile}" ]
then
    attrdir="$OURALIB/data"
    datfile=$(grep -l "extra_nc=''" $(grep -l "gem_basefile='pm'" $(grep -l ${line} $attrdir/*.dat)))
#         datfile=$(grep -l "gem_basefile='pm'" $(grep -l ${line} $attrdir/*.dat))
fi

# deuxieme recherche... peut-etre gem_basefile=dm
if [ -z "${datfile}" ]
then
    attrdir="$OURALIB/data"
    datfile=$(grep -l "extra_nc=''" $(grep -l "gem_basefile='dm'" $(grep -l ${line} $attrdir/*.dat)))

fi

# si toujours pas defini alors sortie avec avertissement seulement
if [ -z "${datfile}" ]
then
    echo "pour la variable $var , il n'y a pas de fichier ${var}.dat de disponible, sortie 0"
    exit 0   
fi

set -e

. $datfile


cp $attr  $WORKING/zzzz_$var
echo "${bloc_attribut}" > $WORKING/yyyy_$var
attr=$WORKING/attr_$var

cat $WORKING/zzzz_$var $WORKING/yyyy_$var  > $attr
rm $WORKING/zzzz_$var $WORKING/yyyy_$var

sn=`basename $datfile .dat`

while [ ${year} -le ${endyear} ]   # boucle annee
do
    
    # Convert to NetCDF et les resultats par annee dans un sous-repertoire
    
    for month in ${months}         # boucle mois
    do
	
	if [ "$month" = 'step0' ]
	then
	    MM=00
	else
	    MM=${month}  
	fi
	# fichier qui contiendra un mois en rpn
	

	# definition temporelle
	
	IDTIME="${year}${MM}"
	MM1a=$(( 10#${MM} + 1 ))
	#	MM1a=$(( ${MM} + 1 ))
	year2=${year}
	
	if [ "$MM1a" -eq 13 ]
	then
 	    MM1=01
	    year2=$(( ${year} + 1 ))
	else
	    MM1=`printf "%02d" $MM1a`
	fi

	

        netfile=${WORKING}/${sn}_${exp}_${year}${MM}_se.nc
	rm -f $netfile
	
	
	if [ "$month" = 'step0' ]
	then
	    maindir=${archdir_S}/${ExEc}_step0
	    nbre_jour=1

	else
	    if [ "$month" = '00' ]
	    then
		maindir=${archdir_S}
		nbre_jour=1
		
	    else
		maindir=${archdir_S}/${ExEc}_${year}${MM}
		nbre_jour=`nb_jours_ds_mois $calendar $year $MM`
	    fi
	fi
	

	if [ ! -d ${maindir} ]
        then
            echo pas de repertoire $maindir
            echo probleme
            exit 9
	else
	    
	    # recherche 
	    

#	    cd ${maindir}

            liste_jr=`eval echo {01..${nbre_jour}}`
            for JJ in ${liste_jr}
            do
		tsfile=${WORKING}/${var}_${exp}_${year}${MM}${JJ}_se.rpn
		rm -f $tsfile
		if [ "$month" = 'step0' -o "$month" = '00' ]
		then
		    
		    if [ ${var:0:3} = 'Y2C' ]
		    then
			ls `echo "${maindir}/pm_y2c*"`  > $WORKING/input_$$
			file=`cat $WORKING/input_$$`
			rm -f $WORKING/input_$$

			
			#  ME est maintenant dans le fichier debutant par dm
		    elif [ ${var:0:3} = 'ME' ]
		    then
			ls `echo "${maindir}/dm*_00000000p"`  > $WORKING/input_$$
			file=`cat $WORKING/input_$$`
			rm -f $WORKING/input_$$

			# sfturf vient de 2V si TEB inactif
			elif [ ${var:0:2} = '2V' ]
			then
			ls `echo "${maindir}/pm_2V*"`  > $WORKING/input_$$
			file=`cat $WORKING/input_$$`
			rm -f $WORKING/input_$$

			# sfturf vient de WT si TEB actif
			elif [ ${var:0:2} = 'WT' ]
			then
			ls `echo "${maindir}/pm_WT*"`  > $WORKING/input_$$
			file=`cat $WORKING/input_$$`
			rm -f $WORKING/input_$$
		    else
			ls `echo "${maindir}/pm*_00000000p"`  > $WORKING/input_$$
			file=`cat $WORKING/input_$$`
			rm -f $WORKING/input_$$
		    fi

		else
		    ls `echo "${maindir}/pm*_${year}${MM}${JJ}d"` > $WORKING/input_$$
		    file=`cat $WORKING/input_$$`
		    rm -f $WORKING/input_$$
		fi
		
			 
                echo "desire(-1,['^^','>>'])" | ${EDITFST} -s ${file} -d ${tsfile} -nobox
                echo "desire(-1,'${varname}')"    | ${EDITFST} -s ${file} -d ${tsfile} -nobox
                echo "desire(-1,'HY')"    | ${EDITFST} -s ${file} -d ${tsfile} -nobox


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

		#  modification de ip1
		
		if [ "${zap_ip1}" ]
		then
		    ip1=${zap_ip1}
		    echo pour variable="${sn}"

		    
		    cat > $WORKING/directives_$$ <<eof
 desire( 'P') 	    
 zap( -1,-1,-1,-1,${ip1})
eof
      		    rm -f $WORKING/tempo_$$ ; touch $WORKING/tempo_$$
      	            ${EDITFST} -s ${tsfile} -d $WORKING/tempo_$$ -i $WORKING/directives_$$
            	    echo "desire(-1,['^^','>>'])" | ${EDITFST} -s ${tsfile} -d $WORKING/tempo_$$ -nobox
		    mv $WORKING/tempo_$$ ${tsfile}
		    
		    rm $WORKING/directives_$$
		fi  

		
	        workfile=$WORKING/${sn}_${year}${MM}${JJ}.nc
	        rm -f ${workfile}

	        # si un $TMPDIR/zcrochets est present, cela peut faire planter cdf2rpn                                 

	        rm -f $TMPDIR/zcrochets


		# if [ "${BILAN_HUM}" = '1' ]
		# then
		
		#     bilhumrpn=non
		
		#     case $varname in
		# 	PR)  bilhumrpn=oui ;;
		# 	IE)   bilhumrpn=oui ;;
		# 	IH)   bilhumrpn=oui  ;;
		# 	UQVC) bilhumrpn=oui ;;
		# 	VQVC)  bilhumrpn=oui ;;
		# 	AV)  bilhumrpn=oui ;;
		# 	DX)  bilhumrpn=oui ;;
		#     esac
		
		
		#     if [ "${bilhumrpn}" = 'oui' ]
		#     then
		# 	if [ "${serie}" = 'ponctuel' ]
		# 	then
		# 	    # ne correspond qu'a DX (areacelle)
		
		# 	    if [ -f $bildir/${sn}_${exp}_${year}_se.rpn ]
		# 	    then
		# 		:
		# 	    else
		# 		cp ${tsfile} $bildir/${sn}_${exp}_${year}_se.rpn
		# 	    fi
		# 	else
		# 	    cp  ${tsfile} $bildir/${sn}_${exp}_${year}${MM}_se.rpn 
		# 	fi
		#     fi
		
		# fi
		
		# tmpfile=${destdir}/${sn}_${exp}_${IDTIME}_se.nc
		# workfile=$WORKING/${sn}_${exp}_${IDTIME}_se.nc
		
		# rm -f $tmpfile
		
		# ls ${WORKING}
		
		
		# # si un $TMPDIR/zcrochets est present, cela peut faire planter cdf2rpn
		# # cell_method est devini au moment du de la commande:  . ."fichier.dat"
		# rm -f $TMPDIR/zcrochets


		#MG:  mettre IP3=1 car certaines valeurs peuvent causer problemes

		rm -f ${tsfile}_tmp
		echo " zap(-1,-1,-1,-1,-1,-1,1)" | editfst -s ${tsfile} -d ${tsfile}_tmp
		mv ${tsfile}_tmp ${tsfile}


		if [ "$cell_method" != 'time: point' ]
		then
		    $CDF2RPN \
			-cdf  ${workfile} \
			-rpn ${tsfile} \
			-attr ${attr} \
			-dir netcdf \
			-timdesc days \
			-udunits ${udunits} \
			-dateo ${dateo}00 \
			-calendar ${calendar} \
			-npack 2 -lev "$LEVEL" -cell_method $cell_method -info

# 		    -npack 2 -lev "$LEVEL" -cell_method $cell_method  -dtsize $arch -info
		else
		    $CDF2RPN \
			-cdf  ${workfile} \
			-rpn ${tsfile} \
			-attr ${attr} \
			-dir netcdf \
			-timdesc days \
			-udunits ${udunits} \
			-dateo ${dateo}00 \
			-calendar ${calendar} \
			-npack 2 -lev "$LEVEL"
		fi


#		rm ${tsfile}

	    done   # fin traduction journaliere de rpn vers netcdf
	    
        fi  
	rm -f ${attr}


	if [ "${serie}" = 'mensuelle' ]
	then

            # sauvegarder le dernier jour de mois en prevision du mois suivant    


	    cp $workfile $destdir/initfiles/${sn}_${year2}${MM1}00.nc
	    
            # ramener le dernier jour de mois precedent                                                
#	    toadd=0
#	    day0=01
	    if [ -f $destdir/initfiles/${sn}_${year}${MM}00.nc ]
	    then
		cp $destdir/initfiles/${sn}_${year}${MM}00.nc $WORKING
#		toadd=1
#		day0=00
	    fi
#	    
#	    add=$((nbre_jour + $toadd))
#	    
##            aggregation des jours du mois
#            ncrcat -7 --no_cell_methods -p $WORKING -n $add,8,1 ${sn}_${year}${MM}${day0}.nc  $netfile

#	    Est-ce que le fichier ne contient que 1 enregistrement?  si oui il faut des manipulations supplementaires
#	    tempo=`ncdump -h $workfile  | grep "float $sn(time"`
#	    exit=$?
	    
	    #           if [ "$exit" -eq 0 ]
	    if ncdump -h $workfile  | grep -q "float $sn(time"
	    then
		ls $WORKING/${sn}_*.nc | sort | ncrcat --no_cll_mth -O -o $netfile
	    else

		for i in $WORKING/${sn}_${year}${MM}*.nc
		do
		    ncecat -O -v $sn -u time $i ${i}_tmp     # ajout de la dimension temps
		done

		ls $WORKING/${sn}_*.nc | sort | ncrcat -x -v rotated_pole,$sn -O -o $netfile
		
		ls $WORKING/${sn}_*.nc_tmp | sort | ncrcat --no_cll_mth -O -o $WORKING/tempvar.nc
		rm -f $WORKING/${sn}_*.nc_tmp
		      
# merge de la coquille et de la variable unifiee

		ncks  -A $WORKING/tempvar.nc $netfile  # on combine output.nc
	    fi
	    
            rm -f $WORKING/${sn}_${year}${MM}*.nc

            workfile=$netfile

	    ncatted -h -O -a delta_t,time,d,,  ${workfile}
	    ncatted -h -O -a _FillValue,${sn},d,, ${workfile}  	
	    ncatted -h -O -a actual_range,time,d,,  ${workfile}
	    
	    ncatted -h -O -a calendar,time,o,c,$calendar  ${workfile}
	    ncatted -h -O -a grid_mapping,$sn,c,c,rotated_pole  ${workfile}
	    ncatted -h -O -a grid_desc,$sn,d,,  ${workfile}
	    
            ncap2 -O -s 'rotated_pole=""' ${workfile} ${workfile}
	    
	    value='area: areacella'
	    ncatted -h -D 3 -O -a cell_measures,${sn},o,c,"$value" ${workfile}  ${workfile}_bbb
	    mv ${workfile}_bbb  ${workfile}

	    

	    
	    # multiniveau sol
	    # qui y a t-il dans gemclim_settings                      
	    
	    
	    niv=`cat $ici/work/gem_settings.nml | sed -n '/SCHMSOL_LEV/,$p'| sed -n '1,/^$/p' |  tr '\n' ' ' | sed 's/ //g'| sed 's?/??g'| sed 's/,$//' `
	    
	    #      	    niv=`cat $workdir/gemclim_settings.nml | sed -n '/SCHMSOL_LEV/,$p' |  tr '\n' ' ' | sed 's/ //g'| sed 's?/??g'| sed 's/,$//' `  
	    
	    eval $niv                                                                                      
	    typeset -a DZ                                                                                  
	    
	    DZ=(`echo $SCHMSOL_LEV | tr ',' ' '`)                                                          
	    NDZ=${#DZ[@]}                                                                                  
	    
	    # dans le fichier netcdf                                                                     
	    
	    #	    NLEV=`cdo showlevel $workfile  2>/dev/null | wc -w`
	    NLEV=`cdo showlevel $workfile  2>/dev/null | head -1 | wc -w`
	    dirin=`dirname $workfile`                                                                      
	    fich=`basename $workfile`
	    
	    if [ "$NDZ" -eq "$NLEV" ]                                                                      
	    then                                                                                           
		
		# nous avons un champ multiniveau de sol                                               
		# il faut inverser les niveaux et changer lev pour depth                               
		
		slev2sdepth.sh -epaisseur ${SCHMSOL_LEV} -dirin ${dirin} -dirout ${dirin} -fich $fich
	    fi                                                                    
	    
	    #       fin multi-niveau sol      

	    
	    
	    
	    # que vaux cell_methods:	    
	    
	    eval `ncdump -h $workfile | grep 'methods =' | cut -f2 -d= | sed 's/time: /ztime=/'g | sed 's/"//g'`

	    methods=${ztime:=point}
	    
	    # si methods/=point un pas de temps avant le premier du mois est sauvegarde
	    # si methods=point un pas de temps apres le dernier jour du mois est sauvegarde
	    # 
	    
	    DD=01
	    HH=00:00
	    
	    if [ "${methods}" != 'point' ]
	    then
		# trouver le dernier enregistrement du mois precedent
		
		# definir date de depart de la simulation CLIMAT_startdate  ( yyyy mm dd hh )
		startmm=`echo $CLIMAT_startdate | awk '{ print $2 }'`
		startdd=`echo $CLIMAT_startdate | awk '{ print $3 }'`
		starthh=`echo $CLIMAT_startdate | awk '{ print $4 }'`
		
		if [ "${year}" -eq "${startyear}" -a "${MM}" -eq "${startmm}" ]
		then
		    :
		    DATE="${year}-${startmm}-${startdd}"
		    HH="${starthh}:00"
		    date1="${DATE} $HH"
		else
		    
		    if [ "$MM" -eq 1 ]
		    then
			MMa=12
			yeara=$(( ${year} - 1 ))
			DD=31
			
			DATE="${yeara}-${MMa}-${DD}"
			
		    else
			MMb=$(( 10#${MM} - 1 ))
			MMa=`printf "%02d" $MMb`

			DATE="${year}-${MMa}-${DD}"
			
		    fi
		    
		    # dernier pas donne heure du dernier enregistrement du jour

		    lastdate=`cdo showtimestamp $workfile | grep -v cdo | tail -1 | awk '{ print $NF}'` 
		    
		    HH=`echo $lastdate | cut -f2 -d'T'`
		    
		    if [ "$MM" -eq 1 ] 
		    then
			HH=00:00  
		    fi
		    
		    date1="$DATE $HH"
		    
		fi
	    fi
	    
	    date2="${year2}-${MM1}-01 00:00"
	    dirfile2=${destdir}/$IDTIME
	    
	    if [ ! -d "$dirfile2" ]
	    then
		mkdir -p -v "$dirfile2"
	    fi
	    tmpfile2=$dirfile2/${sn}_${exp}_${IDTIME}_se.nc
	    
	    ncks -O -3 --no_tmp_fl -u -d time,"${date1}","${date2}" ${workfile} ${tmpfile2}
	    
	    #	    done
	    
	elif [ "${serie}" = 'ponctuel' ]
	then
	    
	    # repertoire des champs geophysiques: annee initiale avec mois 00
	    
	    IDTIME="${year}00" 
	    dirfile2=${destdir}/$IDTIME
	    
	    if [ ! -d "$dirfile2" ]
	    then
		mkdir -p -v "$dirfile2"
	    fi
	    tmpfile2=$dirfile2/${sn}_${exp}_${IDTIME}_se.nc
	    rm -f $tmpfile2
	    
	    #           qui y a t-il dans gem_settings                                                                        
	    
	    #             niv=`cat $workdir/gem_settings.nml | sed -n '/SCHMSOL_LEV/,$p' |  tr '\n' ' ' | sed 's/ //g'| sed 's?/??g' | sed 's/,$//' `
	    
	    niv=`cat $ici/work/gem_settings.nml | sed -n '/SCHMSOL_LEV/,$p'| sed -n '1,/^$/p' |  tr '\n' ' ' | sed 's/ //g'| sed 's?/??g'| sed 's/,$//' `
	    
	    eval $niv
            typeset -a DZ
            DZ=(`echo $SCHMSOL_LEV | tr ',' ' '`)
            NDZ=${#DZ[@]}
	    
	    #           dans le fichier netcdf                                                                                         
	    #            NLEV=`cdo showlevel $workfile  2>/dev/null | wc -w`
	    #           cdo a dans certaines versions d'autre lignes en output
	    NLEV=`cdo showlevel $workfile  2>/dev/null | head -1 | wc -w`

	    #	    
            dirin=`dirname $workfile`
	    fich1=`basename $workfile`
	    #
	    
	    if [ "$NDZ" -eq "$NLEV" ]
            then
                # nous avons un champ multiniveau de sol                                                                  
                # il faut inverser les niveaux et changer lev pour depth                                                  
		
#		slev2sdepth.sh -epaisseur ${SCHMSOL_LEV} -dirin ${dirin} -dirout ${dirin} -fich ${sn}_${exp}_${year}${MM}_se.nc


		slev2sdepth.sh -epaisseur ${SCHMSOL_LEV} -dirin ${dirin} -dirout ${dirin} -fich ${fich1}
            fi
	    
	    
	    
	    
	    
	    
	    # ne prendre que le premier pas de temps et mettre _Fill_value =-2 pour sand et clay
	    
	    if [ "${var}" = 'CLAY' -o "${var}" = 'SAND' ]
	    then
		
		# valeurs particulieres
		peatland=-2.0
		minvalue=0.0 
		
		cat > $WORKING/Inputcard <<EOF
where($sn<0.0)  $sn=-2.0 ;
EOF
	       	ncap2 -S $WORKING/Inputcard $workfile ${workfile}2
		rm -f $WORKING/Inputcard
		ncatted --overwrite -a valid_min,$variable,c,f,$minvalue ${workfile}2 ${workfile}	
		ncatted --overwrite -a _FillValue,$variable,c,f,$peatland ${workfile} ${workfile}2	
		mv ${workfile}2 ${workfile} 	 
	    fi								     
	    
	    # ne prendre que le premier pas de temps		     	     
	    
	    ncea -F -d time,1,1 ${workfile} ${tmpfile2}
	fi	   
	rm ${workfile}
	
    done   
    
    year=$(( ${year} + 1 ))
    
done							


#rm -rf $WORKING
echo fin

