#! /bin/bash

# NOM: POST_PROD_VAR_EXTRA.SH
#
# AUTEUR: OURANOS JANVIER 2013 - HELENE COTE
#
# REVISIONS:
#
# Juillet 2015  MG:   les extensions _st ==> _se pour les series temporelles
#
#
# Michel Giguere  Janvier 2017
#                  ajustement pour nouveaux scripts termes_bilan_radiatif.sh et variables_sol_humidite.sh
#                  modification pour la VERSION OURALIB 1.4

# DESCRIPTION: Effectue la gestion de l'environnement 
#              le lancement du script genere_var_extra.sh
#              dans le but de produire de nouvelles variables
#              a partir de celles disponibles dans ${transitdir}
#
#             **************************************
#                       - ATTENTION - 
#             Dans l'etat actuel de la chaine de post-production,
#             il n'est pas prevu d'activer ce script dans un avenir
#             rapporche.
#
#             A la sortie de ce script, les nouvelles
#             variable crees a partir de celles disponibles
#             dans le transit, possedent plusieurs 
#             attributs ALTERES ou carrement MANQUANTS 
#             ****************************************
#
#
# HYPOTHESES:  1) le compte identifie par ${dataserv_usr} doit 
#                 etre prealablement regle pour etre capable
#                 de lancer des commandes "rsh" et/ou "ssh" qui
#                 originent du serveur qui execute la chaine
#                 de post-production et ${datahost} qui abrite les
#                 du ${transitdir}. Contactez L'administrateur des
#                 systemes pour plus d'information.
#              
#              2) Les archives contenues dans ${transitdir} respectent
#                 les conditions suivantes:
#                 
#                 2.1) la serie mensuelle ou annuelle de chaque variable 
#                      du modele est archivee individuellement dans
#                      un fichier en format netcdf
#
#                 2.2) Les fichiers netcdf sont classes dans une 
#                      arborescence respectant la forme 
#                      ${tansitdir}/${sim}/${temps}/*_${sim}_${temps}_se.nc
#
# CLEFS D'APPEL:
#          sim: Obligatoire. Code d'identification de la simulation
#
#      postdir: Obligatoire. Repertoire dans lequel la chaine de 
#               post-production est geree et executee.
#
#        temps: Obligatoire. Identificateur temporel (AAAA ou AAAAMM)
#               correspondant a aux sous-repertoires dans ${transitdir}
#               et par consequent aux lignes de la table
#
#        table: Obligatoire. Nom de la table de la forme
#               table_postprod_${sim}
#
#   transitdir: Obligatoire. Nom du repertoire contenant l'arborescence
#               des series netcdf a traiter (annuelles ou mensuelles) de la 
#               simulation.
#               Ex. /dmf2/climato/bbj/transit
#
#     datahost: Obligatoire. Serveur auquel est rattache le disque
#               ou se trouve le repertoire ${tansitdir}
#               Ex1) hera  si transitdir=/dmf2/climato/transit
#               Ex2) crios si transitdir=/data/climato/transit
#          
#  datserv_usr: Obligatoire. Usager pouvant lancer des commandes
#               rsh et/ou ssh vers datahost. Doit idealement
#               correspondre a la variable d'environnement $USER.
#               Les personnes autorisees peuvent utiliser climato
#               Defaut: climato
# 
#       debug:  Oui ou non pour rendre le script bavard
#               Defaut: non
# 
# ENTREE:
#
# SORTIE: 
######################################################################
eval `cclargs \
     -sim ",,,," ",,,," "[identificateur de la simulation]" \
     -postdir ",,,," ",,,," "[nom du repertoire de post production]" \
     -temps ",,,," ",,,," "[AAAA ou AAAAMM]" \
     -table ",,,," ",,,," "[nom de la table de gestion ]" \
     -transitdir ",,,," ",,,," "[ acces a l'arborescence des sorties brutes a traiter ]" \
     -workdir ",,,," ",,,," "[ repertoire de travail ]" \
     -switch_tmpdir "" "" "[ utiliser le slurm_tmpdir ]" \
     -datahost ",,,," ",,,," "[ hera, medus ou crios ]" \
     -dataserv_usr "climato" "climato" "[ usager sur le serveur de donnees defaut cliamto ]" \
     -debug "non" "non" "[si = oui, rend le script bavard (i.e. set -x)]" \
    ++ $*`

set -ae
test $debug = 'oui' && set -x
jobname=`basename $0`
#  banner $jobname

#--------------------------------------------------------------
# on verifie que les donnees du modele sont bien disponibles 
#--------------------------------------------------------------
case ${datahost} in
 'hera') trouve_donnees=`rsh ${datahost} "ls -l ${transitdir}/${sim}/${temps} | wc -l"` ;;
     * ) trouve_donnees=`ls -l ${transitdir}/${temps} | wc -l ` ;;
esac

if [ "${trouve_donnees}" -eq 0 ] ; then
  banner probleme
  echo le repertoire ${transitdir}/${temps} est inaccessible
  exit 10
fi


#--------------------------------------------------------------
# on edite la table pour indiquer qu'on debute le traitement
#--------------------------------------------------------------
edite_table_post_prod.sh -temps ${temps} -table $table -extravar 999

#--------------------------------------------------------------
# on verifie si on utilise le SLURM_TMPDIR
#--------------------------------------------------------------
if [[ -n "$switch_tmpdir" ]]; then
    rest="${workdir#/*/}"
    workdir="$SLURM_TMPDIR/$rest"
    if [ ! -d ${workdir} ] ; then
        mkdir -m 755 -p ${workdir}/work
        workdir=${workdir}/work
    fi
    echo "On utilise SLURM_TMPDIR"
    echo ${workdir}
fi

#--------------------------------------------------------------
# on va dans le ${postdir}/${sim}/${temps}_WORK
# CREATIon repertoire de travail
# $workdir si non defini

#--------------------------------------------------------------
ici=`pwd`
if [ ! -d ${workdir} ] ; then
  mkdir -m 755 -p ${postdir}/work
  workdir=${postdir}/work   
fi

#--------------------------------------------------------------
# on creer le fichier VAR_EXTRA_EN_COURS avec la date et l'heure
#--------------------------------------------------------------
#  date +%d/%m/%C%y' '%T > VAR_EXTRA_EN_COURS



# verification si le fichier de coefficent est present
# sinon on attend SAUF si nous sommes au premier mois.


# ce qui est demande:

an=`echo $temps | cut -c 1-4`
mois=`echo $temps | cut -c 5-6`

# le premier mois:

inimois=`cat table_postprod_${sim} | head -3 | tail -1 | awk '{print $1}' | cut -c 5-6`

echo calcul de ${sim}_coeff_conv_eau_couches_sol.nc si necessaire

if [ -f ${postdir}/${sim}_coeff_conv_eau_couches_sol.nc ]
then
    :
else
    
    if [ "${inimois}" !-eq "${mois}" ]
    then
	echo en attente du fichier ${sim}_coeff_conv_eau_couches_sol.nc
	exit 0
    fi

    # sommes nous au premier mois?

    IDTIME0=${an}00
    IDTIME1=${an}${mois}
    
    BEDROCK=${transitdir}/${IDTIME0}/dtb_${sim}_fx.nc
    
    
    if [ -f ${transitdir}/${IDTIME1}/volmrsll_${sim}_${IDTIME1}_se.nc ]
    then
	iii=volmrsll
	
    elif  [ -f ${transitdir}/${IDTIME1}/volmrsll_${sim}_${IDTIME1}_se.nc ] 
    then
	iii=volmrsfl
    else
	echo manque un fichier indiquant le nombre de niveau dans le sol
	exit 5
    fi
    
    cd $workdir
    
    coeff_conv_eau_couches_sol.sh \
	-moistfile ${transitdir}/${IDTIME1}/${iii}_${sim}_${IDTIME1}_se.nc \
	-bedrockfile ${BEDROCK} \
	-gemclimsetfile ${postdir}/gem_settings.nml \
	-sim ${sim} \
	-dirout ${ici}
    
    cd $ici 
fi
    
#-----------------------------------------------------------
# Traitement des termes du bilan radiatif
# Variables primaires:
# Variables secondaire:
# Par defaut, 
# LISTE_DE_BASE=
#------------------------------------------------------------

# temps format YYYYMM

tmp=${workdir}/out_$$
:> $tmp




if [ ! -d ${postdir}/TOUS_LES_FICHIERS_LOG ] ; then
    mkdir -m 755 -p ${postdir}/TOUS_LES_FICHIERS_LOG
fi


#lmonths='01 02 03 04 05 06 07 08 09 10 11 12'

#lmonth=$mois

#for i in $lmonths
#do

    tempo=${an}${mois}

    workp=${workdir}/XTRARAD_$tempo
    if [ ! -d ${workp} ] ; then
	mkdir -m 755 -p $workp
    fi
    
    termes_bilan_radiatif.sh -exp ${sim}  -IDTIME  ${tempo} -archdir ${transitdir} -destdir ${transitdir} -dirvarlists $postdir  -working ${workp} > registre_${table}/out_rad_${sim}_${tempo} 2>&1 ||  echo "no_ok=${tempo}" >>$tmp

#done

#wait


erreur=`cat $tmp | grep no_ok | wc -l`


if [ "${erreur}" -ne 0 ]
then
    echo 'erreur dans terme_bilan_radiatif.sh'
    exit 2
fi

# nouveau fichier
:> $tmp

rm -f registre_${table}/out_termerad_${sim}_${an}${mois}.tar*

tar cf registre_${table}/out_termerad_${sim}_${an}$mois.tar registre_${table}/out_rad_${sim}_${an}$mois
gzip registre_${table}/out_termerad_${sim}_${an}$mois.tar

echo termes_bilan_radiatif.sh termine



	tempo=${an}${mois}
	
	
	works=${workdir}/XTRASOL_$tempo
	if [ ! -d ${works} ] ; then
	    mkdir -m 755 -p $works
	fi
	
	
	variables_sol_humidite.sh -exp ${sim}  -IDTIME  ${tempo} -archdir ${transitdir} -destdir ${transitdir} -dirvarlists $postdir -gemclimsetdir $postdir -working ${works}  > registre_${table}/out_solhum_${sim}_${tempo} 2>&1 ||  echo "no_ok=${tempo}" >>$tmp

erreur=`cat $tmp | grep no_ok | wc -l`

if [ "${erreur}" -ne 0 ]
then

    echo 'erreur dans variables_sol_humidite.sh'
    exit 4
fi

rm -f $tmp


if [ ! -f $postdir/${sim}_coeff_conv_eau_couches_sol.nc ]
then
    # prendre le mois de janvier
    cp ${workdir}/XTRASOL_${an}01/${sim}_coeff_conv_eau_couches_sol.nc $postdir
fi

rm -f registre_${table}/out_varsol_${sim}_${an}${mois}.tar*

tar cf registre_${table}/out_varsol_${sim}_${an}${mois}.tar registre_${table}/out_solhum_${sim}_${an}${mois}
gzip registre_${table}/out_varsol_${sim}_${an}${mois}.tar   

echo 'variables_sol_humidite.sh termine'


#for i in 01 02 03 04 05 06 07 08 09 10 11 12
for i in $mois
do
    rm -rf $workdir/XTRASOL_${an}${i}  $workdir/XTRARAD_${an}${i}        


    if [ -s ${workdir}/LOG_POST_PRODUCTION_${an}$i ] ; then
	mv ${workdir}/LOG_POST_PRODUCTION_${an}$i ${postdir}/TOUS_LES_FICHIERS_LOG/LOG_POST_PRODUCTION_${sim}_${an}$i
    fi

    edite_table_post_prod.sh -temps ${an}$i -table $table -extravar 1
done


######################################################################
echo " $jobname" 'se termine normalement'
