#!/bin/ksh

#  Michel Giguere    dec. 2017
#  Ouranos
#
#  M. Giguere  Octobre 2019            MaJ pour Beluga
#  P. Bourgault Mai 2024               Ajout du nettoyage se->fx et du calcul des invariants secondaires
#
#  Archive en netcdf les champs geophysiques utilises par le modele a partir
#  des champs de sortie brut au temps 0, puis calcule les invariants secondaires
#
# 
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

eval `cclargs \
     -exp ,,,, ,,,, \
     -IDTIME1 ,,,, ,,,, \
     -IDTIME2 ,,,, ,,,, \
     -year0 ,,,, ,,,, \
     -datadir ,,,, ,,,, \
     -outdir ,,,, ,,,, \
     -eponge "1" "1" \
     -working "" "" \
     -globattr "" "" "[fichier contenant les attributs globaux]" \
      ++ $*`

######################################################################
# parametres necessaires pour la parallelisation
#

ici=`pwd`

rep_sortie=${ici}/registre_table_postprod_${exp}
test -d $rep_sortie || mkdir -p $rep_sortie

RDIAG=${RDIAG:=r.diag}
rep_sample=$datadir

# parametre de la parallelisation ...

nb_job_pm=11


working_pm=${working}/pm


######################################################################


destdir=$outdir

# IDTIME format YYYYMM

andebut=`echo $IDTIME1 | cut -c 1-4`
anfin=`echo $IDTIME2 | cut -c 1-4`

inimois=`echo $IDTIME1 | cut -c 5-6`


# nous avons les liens localement

ici=`pwd`

## UM_EX=$ici/configexp.dot.cfg
## CONFIG=$ici/gemclim_settings.nml

UM_EX=$ici/configexp.cfg
CONFIG=$ici/gem_settings.nml
OUTCFG=$ici/outcfg.out



## pour GEM500
eval `grep ^GEM_exp ${UM_EX}`
#ExEc=`echo $GEM_exp | sed 's/_YYYYMM//g' `
ExEc=${GEM_exp%_YYYYMM}
dirin=$datadir/${ExEc}_${IDTIME1}



#GEM  # Pil_max et Pil_hblen sont sur la meme ligne!
#GEM  eval `grep Pil_max $CONFIG | sed 's/,/;/g' | sed 's/ //g'`

# resolution
eval  `grep Grd_dx $CONFIG | sed 's/,/;/g' | sed 's/ //g'`
eval  `grep Grd_dx $CONFIG | sed 's/,/;/g' | sed 's/ //g'`

# ne tenir compte que d'annee bissextile ou de 365 jours/an

CLIMAT_leap_year_defaut="1"
calendar=gregorian

eval `grep Leap_years_L $CONFIG | sed 's/,/;/g' | sed 's/ //g'`

CLIMAT_leap_year=${CLIMAT_leap_year:-${CLIMAT_leap_year_defaut}}

if [ "`echo ${CLIMAT_leap_year} | tr "[:lower:]" "[:upper:]"`" = "OUI" -o \
     "`echo ${CLIMAT_leap_year} | tr "[:lower:]" "[:upper:]"`" = "YES" -o \
           "${CLIMAT_leap_year}"                               =  "1" ]; then
  CLIMAT_leap_year="1"
else
  CLIMAT_leap_year="0"
fi

# POUR LE MOMENT LIMITONS LES POSSIBILITES

if [ "${CLIMAT_leap_year}" -ne "1" ] 
then
   calendar='365_day'

fi

IDTIME="${andebut}00"

#<<<

#  Maintenant pour le fichier pm* (les champs issus de la physique)
# T5 est TMIN (abri)  ==> tsmin

filein=`ls $dirin/pm* | head -1`
nis=`voir -style ninjnk  -iment $filein | grep T5 | awk '{print $5}' `
njs=`voir -style ninjnk  -iment $filein | grep T5 |  awk '{print $6}' `
# no more ^^      eval `debut_fin_rpn $filein T5`


#>>>

# La grille physique est defini comme 3 points de moins grand que cfl+5
# donc domaine libre ici: nis-2*(Pil_max +5 - 3 )



#donc pointeur hblen +3 +1  a gauche et  nis(phys) -hblen -3  a droite

eval `grep Lam_blend_H $CONFIG | sed 's/,/;/g' | sed 's/ //g'`
Pil_hblen=$Lam_blend_H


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


cp ${attr_glob}  $ici/attr_pm_$$


attr_pm=$ici/attr_pm_$$

# enlever $exp du datadir pour les convert !

datadir1=`dirname $datadir `

echo 'dans traducteur_geop, bilan_hum='${BILAN_HUM}

if [ "${eponge}" -eq 0 ]
then
   PM_NI1=0 ; PM_NJ1=0 ; PM_NJ2=0 ; PM_NI2=0
else

#  Hypothese ici: format eponge: eponge='free,-30' (mis dans SURVEILLE_TABLE_POST_PROD_run.sh 
# grid = free et on enleve une zone supplementaire zone=-30
# alors DP_NI1=DP_NJ1=DP_NJ2=DP_NI2=${zone}

   grid=`echo $eponge | sed 's/,/ /' | awk '{print $1}'`
   zone=`echo $eponge | sed 's/,/ /' | awk '{print $2}'`    

   if [ "${grid}" = 'free' ]
   then
      PM_NI1=${zone} ; PM_NJ1=${zone} ; PM_NJ2=${zone} ; PM_NI2=${zone}
   fi

fi



#termine la section generale, maintenant au temps 0

month=step0
dirin=$datadir/${ExEc}_${month}
inimois=00
filein=`ls $dirin/pm* | head -1`


# automatiser cette  liste 

liste_var_geop='DX 2F SAND CLAY DPTH Y2C MG 2V FU E8 C9 H7 HT D2 D5 LDEP ME WT LN LX'

nb_var_tot=`echo $liste_var_geop | wc -w`
pos=1

tmp=${ici}/out_$$
: >$tmp

time( #debut du timing
# on decoupe la liste de variables en paquet de $nb_job_para de long
    while [ $pos -le $nb_var_tot ]
    do
	pos_fin=`expr $pos + $nb_job_pm - 1`
	liste_var=`echo $liste_var_geop | cut -d' ' -f${pos}-${pos_fin}`
	
    # on lance les job en parallele pour le paquet de variables
	for var in $liste_var
	do 
	    if [ "$var" = "Y2C" ]
	    then
		# Y2C est un amalgame de 5 champs, selection:  pour nous: Y2C1 ==> Y2C5
 
		#		tempo_Y2C=$destdir/${UM_EXEC_exp}_${year}${inimois}

#		tempo_Y2C=$destdir/${year}${inimois}
		tempo_Y2C=${working_pm}/${year}${inimois}

		mkdir -p $tempo_Y2C

		for i in 1 2 3 4 5
		do
		    lv1=$i
		    varlev=$var$i
		    

		    $RDIAG select $filein $tempo_Y2C/pm_y2c$lv1 -name Y2C -lv1 $lv1 -lv2 $lv1 -kind ARBITRAIRE
		    $RDIAG newnam  $tempo_Y2C/pm_y2c$lv1  $tempo_Y2C/tmp -name ${varlev}
		    mv $tempo_Y2C/tmp $tempo_Y2C/pm_y2c$lv1
		    

		    fichier_sortie=$rep_sortie/out_convert_geop_${varlev}_${anfin}

		    convert_pm.sh -exp $exp -archdir_S ${tempo_Y2C} -destdir ${destdir} -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname ${varlev} -months 00 -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp

#		    		    convert_pm.sh -exp $exp -archdir_S $destdir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname ${varlev} -months $inimois -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp
	    

		    varlev=''
#		    rm $tempo_Y2C/pm_y2c$lv1
		done

		var=''
        elif [ "$var" = "2V" ]
	    then
		# 2V est un amalgame de 26 champs, selection, on veut 2V21 pour sfturf
 
		tempo_2V=${working_pm}/${year}${inimois}

		mkdir -p $tempo_2V

		
        lv1=21
        varlev=$var$lv1
        

        $RDIAG select $filein $tempo_2V/pm_2V$lv1 -name 2V -lv1 $lv1 -lv2 $lv1 -kind ARBITRAIRE
        $RDIAG newnam  $tempo_2V/pm_2V$lv1  $tempo_2V/tmp -name ${varlev}
        mv $tempo_2V/tmp $tempo_2V/pm_2V$lv1
        

        fichier_sortie=$rep_sortie/out_convert_geop_${varlev}_${anfin}

        convert_pm.sh -exp $exp -archdir_S ${tempo_2V} -destdir ${destdir} -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname ${varlev} -months 00 -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp
	    
		varlev=''

		var=''

        elif [ "$var" = "WT" ]
	    then
		# WT est un amalgame de 4(?) champs, selection
		tempo_WT=${working_pm}/${year}${inimois}

		mkdir -p $tempo_WT

		for i in 1 2 3 4 5 6 7
		do
        lv1=$i
        varlev=$var$lv1
        

        $RDIAG select $filein $tempo_WT/pm_WT$lv1 -name WT -lv1 $lv1 -lv2 $lv1 -kind ARBITRAIRE
        $RDIAG newnam  $tempo_WT/pm_WT$lv1  $tempo_WT/tmp -name ${varlev}
        mv $tempo_WT/tmp $tempo_WT/pm_WT$lv1
        

        fichier_sortie=$rep_sortie/out_convert_geop_${varlev}_${anfin}

        convert_pm.sh -exp $exp -archdir_S ${tempo_WT} -destdir ${destdir} -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname ${varlev} -months 00 -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp

#		    		    convert_pm.sh -exp $exp -archdir_S $destdir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname ${varlev} -months $inimois -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp
	    

		    varlev=''
#		    rm $tempo_Y2C/pm_y2c$lv1
        done
		var=''
				    
	    else


		fichier_sortie=$rep_sortie/out_convert_geop_${var}_${anfin}

		convert_pm.sh -exp $exp -archdir_S $datadir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname $var -months $month -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp
#	    	    ( convert_pm.sh -exp $exp -archdir_S $datadir -destdir $destdir -endyear $anfin -startyear $andebut  -I1=$PM_NI1 -J1=$PM_NJ1 -I2=$PM_NI2 -J2=$PM_NJ2 -calendar $calendar -serie ponctuel -attr ${attr_pm} -year0 $year0 -res ${Grd_dx} -varname $var -months $inimois -working $working_pm -bilan_hum non > $fichier_sortie 2>&1;  echo $var:$? >>$tmp )&

	    fi
	done

	wait
	
	
	# on passe au paquet suivant
	
	pos=`expr $pos_fin + 1`
    done
) # fin du timing	


cat $tmp



erreur=`cat $tmp | grep -v :0 | wc -l`
rm -f $tmp

if [ "${erreur}" -ne 0 ]
then
    echo 'erreur dans traducteur_geop.sh'
    exit 2
fi

## INVARIANTS SECONDAIRES
liste_var_inv=`find ${destdir}/${IDTIME} -name "*.nc" -printf '%f\n' | cut -d '_' -f1 | tr '\n' ' '`
INVTMP=$TMPDIR/invariants/
mkdir -p $INVTMP

trouve_datfile() {
    datfile=${1}.dat
    
    if [ ! -f ./"${datfile}" ]
    then
        attrdir="$OURALIB/data"
        datfile="$OURALIB/data/${datfile}"
    
        if [ ! -f "${datfile}" ]
        then
            echo "${datfile}" 'introuvable, exit -10'
            exit -10
        fi
    fi
    echo $datfile
}


# Nettoyage
#  se -> fx, supression de "time", supression des coords verticales inutiles
for vvv in $liste_var_inv
do
  invin="${destdir}/${IDTIME}/${vvv}_${exp}_${IDTIME}_se.nc"

  # Eliminer la dimension temporelle en la degenerant a l'aide d'une "moyenne" sur le premier
  # de la series (indice 0)
  ncwa -O -a time -d time,0,0 ${invin} $INVTMP/${vvv}_temp.nc

  # Eliminer les dimensions verticale deja degeneree; selection des variables a conserver ce
  # qui permet de se  debarrasser des variables ayant le meme nom que les dimensions disparues 
  #--------------------
  ncks -4 -A -M  -v ${vvv},lat,lon,rotated_pole $INVTMP/${vvv}_temp.nc $INVTMP/${vvv}_temp2.nc

  # Eliminer les attributs relatifs aux dimensions disparues
  nb_lev=`cdo showlevel $INVTMP/${vvv}_temp2.nc | wc -w`
  var_dat_file=`trouve_datfile $vvv`
  new_cell_meth=`cat ${var_dat_file} | grep ^cell_method | cut -d'=' -f2 | sed "s/'//g"`

  if [ ${nb_lev} -gt 1 ] ; then
    ncatted -a time_desc,${vvv},d,, -a cell_methods,${vvv},o,c,"${new_cell_meth}"  $INVTMP/${vvv}_temp2.nc ${destdir}/${IDTIME}/${vvv}_${exp}_fx.nc
  else
    ncatted -a time_desc,${vvv},d,, -a cell_methods,${vvv},o,c,"${new_cell_meth}" -a level_desc,${vvv},d,, $INVTMP/${vvv}_temp2.nc ${destdir}/${IDTIME}/${vvv}_${exp}_fx.nc
  fi

  # Ménage du dossier de travail et supression du fichier se
  rm -f $INVTMP/*
  rm -f $invin
done


## Invariants secondaires
# Fonction qui s'assure qu'on a les dépendances
faisable() {
  var=$1
  for dep in ${@:2}; do
    if [ $dep != "coeff" ] && [ ! -f ${destdir}/${IDTIME}/${dep}_${exp}_fx.nc ]
    then
        echo "${destdir}/$IDTIME/${dep}_${exp}_fx.nc introuvable, mais nécessaire pour calculer ${var}. exit -11"
        exit -11
    fi
  done
}

# Fusionne les variables de plusieurs netCDFs vers out
ncfusion() {
  out=$1
  for var in ${@:2}; do
    if [ $var == 'coeff' ]; then
        ncfich="${ici}/${exp}_coeff_conv_eau_couches_sol.nc"
    else
        ncfich="${destdir}/$IDTIME/${var}_${exp}_fx.nc"
    fi
    if [ $var == $2 ]; then
      cp ${ncfich} ${out}
    else
      ncks -A -v ${var} ${ncfich} ${out}
    fi
  done
}

# Ajoute à un fichier nc les attributs depuis un "fichier" "def_attribut".
ajoute_attributs() {
  ncin=$1
  var=`cat $2 | head -1 | cut -d' ' -f2 | cut -d';' -f1`
  attrs=`cat $2 | tail -n +2 | cut -d';' -f1 | awk '{$1=$1;print}'`
  ncout=$3

  args=""
  FillValue=""
  while IFS= read -r line; do
    nom=`echo $line | cut -d'=' -f1 | awk '{$1=$1;print}'`
    val=`echo $line | cut -d'=' -f2 | awk '{$1=$1;print}'`
    # On ne touche pas à la FillValue, il n'y en a pas anyway
    if [[ "$nom" != "_FillValue" ]]
    then
        args="${args} -a ${nom},${var},o,c,\"${val}\""
    fi
  done <<< "${attrs}"

  eval "ncatted ${args} ${ncin} ${ncout}"
}

mkdir -p $INVTMP

# L'ordre est important.
# wetlandFrac et clayfrac dépendent de sandfrac avant les changements sur celui-ci
# porosity, ksat, fldcapacity et mrsoc dépendent de sandfrac après les changements
for vvv in sftlf sftof wetlandFrac clayfrac sandfrac porosity ksat fldcapacity mrsofc sfturfnoteb
do

    datfile=`trouve_datfile $vvv`

    # Ce qui suit est dans un sous-shell pour éviter de polluer avec le contenu des datfiles
    (
        . ${datfile}
 
        # Renvoie une erreur si les intrants sont introuvables
        faisable ${vvv} ${intrants_nc}
        # Fusionne les intrants ensemble
        ncfusion ${INVTMP}/${vvv}_intrants.nc ${intrants_nc}

        echo "Faire ${vvv} selon la formule de ${datfile} : ${formule}"
        # calcul vers "${var}_extrant.nc", --coords copie les coordonnées (c'est par défaut, mais pourquoi pas le dire quand même)
        ncap2 -s "${formule}" --coords ${INVTMP}/${vvv}_intrants.nc ${INVTMP}/extrants.nc

        # Liste des intrants sauf la variable elle-même, séparés par une virgule, fonctionne avec python 2.7 et 3.10, devrait fonctionner avec le reste
        intrants_nc_virgule=`python -c "print(','.join(set('$intrants_nc'.split(' ')) - {'$vvv', ''}))"`
        if [ -n "$intrants_nc_virgule" ]; then  # Suppression des intrants dans la sortie (-q[uiet] -O[verwrite existing], -x[clude] -v[ariables])
            ncks  -q -O -x -v $intrants_nc_virgule ${INVTMP}/extrants.nc -o ${INVTMP}/${vvv}_extrant.nc
        else  # Le seul intrant était la variable elle-même, on copie.
            cp ${INVTMP}/extrants.nc ${INVTMP}/${vvv}_extrant.nc
        fi

        # Ajoute les attributs définis dans le bloc attribut
        echo "${bloc_attribut}" > $INVTMP/bloc_attribut_${vvv}
        ajoute_attributs ${INVTMP}/${vvv}_extrant.nc $INVTMP/bloc_attribut_${vvv} ${INVTMP}/${vvv}_${exp}_fx.nc

        if [ -n "${area_type}" ]; then # On ajoute le area_type si nécessaire
            cat > ${INVTMP}/formule_areatype <<END
defdim("type",1);
type[\$type]="${area_type}"s;
type@standard_name="area_type"s;
${vvv}c@coordinates="lat lon type"s"
END
            ncap2 -4 -S ${INVTMP}/formule_areatype ${INVTMP}/${vvv}_${exp}_fx.nc ${INVTMP}/${vvv}_${exp}_fx2.nc
            mv ${INVTMP}/${vvv}_${exp}_fx2.nc ${INVTMP}/${vvv}_${exp}_fx.nc
        fi
    )
    
    mv  ${INVTMP}/${vvv}_${exp}_fx.nc $destdir/${IDTIME}/${vvv}_${exp}_fx.nc
    rm -f ${INVTMP}/*

done

#Menage 
rm -rf $TMPDIR/*

cd $ici

rm ${attr_pm}

echo $0 termine

exit 0
