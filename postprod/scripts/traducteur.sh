#!/bin/sh

#  Michel Giguere    juin 2014
#  Ouranos
#


# effectue la traduction du format rpn a netcdf
#
# revision
#
# S. Biner juillet 2015, parallelisation des convert
#
# Michel Giguere     octobre 2014
#                  ajustement pour calendar 365_day avec cdf2rpn2.1.4
#                  transparent au redemarrage

# Michel Giguere  Juillet 2015  _st ==> _se

# Michel Giguere  Janvier 2017
#                  ajustement parallelisation et section bilan_hum
#                  modification pour utilisation des fichiers .dat de $OURALIB/data

# Dominique Paquin avril 2017
#                  modifs pour variable fichier pp (QD)

#  M. Giguere  Octobre 2019            MaJ pour Beluga

set -ax

#
# exp est le nom de la simulation
# IDTIME1 et IDTME2 est lntervalle entre 2 dates (exemple : IDTIME=197901  et IDTIME2=200012
# year0 anne du dbut de la simulation
# datadir: rpertoire d'entree indiquant ou sont les donnees
# outdir: repertoire de sortie
# eponge: nombre de point a enlever de chaque cote
# globattr: fichier contenant les attributs globaux specifiques a cette simulation (sinon, un defaut sera pris)
#

eval `cclargs_lite -D '' \
     -exp ,,,, ,,,, \
     -IDTIME1 ,,,, ,,,, \
     -IDTIME2 ,,,, ,,,, \
     -year0 ,,,, ,,,, \
     -datadir ,,,, ,,,, \
     -outdir ,,,, ,,,, \
     -eponge "1" "1" \
     -working "" "" \
     -globattr "" "" "[fichier contenant les attributs globaux]" \
     -offline "" "" \
     -modlev "" "" \
      ++ $*`

######################################################################
# parametres necessaires pour la parallelisation
#
rep_sortie=${ici}/registre_table_postprod_${exp}
test -d $rep_sortie || mkdir -p $rep_sortie

RDIAG=${RDIAG:=r.diag}
rep_sample=$datadir

# parametre de la parallelisation ...
nb_job_dm=16
#working_dm=lscratch
working_dm=${working}/dm

nb_job_dp=8
#working_dp=lscratch
working_dp=${working}/dp

#nb_job_pm=16
nb_job_pm=16
working_pm=${working}/pm

nb_job_pp=6
#working_pp=lscratch
working_pp=$working/pp


nb_job_ol=10
working_ol=${working}/ol

nb_job_dh=10
working_dh=${working}/dh


######################################################################


destdir=$outdir

# IDTIME format YYYYMM

andebut=`echo $IDTIME1 | cut -c 1-4`
anfin=`echo $IDTIME2 | cut -c 1-4`

mois=`echo $IDTIME1 | cut -c 5-6`

# gemclim3331
#dirin=$datadir/${UM_EXEC_exp}_$IDTIME2

## pour GEM500

eval `grep ^GEM_exp $UM_EX | sed 's/,/;/g' | sed 's/ //g' `
ExEc=${GEM_exp%_YYYYMM}
dirin=$datadir/${ExEc}_${IDTIME1}



# nous avons les liens localement

ici=`pwd`

#gemclim3331 CONFIG=$ici/gemclim_settings.nml
CONFIG=$ici/gem_settings.nml
OUTCFG=$ici/outcfg.out


# Pil_max et Pil_hblen sont sur la meme ligne!
eval `grep Pil_max $CONFIG | sed 's/,/;/g' | sed 's/ //g'`

# resolution
eval  `grep Grd_dx $CONFIG | sed 's/,/;/g' | sed 's/ //g'`
eval  `grep Grd_dx $CONFIG | sed 's/,/;/g' | sed 's/ //g'`

# ne tenir compte que d'annee bissextile ou de 365 jours/an

CLIMAT_leap_year_defaut="1"
calendar=gregorian

eval `grep Step_leapyears_L $CONFIG | sed 's/,/;/g' | sed 's/ //g' | sed 's/\.//g'`
CLIMAT_leap_year=$Step_leapyears_L

CLIMAT_leap_year=${CLIMAT_leap_year:-${CLIMAT_leap_year_defaut}}

if [ "`echo ${CLIMAT_leap_year} | tr "[:lower:]" "[:upper:]"`" = "TRUE" -o "${CLIMAT_leap_year}" = "1" ]
then
  CLIMAT_leap_year="1"
else
  CLIMAT_leap_year="0"
fi

# POUR LE MOMENT LIMITONS LES POSSIBILITES

if [ "${CLIMAT_leap_year}" -ne "1" ]
then
   calendar='365_day'

fi

# cherchons la variable TT pour avoir NIS et NJS (TT ici est t(abri))
# TT est ST ==> tas

filein=`ls $dirin/dm* | head -1`
eval `debut_fin_rpn $filein TT`

#domaine libre ici: nis-2*(Pil_hblen+Pil_max+5 )

DP_NI1=`echo $Pil_hblen $Pil_maxcfl | awk '{print $1 + $2 + 5 + 1 }' `
DP_NJ1=`echo $Pil_hblen $Pil_maxcfl | awk '{print $1 + $2 + 5 + 1 }' `
DP_NI2=`echo $Pil_hblen $Pil_maxcfl $nis | awk '{print $3 - ($1 + $2 + 5 ) }' `
DP_NJ2=`echo $Pil_hblen $Pil_maxcfl $njs | awk '{print $3 - ($1 + $2 + 5 ) }' `

#  Maintenant pour le fichier pm* (les champs issus de la physique)
# T5 est TMIN (abri)  ==> tsmin

filein=`ls $dirin/pm* | head -1`
eval `debut_fin_rpn $filein T5`


# La grille physique est defini comme 3 points de moins grand que cfl+5
# donc domaine libre ici: nis-2*(Pil_max +5 - 3 )

#donc pointeur hblen +3 +1  a gauche et  nis(phys) -hblen -3  a droite


PM_NI1=`echo $Pil_hblen 3 | awk '{print $1 + $2 + 1 }' `
PM_NJ1=`echo $Pil_hblen 3 | awk '{print $1 + $2 + 1 }' `
PM_NI2=`echo $Pil_hblen 3 $nis | awk '{print $3 - ($1 + $2) }' `
PM_NJ2=`echo $Pil_hblen 3 $njs | awk '{print $3 - ($1 + $2) }' `


# preparation des fichiers attributs

# Section pour modifier les attributs globaux
#

attr2=$TMPDIR/attribut_globaux_mod_$$.dat

if [ -f "${globattr}" ]
then
    attr_glob="${globattr}"
else
    attr_glob="$OURALIB/data/attribut_section_globale.dat"
fi


attr_dm=$ici/work/attr_dm_$$
attr_dp=$ici/work/attr_dp_$$
attr_pm=$ici/work/attr_pm_$$
attr_pp=$ici/work/attr_pp_$$
attr_dh=$ici/work/attr_dh_$$


cp ${attr_glob}  $attr_pm
cp ${attr_glob}  $attr_dm
cp ${attr_glob}  $attr_dp
cp ${attr_glob}  $attr_pp
cp ${attr_glob}  $attr_dh

# enlever $exp du datadir pour les convert !

datadir1=`dirname $datadir `


if [ "${eponge}" = '0' ]
then
   DP_NI1=0 ; DP_NJ1=0 ; DP_NJ2=0 ; DP_NI2=0
   PM_NI1=0 ; PM_NJ1=0 ; PM_NJ2=0 ; PM_NI2=0
else

#  Hypothese ici: format eponge: eponge='free,-30' (mis dans SURVEILLE_TABLE_POST_PROD_run.sh
# grid = free et on enleve une zone supplementaire zone=-30
# alors DP_NI1=DP_NJ1=DP_NJ2=DP_NI2=${zone}

   grid=`echo $eponge | sed 's/,/ /' | awk '{print $1}'`
   zone=`echo $eponge | sed 's/,/ /' | awk '{print $2}'`

   if [ "${grid}" = 'free' ]
   then
      DP_NI1=${zone} ; DP_NJ1=${zone} ; DP_NJ2=${zone} ; DP_NI2=${zone}
      PM_NI1=${zone} ; PM_NJ1=${zone} ; PM_NJ2=${zone} ; PM_NI2=${zone}
   fi

fi



# preparation du roulement enter les mois

if [ -d $ici/work/initfiles ]
then
    :
else
   mkdir -p $ici/work/initfiles
fi
mkdir -p $ici/work/new_initfiles




    ls $dirin/dp*  >/dev/null 2>&1
    xit=$?

    if [ "${xit}" -ne 0 ]
    then
	:  #pas de fichier
    else
	ls $dirin/dp* > $TMPDIR/$$_liste_$$
	fichier_dp=` cat $TMPDIR/$$_liste_$$ | head -1`
	rm $TMPDIR/$$_liste_$$

	liste_var_dp=`r.fstliste -izfst $fichier_dp  -typvar P -col 1`
	nb_var_tot=`echo $liste_var_dp | wc -w`
	pos=1


	tmp=${ici}/out_$$
        rm -f $tmp

	# on lance les job en parallele pour nb_job_dp variables en meme temps
	list(){
	      for var in $liste_var_dp
		do
		  echo "$var"
		done
		}

	      list | xargs -t -P $nb_job_dp -I {} sh -c '(convert_dp.sh -months $2 -exp $3 -archdir_S $4 -destdir $5 -endyear $6 -startyear $7  -I1=$8 -J1=$9 -I2=${10} -J2=${11} -calendar ${12} -serie mensuelle -attr ${13} -varname {} -working ${14} > ${16}/out_convert_dp_{}_${6}${2} 2>&1 || echo "no_ok=${}" >>${15} )' _ {} "$mois" "$exp" "$datadir" "$destdir" "$anfin" "$andebut" "$DP_NI1" "$DP_NJ1" "$DP_NI2" "$DP_NJ2" "$calendar" "${attr_dp}" "$working_dp" "${tmp}" "${rep_sortie}"

	touch $tmp
	erreur=`cat $tmp | grep no_ok | wc -l`

	if [ "${erreur}" -ne 0 ]
	then
            echo 'erreur dans traducteur.sh, portion convert_dp'
            exit 5
	fi
	rm -f $tmp

	#menage

	rm -rf $TMPDIR/*

    fi
wait

#champs pp (c. a d. les autres variable autres que 3d et champs screen)



# faire test poir remplacer la switch
    nopp=non

    if [ "$nopp" = 'oui' ]
    then
	:

    else
	ls $dirin/pp*   >/dev/null 2>&1
	xit=$?

	if [ "${xit}" -ne 0 ]
	then
	    :

	else



	    #special

	    ls ${dirin}*/pp* > $TMPDIR/$$_liste_$$
	    #	ls $rep_sample/${exp}_${anfin}*/pp* > $TMPDIR/$$_liste_$$
	    fichier_pp=` cat $TMPDIR/$$_liste_$$ | head -1`
	    rm $TMPDIR/$$_liste_$$

	    liste_var_pp=`r.fstliste -izfst $fichier_pp  -typvar P -col 1`
	    nb_var_tot=`echo $liste_var_pp | wc -w`
	    pos=1


	    tmp=${ici}/out_$$
	    : >$tmp


	    time( #debut du timing
		# on decoupe la liste de variables en paquet de $nb_job_para de long
		while [ ${pos} -le ${nb_var_tot} ]
		do
		    pos_fin=`expr $pos + $nb_job_pp - 1`
		    liste_var=`echo $liste_var_pp | cut -d' ' -f${pos}-${pos_fin}`

		    # on lance les job en parallele pour le paquet de variables
		    for var in $liste_var
		    do
			fichier_sortie=$rep_sortie/out_convert_pp_${var}_${anfin}$mois

			( convert_pp.sh -months $mois -exp $exp -archdir_S $datadir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie mensuelle -attr ${attr_pp} -year0 $year0 -varname $var -working $working_pp -bilan_hum non > $fichier_sortie 2>&1 ||  echo "nook=${var}" >>${tmp} ) &
		    done
                    wait

		    # on passe au paquet suivant
		    pos=`expr $pos_fin + 1`
		done
	    ) # fin du timing

	    touch $tmp
	    erreur=`cat $tmp | grep nook | wc -l`
	    rm -f $tmp

	    if [ "${erreur}" -ne 0 ]
	    then
		echo 'erreur dans traducteur.sh, portion convert_pp'
		exit 6
	    fi
	fi

 #menage

	rm -rf $TMPDIR/*


    fi


####################
#champs dm (c. a d. champs screens)

    ls $dirin/dm*  > /dev/null 2>&1
    xit=$?

    if [ "${xit}" -ne 0 ]
    then
	:
    else

	ls ${dirin}/dm* > $TMPDIR/$$_liste_$$
	fichier_dm=` cat $TMPDIR/$$_liste_$$ | head -1`
	rm $TMPDIR/$$_liste_$$

	liste_var_dm=`r.fstliste -izfst $fichier_dm  -typvar P -col 1`
	nb_var_dm=`echo $liste_var_dm | wc -w`
	pos=1

	tmp=${ici}/out_$$
	rm -f $tmp ; touch $tmp
		# on lance les job en parallele pour nb_job_dm variables en meme temps
	  list(){
		for var in $liste_var_dm
		do
		  echo "$var"
		done
		}

		list | xargs -t -P $nb_job_dm -I {} sh -c '(convert_dm.sh -months $2 -exp $3 -archdir_S $4 -destdir $5 -endyear $6 -startyear $7  -I1=$8 -J1=$9 -I2=${10} -J2=${11} -calendar ${12} -serie mensuelle -attr ${13} -varname {} -working ${14} > ${15}/out_convert_dm_{}_${6}${2} 2>&1 || echo "nook=${}" >>${16})' _ {} "$mois" "$exp" "$datadir" "$destdir" "$anfin" "$andebut" "$DP_NI1" "$DP_NJ1" "$DP_NI2" "$DP_NJ2" "$calendar" "${attr_dm}" "$working_dm" "$rep_sortie" "$tmp"

	erreur=`cat $tmp | grep nook | wc -l`


	if [ "${erreur}" -ne 0 ]
	then
	    echo 'erreur dans traducteur.sh, portion convert_dm'
	    exit 3
	fi
	rm -f $tmp

	rm -rf $TMPDIR/*

    fi
wait


#champs pm (c. a d. les autres variable autres que 3d et champs screen)

    ls $dirin/pm*   > /dev/null 2>&1
    xit=$?

    if [ "${xit}" -ne 0 ]
    then
	:
    else

	ls ${dirin}/pm* > $TMPDIR/$$_liste_$$
	fichier_pm=` cat $TMPDIR/$$_liste_$$ | head -1`
	rm $TMPDIR/$$_liste_$$


	liste_var_pm=`r.fstliste -izfst $fichier_pm  -typvar P -col 1`
	nb_var_tot=`echo $liste_var_pm | wc -w`
	pos=1

	tmp=${ici}/out_$$
	rm -f $tmp ; touch $tmp

		# on lance les job en parallele pour nb_job_pm variables en meme temps
	  list(){
		for var in $liste_var_pm
		do
		  echo "$var"
		done
		}

		list | xargs -t -P $nb_job_pm -I {} sh -c '(convert_pm.sh -months $2 -exp $3 -archdir_S $4 -destdir $5 -endyear $6 -startyear $7  -I1=$8 -J1=$9 -I2=${10} -J2=${11} -calendar ${12} -serie mensuelle -attr ${13} -year0 ${14}  -res ${15} -varname {} -working ${16} -bilan_hum non > ${17}/out_convert_pm_{}_${6}${2} 2>&1 ||   echo "nook={}" >>${18} )' _ {} "$mois" "$exp" "$datadir" "$destdir" "$anfin" "$andebut" "$PM_NI1" "$PM_NJ1" "$PM_NI2" "$PM_NJ2" "$calendar" "${attr_pm}" "$year0" "${Grd_dx}" "${working_pm}" "$rep_sortie" "$tmp"



	erreur=`cat $tmp | grep nook | wc -l`

	if [ "${erreur}" -ne 0 ]
	then
	    echo 'erreur dans traducteur.sh, portion convert_pm'
	    exit 7
	fi
	rm -f $tmp
	rm -rf $TMPDIR/*
    fi
wait



#champs  (OFFLINE)

    ls_ol=`echo $dirin | sed 's/Samples/Offline/'`
    ls `echo ${ls_ol}/ol* `   > /dev/null 2>&1
    xit=$?

    if [ "${xit}" -ne 0 -o  -z "${offline}" ]
    then
	:
    else

	echo ${ls_ol}/ol* > $TMPDIR/$$_liste_$$
	fichier_ol=` cat $TMPDIR/$$_liste_$$ | head -1`
	rm $TMPDIR/$$_liste_$$


	liste_var_ol=`r.fstliste -izfst $fichier_ol  -typvar P -col 1`
	nb_var_tot=`echo $liste_var_ol | wc -w`
	pos=1

	tmp=${ici}/out_$$
	rm -f $tmp ; touch $tmp
		# on lance les job en parallele pour nb_job_ol variables en meme temps
	  list(){
		for var in $liste_var_ol
		do
		  echo "$var"
		done
		}

		list | xargs -t -P $nb_job_ol -I {} sh -c '( prepare_ol.sh -months $2 -exp $3 -archdir_S $4 -destdir $5 -endyear $6 -startyear $7 -varname {} -working $8  > $9/out_prepare_ol_{}_${6}${2} 2>&1 ||   echo "nook={}" >>${10} )' _ {} "$mois" "$exp" "$datadir" "$destdir" "$anfin" "$andebut" "${working_ol}" "$rep_sortie" "$tmp"



	erreur=`cat $tmp | grep nook | wc -l`

	if [ "${erreur}" -ne 0 ]
	then
	    echo 'erreur dans traducteur.sh, portion convert_ol'
	    exit 7
	fi
	rm -f $tmp
	rm -rf $TMPDIR/*
    fi
wait




#section (variables au niveau modele)


    ls $dirin/dh*    > /dev/null 2>&1
    xit=$?

    if [ "${xit}" -ne 0 -o  -z "${modlev}" ]
    then
	:
    else

	ls ${dirin}/dh* > $TMPDIR/$$_liste_$$
	fichier_dh=` cat $TMPDIR/$$_liste_$$ | head -1`
	rm $TMPDIR/$$_liste_$$


	liste_var_dh=`r.fstliste -izfst $fichier_dh  -typvar P -col 1`
	nb_var_tot=`echo $liste_var_dh | wc -w`
	pos=1

	tmp=${ici}/out_$$
	rm -f $tmp ; touch $tmp

		# on lance les job en parallele pour nb_job_dh variables en meme temps
	  list(){
		for var in $liste_var_dh
		do
		  echo "$var"
		done
		}

		list | xargs -t -P $nb_job_dh -I {} sh -c '( convert_dh.sh -months $2 -exp $3 -archdir_S $4 -destdir $5 -calendar $6 -endyear $7 -startyear $8 -varname {} -working $9 -attr ${10} > ${11}/out_convert_dh_{}_${7}${2} 2>&1 ||   echo "nook={}" >>${12} )' _ {} "$mois" "$exp" "$datadir" "$destdir" "$calendar" "$anfin" "$andebut" "${working_dh}" "${attr_dh}" "$rep_sortie" "$tmp"




	erreur=`cat $tmp | grep nook | wc -l`

	if [ "${erreur}" -ne 0 ]
	then
	    echo 'erreur dans traducteur.sh, portion convert_dh'
	    exit 7
	fi
	rm -f $tmp
	rm -rf $TMPDIR/*
    fi
wait


# on fait un tar de toutes les sorties des convert dans registre
cd $rep_sortie
test -f out_convert_${anfin}${mois}.tar && rm out_convert_${anfin}${mois}.tar
test -f out_convert_${anfin}${mois}.tar.gz && rm out_convert_${anfin}${mois}.tar.gz

if [ "${xit}" -ne 0 -o  -z "${modlev}" ]
then
    tar -cvf out_convert_${anfin}${mois}.tar out_convert_*${anfin}${mois} && rm -rf out_convert_*${anfin}${mois}
else
    tar -cvf out_convert_${anfin}${mois}.tar out_convert_*${anfin}${mois} out_prepare_*${anfin}${mois} && rm -rf out_convert_*${anfin}${mois} out_prepare_*${anfin}${mois}
fi
gzip out_convert_${anfin}${mois}.tar

cd $ici
    

    
BILAN_HUM=${BILAN_HUM:-0}


in_bilhum='pr av ie ih uqvc vqvc dx'      # nom dans le modele
var_bilhum='ebq drdt dedt dfq pw'    #fichiers resultats
    

# verifier si les  intrants sont vraiment present 
# sinon on sort!
     
for i in `echo ${in_bilhum} | tr "[:lower:]" "[:upper:]"`
do
  
   if grep $i ${ici}/outcfg.out > /dev/null
   then
      :
   else 
   # il manque des variables pour faire le bilan d'humidite
      BILAN_HUM=0
   fi

done


#test pas de bilan:
BILAN_HUM=NON


if [ "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "OUI" -o "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "YES" -o "${BILAN_HUM}" = "1" ]

then
    
    BILAN_HUM="1"

#    var_bilhum='evap ebq drdt dedt dfq pw'    #fichiers resultats
# je ne sors pas evap car maintenant sorti OK du modele
# il faudra modifier bil_hum pour ce champs

    
    cd $destdir  


#faire boucle mensuelle


    month=$mois
    for month in ${months}
    do
	
    # les fichier sont locaux MAIS AVEC NOMS NETCDF!
    
	for i in ${in_bilhum}
	do
            case $i in 
		pr)  netname=pr ;;
		ie)   netname=clwvi ;;
		ih)   netname=prw  ;;
		uqvc) netname=uqvc ;;
		vqvc) netname=vqvc ;;
		av) netname=hfls ;;
		dx) netname=areacella ;;
            esac

	    rm -f ${destdir}/split/$i

            if [ "$i" = dx ]
	    then
		if [ -f dx ]
		then
		    :
		else
		    ln -s ${destdir}/split/${netname}_${exp}_${year0}_se.rpn  ${destdir}/split/$i
		fi
	    else

		ln -s ${destdir}/split/${netname}_${exp}_${anfin}${month}_se.rpn  ${destdir}/split/$i
	    fi
	done
	
	bilan_humidite.sh -rep $ici -run ${exp}_${anfin}${month}  -res ${res}


	for i in pr ie ih uqvc vqvc av
	do
            case $i in 
		pr)  netname=pr ;;
		ie)   netname=clwvi ;;
		ih)   netname=prw  ;;
		uqvc) netname=uqvc ;;
		vqvc) netname=vqvc ;;
		av) netname=hfls ;;
            esac
	    
	    rm -f ${destdir}/split/$i ${destdir}/split/${netname}_${exp}_${anfin}${month}_se.rpn
	done
    
    
	for sn in ${var_bilhum}
	do
	    tsfile=${sn}_${exp}_${anfin}${month}_se.rpn
            cp ${destdir}/split/$sn  ${destdir}/split/${tsfile}
	    
	done
	
	nb_var_tot=`echo $var_bilhum | wc -w`
	pos=1
	
	time( #debut du timing
	    # on decoupe la liste de variables en paquet de $nb_job_para de long
	    
	    while [ $pos -le $nb_var_tot ]
	    do
		pos_fin=`expr $pos + $nb_job_ol - 1`
		liste_var=`echo $var_bilhum | cut -d' ' -f${pos}-${pos_fin}`
		
		# il faudra faire la liste des variables demandees en sortie
		
		for var in $liste_var
		do 
	            
                    nomvar=`echo ${var} | tr [:lower:] [:upper:] `	
		    fichier_sortie=$rep_sortie/out_convert_hum${var}_${anfin}$mois
		
		    convert_pm.sh -exp $exp -archdir_S $destdir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=0 -J1=0 -I2=0 -J2=0 -calendar $calendar -serie mensuelle -attr ${attr_ol} -year0 $year0 -res ${Grd_dx} -varname $nomvar -working $working_pm -bilan_hum oui > $fichier_sortie 2>&1 &
		done
		wait
		
	    # on passe au paquet suivant
		pos=`expr $pos_fin + 1`
	    done
	)


    done
    # fin du timing	
    
    #menage
    rm -rf $TMPDIR/*
    
    
# on fait un tar de toutes les sorties des convert dans registre
    cd $rep_sortie
    test -f out_convert_hum${anfin}.tar && rm out_convert_hum${anfin}.tar
    test -f out_convert_hum${anfin}.tar.gz && rm out_convert_hum${anfin}.tar.gz
    tar -cvf out_convert_hum${anfin}.tar out_convert_*${anfin} && rm -rf out_convert_*${anfin}
    gzip out_convert_hum${anfin}.tar
    cd $ici

    
fi # fin bilan_hum


rm ${attr_dm} ${attr_dp} ${attr_pm}  ${attr_pp} ${attr_dh}


echo $0 termine


