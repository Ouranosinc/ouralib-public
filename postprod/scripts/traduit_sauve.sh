#!/bin/bash

#
# Ouranos
#
# Michel Giguere Juin 2014
#
# M. Giguere                           Revision Novembre 2014
# M. Giguere    Juillet 2015   _st ==> _se             _
# M. Giguere    Octobre 2019  MaJ pour Beluga

set -ax

eval `cclargs \
      -exp ",,,," ",,,," \
      -run ",,,," ",,,," \
      -table  ",,,," ",,,," \
      -destination ",,,," ",,,," "[repertoire ou mettre la copie]" \
      -offline "" "" \
      -modlev "" "" \
      -workdir ",,,," ",,,," "[ repertoire de travail]" \
      -switch_tmpdir "" "" \
      -dirdata ",,,," ",,,," "[ repertoire de donnees]" \
      -eponge "1" "1" \
      -globattr "" "" "[fichier contenant les attributs globaux]" \
    ++ $*`



set -e

# si dirdata contient le caractere : enlever la premier partie

if echo $dirdata | grep ':'
then
    dirdata=`echo $dirdata | cut -f2 -d:`
    
fi

if [ ! -d ${destination} ]
then
   mkdir -p ${destination} 
fi

# equivalent scratch
if [ ! -d ${workdir} ]
then
   mkdir -p ${workdir}
fi

# verifier si on utilise slurm_tmpdir
if [[ -n "$switch_tmpdir" ]]; then
    rest="${workdir#/*/}"
    workdir="$SLURM_TMPDIR/$rest"
    echo "On utilise SLURM_TMPDIR"
    echo ${workdir}
fi
# preparation de work

ici=`pwd`

if [ -d $ici/work ]
then
    :
else
    mkdir -p $ici/work
fi

# nous sommes dans le repertoire de la table

# allons faire les liens dans work
cd $ici/work


ln -s $ici/configexp.cfg .
ln -s $ici/gem_settings.nml .
ln -s $ici/outcfg.out
#CONFIG=$ici/gem_settings.nml

eval `grep ^GEM_exp configexp.cfg`

if [ -z $GEM_exp ]
then
        exit 33
fi

if [ `echo  $GEM_exp | grep '_' ` ]
then
    ExEc=${GEM_exp%YYYYMM}
    ZTIME=${run#${ExEc}}
else
    ZTIME=`echo $run | cut -f2 -d'_'`
fi

mois=`echo $ZTIME | cut -c 5-6`
year=`echo $ZTIME | cut -c 1-4`

# preparation repertoire pour bilan_humidite

if [ ! -d $ici/work/split ]
then
    mkdir ${ici}/work/split
fi

# avons nous a faire la traduction des champs geophysiques?


eval `grep BILAN_HUM configexp.cfg | sed 's/,/;/g' | sed 's/ //g'`

if [ "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "OUI" -o "`echo ${BILAN_HUM} | tr "[:lower:]" "[:upper:]"`" = "YES" -o "${BILAN_HUM}" = "1" ]
then
    BILAN_HUM=1
fi  		

# on revient au repertoire de la table
cd $ici


if [ ! -f ./TRAD_GEOP ]
then

# verifier si le premier fichier pm dans datadir de $run  est present 

    iniID=`ls $dirdata | head -1`
    fichier_pm=`ls $dirdata/$iniID/pm* | head -1`
 
    if [ -f "${fichier_pm}" ]                                                                                
    then  

	traducteur_geop.sh -exp $exp -IDTIME1 ${year}$mois -IDTIME2 ${year}$mois -year0 $year -datadir $dirdata -outdir $ici/work -working=$workdir -eponge ${eponge} -globattr ${globattr}

	# evaluation de  rep_archivage dans le script de controle

	user=$USER    # au cas ou...
	eval `grep -a 'rep_archivage=' SURVEILLE_TABLE_POST_PROD_${exp}.sh | grep -v ^#`

	ARCHIVE=${rep_archivage}/$exp
	if [ ! -d "$ARCHIVE" ]
	then
	    mkdir -p  "$ARCHIVE"
	fi

    # On vailde le schema urbain et on selectionne le sfturf correspondant
    eval `grep SCHMURB gem_settings.nml | sed 's/,/;/g' | sed 's/ //g'`
    schmurb=$SCHMURB

    if [ "$schmurb" = "TEB" ]
    then
        # TEB actif, on utilise sfturfteb
        ncrename -v sfturfteb,sfturf $ici/work/${year}00/sfturfteb_${exp}_fx.nc
        mv $ici/work/${year}00/sfturfteb_${exp}_fx.nc $ici/work/${year}00/sfturf_${exp}_fx.nc
        rm -f $ici/work/${year}00/sfturfnoteb_${exp}_fx.nc
    else
        # TEB inactif on utilise sfturfnoteb
        ncrename -v sfturfnoteb,sfturf $ici/work/${year}00/sfturfnoteb_${exp}_fx.nc
        mv $ici/work/${year}00/sfturfnoteb_${exp}_fx.nc $ici/work/${year}00/sfturf_${exp}_fx.nc
        rm -f $ici/work/${year}00/sfturfteb_${exp}_fx.nc
    fi


	rsync -aruvl $ici/work/${year}00 ${ARCHIVE}
	# une copie dans le transit
	rsync -aruvl $ici/work/${year}00 ${destination}
	
	echo 'traduit_geop=FAIT' > $ici/TRAD_GEOP

	
    fi

    # enlever les liens dans le repertoire work

#    rm $ici/work/configexp.cfg
#    rm $ici/work/gem_settings.nml
#    rm $ici/work/outcfg.out
#    rm $workdir/TRAD_en_cours

#    exit 0
fi


# travail usuel.....
# debutons le calcul 

if [ -f $ici/work/TRAD_en_cours ]
then 
    exit 7
fi


edite_table_post_prod.sh -temps ${year}${mois} -table $table -trad 999  -debug $debug


# cd $workdir

touch $ici/work/TRAD_en_cours

. $ici/work/configexp.cfg

year0=`echo ${CLIMAT_startdate} | cut -c 1-4`

# on fait la traduction

# on passe a la traduction journaliere
# donc si un mois est termine alors on boucle a tous les jours simules pour la traduction en netcdf

# cd $ici

traducteur.sh -exp $exp -IDTIME1 ${year}${mois} -IDTIME2 ${year}${mois} -year0 $year0 -datadir $dirdata -outdir $ici/work -working=$workdir -eponge ${eponge} -globattr ${globattr} -offline ${offline} -modlev ${modlev}



# archive
# traduction faite garder tout dans workdir car traducteur peut etre en parallele
# nous voulons les mois format YYYYMM et transfert dans destination ( le transit )

rsync -aruvl $ici/work/${year}?? ${destination}

#
# faire menage et un nettoyage de fichier rpn ici!
#


#  Attention si sauvegarde des fichier necessaires a SPS
# PR devient PR0  donc la liste de $offline est incorrect
# PATCH  si PR alors prendre PR0


if [ -n "${offline}" ]
then
    if [ ! -d  ${ici}/work/Offline/${exp}_${year}${mois} ]
    then
 	mkdir -p ${ici}/work/Offline/${exp}_${year}${mois}
    fi


    # la liste de variable pour editfst
	offl=${offline/PR/PR0}
    offl="'${offl//:/\',\'}'"

    # On trouve tous les jours du mois
    jours=$( find  ${workdir}/ol/ -name "*_se.rpn" -printf '%f\n' | cut -d'_' -f3 | sort | uniq | tr '\n' ' ')

    # On fusionne toutes les variables demandées en fichiers journaliers
    for jour in $jours; do
        editfst -s ${workdir}/ol/*_${exp}_${jour}_se.rpn -d ${ici}/work/Offline/${exp}_${year}${mois}/FORCING_${jour}.fst <<STOP
 desire(-1,['^^', '>>', ${offl}])
 stdcopi(-1)
 end
STOP
    done
    rsync -aruvl $ici/work/Offline ${destination}
    rm -rf ${ici}/work/Offline
else
    rm -f  ${ici}/work/*_se.rpn
fi


if [ -n "${modlev}" ]
then

    # il sont dans ${ici}/work/niveaux_modele

    ls $ici/work/niveaux_modele/${year}${mois}/*_${exp}_${year}${mois}_se.nc
    xit=$?

    if [ ${xit} -eq 0 ]
    then
	rsync -aruvl $ici/work/niveaux_modele ${destination}
	rm -rf ${ici}/work/niveaux_modele/${year}${mois}
    fi
fi



rm -rf ${workdir}/d[hmp]/*_${exp}_${year}${mois}??_se.rpn
rm -rf ${workdir}/p[mp]/*_${exp}_${year}${mois}??_se.rpn



rm -rf $ici/work/${year}*
rm -f $ici/work/*_${exp}_${year}*_se

rm $ici/work/configexp.cfg
rm $ici/work/gem_settings.nml
rm $ici/work/outcfg.out
rm $ici/work/TRAD_en_cours

#  cd $ici

# SI nous sommes a la fin seulement

edite_table_post_prod.sh -temps ${year}${mois} -table $table -trad 1  -debug $debug


echo termine


