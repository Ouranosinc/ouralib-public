#! /bin/bash

# Version beta sans tarfile et pas d'USAGER
# Septembre 2015



######################################################################
# NOM: POST_PROD_ARCHIVAGE.SH
#
# AUTEUR: OURANOS JANVIER 2013 - HELENE COTE
#                                 
# REVISIONS:
#
# Juillet 2015     MG    _st ==> _se pour les series temporelles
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
     -offline "" ""\
     -modlev "" ""\
     -working ",,,," ",,,," \
     -switch_tmpdir "" "" \
     -table ",,,," ",,,," "[nom de la table de gestion ]" \
     -frq "an" "an"  "[ si nous travaillons par mois ou par an]" \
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

#  calendriers supportes: gregorian, standard
#                        noleap, 365_day, 360_day
#  annee: format AAAA
#   mois: format MM
#----------------------------------------------

jobname=`basename $0` ; banner $jobname

#-----------------------------------------------------------------
# on verifie si on utilise le slurm_tmpdir
#-----------------------------------------------------------------
if [[ -n "$switch_tmpdir" ]]; then
    rest="${working#/*/}"
    working="$SLURM_TMPDIR/$rest"
    echo "On utilise SLURM_TMPDIR"
    echo ${working}
fi


#-----------------------------------------------------------------
# on edite la table pour indiquer qu'on debute l'archivage
#-----------------------------------------------------------------


echo 'hostname=' `hostname`


homedir=`pwd`

# temps format YYYYMM

old_temps=$temps
an=`echo $temps | cut -c 1-4`
mois=`echo $temps | cut -c 5-6`

monthslist='01 02 03 04 05 06 07 08 09 10 11 12'
months=${monthslist}

if [ ${frq} = 'mois' ]
then
    months=${mois}
fi

ici=`pwd`

# modif nov. 2023:   archiver les variables par annee
# ce script est active a chaque mois
# nous pouvons faire la liste des series temporelles et verifier que nous
# avons la liste des variables

. configexp.cfg

# eval `grep ^CLIMAT_enddate configexp.cfg`
# echo 'CLIMAT_enddate=' ${CLIMAT_enddate}

mois_fin=`echo ${CLIMAT_enddate} | awk '{print $2}'`
an_fin=`echo ${CLIMAT_enddate} | awk '{print $1}'`

temps_fin="${an_fin}${mois_fin}"

# Si l'annee n'est pas terminer ou nous ne sommes pas a la fin de ls simulation
# il n'y a rien a faire


if ! [ "${mois}" -eq "12" -o "${temps}" -eq "$temps_fin" ]
then

    for i in $mois
    do

	edite_table_post_prod.sh -table $table -temps ${an}$i -arch X
    done

else

    edite_table_post_prod.sh -table $table -temps ${temps} -arch 999

    # SCRATCH est definie sur beluga
    export LSCRATCH=$SCRATCH

    case $working in
	ramdisk)
            WORKING=$RAMDISK/$sim ;;
	scratch)
            WORKING=$LSCRATCH/$sim  ;;
	*)

	    # enlever la ligne		working=$SCRATCH/$sim/$an
	    echo 'nous supposons le repertoire de travail est OK'
            echo 'nous avons working= $working'
            WORKING=$working ;;
    esac

    WORKING=$WORKING/${an}/arch
    mkdir -p $WORKING




    if [ ! -d "$WORKING" ]
    then
	mkdir -p "$WORKING"
    else
	rm -fr "$WORKING"/*
    fi

#    eval `grep ^CLIMAT_enddate configexp.cfg`
#    echo 'CLIMAT_enddate=' ${CLIMAT_enddate}

    mois_fin=`echo ${CLIMAT_enddate} | awk '{print $2}'`
    an_fin=`echo ${CLIMAT_enddate} | awk '{print $1}'`

    temps_fin="${an_fin}${mois_fin}"


    cd ${WORKING}

    #  faire le repertoire ou nous cumulerons les transits
    # le cumul se fera dans transit/annee et au dernier mois, transfert dans Archive

    if [ ! -d "${transitdir}"/${an} ]
    then
	mkdir -p "${transitdir}"/${an}
    fi

    # faire le travail

    montmp=$WORKING/out_arch_$$
    rm -f $montmp
    touch $montmp

    # liste du contenu a preparer

    varlist=`ls -1  ${transitdir}/${temps}/*_se.nc | xargs -n 1 basename | cut -f1 -d_`

    flag=true


    if [ "$flag" = 'true' ]
    then


	        parallel --jobs 7 --max-args=1 "post_prod_archivage.sh -sim $sim -temps ${temps} -file ${transitdir}/${temps}/{.}_*_se.nc -stsources transit -transitdir $transitdir -rep_archivage ${rep_archivage} -working $WORKING -table $table -tchunk $tchunk -lonchunk $lonchunk -latchunk $latchunk -zchunk $zchunk -efface_original ${efface_original} -debug $debug > ${ici}/registre_${table}/out_post_prod_archivage_{}_${sim}_${temps} 2>&1 || echo no_ok={} >>$montmp"  ::: $varlist


    else

       pos=1
       nb_var_tot=`echo $varlist | wc -w`
       nb_job_arch=12

       #test wait    nb_job_arch=$nb_var_tot

       while [ $pos -le ${nb_var_tot} ]
       do
	   pos_fin=`expr $pos + $nb_job_arch - 1`
	   liste_var=`echo $varlist | cut -d' ' -f${pos}-${pos_fin}`

	   for var in ${liste_var}
		      #	for var in ${varlist}
	   do

	       #	    var=`basename $file | cut -d_ -f1`
	       file=${transitdir}/${temps}/${var}_*_se.nc

	       ( post_prod_archivage.sh -sim $sim -temps ${temps} -file ${file} -stsources transit -transitdir $transitdir -rep_archivage ${rep_archivage} -working $WORKING -table $table -tchunk $tchunk -lonchunk $lonchunk -latchunk $latchunk -zchunk $zchunk -efface_original ${efface_original} -debug $debug > ${ici}/registre_${table}/out_post_prod_archivage_${var}_${sim}_${temps} 2>&1 || echo "no_ok=${file}" >>${montmp} ) &


	   done # fin de la boucle sur les fichiers

	wait
	# verification 	wait
	pos=`expr $pos_fin  + 1`
    done

    fi  #  test flag


    erreur=`cat $montmp | wc -l`

    if [ "${erreur}" -ne 0 ]
    then
	echo 'erreur dans para_pp_archivage.sh'
	cat $montmp
	exit 9
    fi

    rm -f $montmp

    cd $homedir

    echo 'preparation ecriture archive'

    if [ ! -d "${rep_archivage}/${sim}" ] ; then

	mkdir -p ${rep_archivage}/${sim}
    fi



    # faire repertoire $temps/  et $temps/stat  sur $ARCHIVE
    mkdir -p ${rep_archivage}/${sim}/stat
    mkdir -p ${rep_archivage}/${sim}/series



    # insertion du chmod pour controler le transfert par autre usager avant verification
#MM    chmod 700 ${rep_archivage}/${sim}/series
#MM    chmod 700 ${rep_archivage}/${sim}/stat

    # deplacement des champs finaux

    # les series sont dans $transitdir/annee



    rsync -aruvl  ${transitdir}/${an}  ${rep_archivage}/${sim}/series/
    chmod 700 ${rep_archivage}/${sim}/series/${an}

    echo 'enleve  ${transitdir}/${an}'
    rm -rf ${transitdir}/${an}


    # plus simple rsync stat puis enlever les series des archives stat

#    rsync -aruvl ${transitdir}/${an}* ${rep_archivage}/${sim}/stat/

    for i in `find $transitdir -maxdepth 1 -name ${an}?? ! -name ${an}00 -type d`
    do
	fn=`basename  $i`
	mkdir -p ${rep_archivage}/${sim}/stat/$fn
	rsync -aruvl $i/*_sm.nc ${rep_archivage}/${sim}/stat/$fn
    done

    for i in `find ${rep_archivage}/${sim}/stat -name *_se.nc`
    do
	echo 'NETTOYAGE, enlever' "$i"
	rm -f $i
    done

    for i in `find ${rep_archivage}/${sim}/stat -name ${an}* -type d`
    do
	chmod 700 $i
    done

    # Ne se fera qu'en decembre ou a la fin de la simultion

    # Section SPS et niveaux_modele

    # copier le contenu du repertoire OFFline et niveaux_modele
    # dans le repertoire ${rep_archivage}/${sim}/${an}

    if [ -n "${offline}" ]
    then
	tmpline1="${transitdir}/Offline/*_${an}??"
	OFFLIN=`echo ${tmpline1}`
	mkdir -p ${rep_archivage}/${sim}/Offline/${an}
	rsync -aruvl $OFFLIN ${rep_archivage}/${sim}/Offline/${an}
    fi



    if [ -n "${modlev}" ]
    then
	tmpline2="${transitdir}/niveaux_modele/${an}??"
	nivmod=`echo ${tmpline2}`
	mkdir -p ${rep_archivage}/${sim}/niveaux_modele/${an}
	rsync -aruvl $nivmod ${rep_archivage}/${sim}/niveaux_modele/${an}
    fi



    cd $ici/registre_${table}
    test -f out_post_prod_archivage_${temps}.tar && rm out_post_prod_archivage_${temps}.tar
    test -f out_post_prod_archivage_${temps}.tar.gz && rm out_post_prod_archivage_${temps}.tar.gz
    tar -cvf out_post_prod_archivage_${temps}.tar out_post_prod_archivage_*${temps} && rm -rf out_post_prod_archivage_*${temps}
    gzip out_post_prod_archivage_${temps}.tar
    
    cd ${homedir}

    for i in $monthslist
    do

	rm -rf ${WORKING}/arch/$sim/${an}${i}*

	edite_table_post_prod.sh -table $table -temps ${an}$i -arch 1
    done

    echo fin

fi

######################################################################
echo " $jobname" 'se termine normalement'
