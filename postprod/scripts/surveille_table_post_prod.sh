#!/bin/sh

# 
# NOM: SURVEILLE_TABLE_POST_PROD.SH
#
# AUTEUR:  OURANOS JANVIER 2013 - HELENE COTE
#
# REVISIONS:
#          Ouranos janvier 2017 M.Giguere  ajustement version 1.4
#          Ouranos octobre 2019 M.Giguere  ajustement Beluga
#
# DESCRIPTION:  script servant a surveiller une table de post-production
#               generee avec le script genere_table_post_prod.sh
#               Selon les indications de la table, le script s'occupe de
#               generer des variables supplementaires, de calculer des statistiques
#               mensuelles et d'archiver dans leur forme definitive les resultats de 
#               la post-production d'une simulation climatique MRCC5.
#               Ces jobs sont faites avec les scripts :
#                   post_prod_var_extra.sh (*** DESACTIVE POUR L'INSTANT ***)
#                   post_prod_stat_mens.sh
#                   post_prod_archivage.sh
#              La table est editee afin de refleter l'evolution des jobs.
#              Les codes de la table sont les suivants:
#                  0   -> tache a faire
#                  1   -> tache terminee
#                  999 -> tache en cours 
#                  X   -> tache desactivee
#
#             Pour une simulation donnee, on permet le demarrage de la chaine
#             diagnostique a chaque ligne de la table ssi
#                1. La table indique que la chaine diagnostique de
#                   la ligne precedente est completee
#              et    
#                2. Les series temporelles a la frequence d'archivage associees
#                   a la ligne a traiter se trouve dans ${transitdir}/${sim}.
#                   Pour ce faire, on s'assure de l'integrite des fichiers en transit
#                   en verifiant que:
#                      a) les fichiers associes a la ligne suivante existent 
#                         dans ${transitdir}/${sim} 
#                      b) si veut traiter la ligne de la table, on verifie
#                         que le nombre de fichiers dans le transit est le meme que
#                         pour la ligne precedente.
#
# CLES DAPPEL :
# 
#          table: (obligatoire) nom de la table de gestion de la post-production
#                 a surveiller
#                 EX: table_postprod_bak
#
#            sim: (obligatoire) Identificateur de la simulation climatique MRCC5
#                 EX: bak
#
#     transitdir: (obligatoire) Nom du repertoire ou sont archives les fichiers a
#                 traiter de la simulation climatique "sim" en format
#                 netCDF, sans eponge et sans halo.
#                 EX: /dmf2/climato/transit
#
#        postdir: (obligatoire) Repertoire ou s'effectue la post-production
#                 EX: /expl5/${USER}/postprod
#
#        machine: Nom du serveur qui execute la chaine de post-production
#                 DEFAUT: medee
#
#          actif: oui ou non selon que l'on veuille reellement lancer les
#                 jobs a faire
#                 DEFAUT: non
# 
#      stsources: transit, local ou multi selon l'origine des fichiers contenant
#                 les series temporelles a traiter. 
#                 DEFAUT: transit
#                 EX1: -stsources transit  lorsque les fichiers proviennent 
#                                          exclusivement du repertoire de transit
#                 EX2: -stsources local    lorsque les fichiers proviennent 
#                                          exclusivement du repertoire local
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#                 EX3: -stsources multi    lorsque les fichiers proviennent 
#                                          a la fois du repertoire de transit et de
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#
#       datahost: nom du serveur d'Ouranos controlant le disque qui contient
#                 ${transitdir}
#                 DEFAUT: hera    (pour le repertoire /dmf2/climato/transit)
#
#   dataserv_usr: nom de l'usager sur le serveur ${datahost}  qui est
#                 proprietaire du repertoire de transit.
#                 DEFAUT: climato (pour le repertoire /dmf2/climato/transit)
#
#         debug:  oui ou non selon que veuille rendre le script bavard (set -x)
#                 DEFAUT: non
#
# efface_original: indique que l'on efface les fichiers originaux apres
#                 l'archivage.
#                 DEFAUT: oui
#
#        tchunk: Parametre selon la dimension temporelle pour le chunking du fichier 
#                en netCDF qui contient la version finale de la serie temporelle a la 
#                frequence d'archivage. Toute modification de ce parametre doit etre 
#                approuvee par Blaise Gauvin St-Denis et Sebastien Biner.
#                DEFAUT: 250   
#
#      lonchunk: Parametre selon la longitude pour le chunking du fichier 
#                en netCDF qui contient la version finale de la serie temporelle a la 
#                frequence d'archivage. Toute modification de ce parametre doit etre 
#                approuvee par Blaise Gauvin St-Denis et Sebastien Biner.
#                DEFAUT: 50   
#
#      latchunk: Parametre selon la latitude pour le chunking du fichier 
#                en netCDF qui contient la version finale de la serie temporelle a la 
#                frequence d'archivage. Toute modification de ce parametre doit etre 
#                approuvee par Blaise Gauvin St-Denis et Sebastien Biner.
#                DEFAUT: 50   
#
#        zchunk: Parametre selon la dimension verticale pour le chunking du fichier 
#                en netCDF qui contient la version finale de la serie temporelle a la 
#                frequence d'archivage. Toute modification de ce parametre doit etre 
#                approuvee par Blaise Gauvin St-Denis et Sebastien Biner.
#                DEFAUT: 1   
#
#       initfile: (obligatoire) Path complet du fichier .profile utilise pour
#                 initialiser l'environnement Korn Shell
#                 EX: ${HOME}/.profile_bak
#
#----------------------------------------------------------------------
eval `cclargs \
    -table ",,,," ",,,," "[nom de la table de gestion a surveiller]" \
    -sim ",,,," ",,,," "[identificateur de la simulation]" \
    -transitdir ",,,," ",,,," "[repertoire transit des archives brutes]" \
    -working "scratch" "scratch" "[ramdisk ou scratch]" \
    -postdir "" "" "[ramdisk ou scratch]" \
    -machine "medee" "medee" "[sur quelle machine on fait les jobs]" \
    -actif "non" "oui" "[????? indique qu'on veut lancer les jobs a faire]" \
    -stsources "multi" "multi" "[multi, local ou transit]" \
    -datahost "localhost" "localhost" "[ dmf, medus ou crios ]" \
    -dataserv_usr "$USER" "$USER" "[ usager du compte sur medus ou crios ex. climato ]" \
    -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
    -efface_original "oui" "oui" "[ menage ]" \
    -tchunk "250" "250" "[ reglage chunking ]" \
    -lonchunk "50" "50" "[ reglage chunking ]" \
    -latchunk "50" "50" "[ reglage chunking ]" \
    -zchunk "1" "1" "[ reglage chunking ]" \
    -rep_archivage ",,,," ",,,," "[ repertoire ou mettre les archives (format netcdf) ]" \
    -initfile ",,,," ",,,," "[fichier d'initialisation]" \
    -dirin  ",,,," ",,,," "[ repertoire contenant les donnees ]" \
    -sauve_serie_rpn  "" "" "[ repertoire ou mettre une copie des series rpn ]" \
    -workdir  ",,,," ",,,," "[ repertoire ou faire les traductions ]" \
    -eponge "1" "1" \
    -globattr "" "" \
    -verifie_job_queue "1" "1" "[ verification que les jobs ne sont pas deja en queue ]" \
    -queue_trad "scalemp" ",,,," "[ nom de la queue pour la traduction entre scalemp, lm2 et lm ]" \
    ++ $*`

#verifie_job_queue=0 # indique qu'on ne verifie pas si la job est deja en queue
set -ae
test $debug = 'oui' && set -x

######################################################################
########## Bloc de definition de fonctions ##########################

# Fonction  mois_suivant
# Defini la date du mois suivant
#   Entree   : date (aaaammjjhh)
#   Sortie   : date du mois suivant (aaaammjjhh)
#   appel    : mois_suivant date

mois_suivant ()
{
  date=$1
  aaaa=`echo $date | cut -c1-4`
  mm=`echo $date | cut -c5-6`
  jjhh=`echo $date | cut -c7-10`

  mm=`echo $mm | awk '{printf "%02d", $1 + 1}'`
  if [ $mm -gt 12 ] ; then
     mm=`echo $mm | awk '{printf "%02d", $1 - 12}'`
     aaaa=`echo $aaaa | awk '{printf "%0004d", $1 + 1}'`
  fi
  echo ${aaaa}${mm}${jjhh}
}

########## Fin du bloc de definition de fonctions ####################
######################################################################
jobname=`basename $0` ; banner $jobname

#------------------------------------------------------------------------------
# on se deplace dans le repertoire ou est la table
#------------------------------------------------------------------------------
rep_table=`dirname $table`
cd ${rep_table}
ici_table=`pwd`
#------------------------------------------------------------------------------
# on verifie que la table a surveiller est bien lisible
#------------------------------------------------------------------------------
if [ ! -r $table ] ; then
#    banner probleme
    echo probleme
    echo $table n\'est pas lisible
    exit 10
fi



if [ $actif = 'oui' ] ; then
   #-------------------------------------------
   # on creer un repertoire registre_$table 
   #-------------------------------------------
   test -d registre_$table || mkdir registre_$table
fi

machine=localhost

#------------------------------------------------------------------------------
# partie qui verifie que les jobs qui roulent sont en accord avec la table 
#------------------------------------------------------------------------------
cherche_probl_table_post_prod.sh -sim ${sim} -table ${table} -machine ${machine}

#------------------------------------------------------------------------------
# Section permettant de trouver la ou les prochaine(s) job(s) a faire
# la liste des jobs a faire est dans un fichier JOB_DIAG_A_FAIRE
#------------------------------------------------------------------------------

fichier_job='JOB_DIAG_A_FAIRE'
test -r $fichier_job && rm $fichier_job
avant_dernier=`tail -2 ${table} | head -1 | awk '{print $1}'`
fin_table=`tail -1 ${table}`

tail --line=+3 $table | awk 'BEGIN { extravar_prec=1 ; statmens_prec=1 ; arch_prec=1 ; trad_en_cours=0} 
   { 
   #------------------------------------------------------
   # on lit les info de la simulation pour chaque ligne
   #------------------------------------------------------
   temps=$1 ; trad=$2 ; extravar=$3 ; statmens=$4 ; arch=$5

   nom_run=sim"_"temps

   print_debug=1

   if (print_debug == 1 ) { print("temps,trad, extravar,statmens,arch,extravar_prec,statmens_prec,arch_prec=",temps,trad,extravar,statmens,arch,extravar_prec,statmens_prec,arch_prec) }

   #----------------------------------------------------------------------
   # peut-on faire la traduction de rpn vers netcdf?
   #----------------------------------------------------------------------

   if (trad == 999) {
          trad_en_cours=1
   }

   if ( trad_en_cours == 0 && trad == 0 && swtrad == 0 ) {
          printf("traduit_sauve.sh -run %s -exp '$sim' -table %s -destination %s -sauve_serie_rpn '${sauve_serie_rpn}' -workdir '$workdir' -dirdata '$dirin'   -eponge '$eponge'   -globattr '$globattr' \n",nom_run,table,transitdir) >> fichier_job
       # indicateur qu''un jobe de traduction est deja lancee
       swtrad=1
       trad_en_cours=1
   }
   #---------------------------------------------------------------------
   # peut-on lancer un genere_var_extra.sh via post_prod_var_extra.sh ?
   #---------------------------------------------------------------------

   if ( extravar_prec == 1 && extravar == 0 && ( statmens_prec == 1 || statmens_prec == "X" ) && trad ==1)  {
       printf("post_prod_var_extra.sh -sim %s -postdir '${ici_table}' -temps %s -table %s -transitdir %s -datahost %s -dataserv_usr %s -workdir '$workdir' -debug %s\n",sim,temps,table,transitdir,datahost,dataserv_usr,debug) >>fichier_job
   }

   #--------------------------------------------
   # peut-on faire les differents statmens ?
   #-------------------------------------------
#   if ( (statmens_prec == 1 || statmens_prec == "X") && statmens == 0 && (trad == 1) && ( extravar == 1 || extravar == "X") && ( arch_prec == 1 || arch_prec == "X") ) {
   if ( (statmens_prec == 1 || statmens_prec == "X") && (statmens == 0) && (trad == 1) && ( extravar == 1 || extravar == "X") ) {
       printf("para_stat_mens.sh -sim %s -table %s -temps %s -stsources %s -working '$working' -transitdir %s -debug %s\n",sim,table,temps,stsources,transitdir,debug) >> fichier_job 
   }

   #---------------------------------------------------
   # peut-on archiver les diag de la run sur le dmf?
   #---------------------------------------------------
   if ( ( extravar == 1 || extravar == "X" ) && ( statmens == 1 || statmens == "X" ) && (arch_prec == 1 || arch_prec == "X" ) && arch == 0 ) {
   printf("para_pp_archivage.sh -sim %s -temps %s -stsources %s -transitdir %s  -rep_archivage  %s -working '$working' -table %s -tchunk %s -lonchunk %s -latchunk %s -zchunk %s -efface_original %s -debug %s\n",sim,temps,stsources,transitdir,rep_archivage,table,tchunk,lonchunk,latchunk,zchunk,efface_original,debug) >> fichier_job
   }

   #----------------------------------------------------
   # on garde des info de la run pour la run suivante
   #----------------------------------------------------

   extravar_prec=extravar
   statmens_prec=statmens
   arch_prec=arch

}' fichier_job=${fichier_job} sim=${sim} postdir=${postdir} table=${table} transitdir=${transitdir} datahost=${datahost} dataserv_usr=${dataserv_usr} stsources=${stsources} tchunk=${tchunk} lonchunk=${lonchunk} latchunk=${latchunk} zchunk=${zchunk} efface_original=${efface_original} debug=${debug} rep_archivage=${rep_archivage}

#----------------------------------------
# on informe des resultats
#-----------------------------------------

echo ----------------------------------------------------------------------

if [  -s $fichier_job ] ; then
   if grep post_prod_var_extra.sh ${fichier_job} > /dev/null ; then
     appel=`grep post_prod_var_extra.sh ${fichier_job}`
     letemps=`echo $appel | awk '{print $7 }'`
     time_format=`echo ${letemps} | wc -c | awk '{print $1-1}'`
     case ${time_format} in
       4) nextime=`echo ${letemps} | awk '{print $1 +1}'` ;;
       6) nextmois=`mois_suivant ${letemps}0000 `
          nextime=`echo ${nextmois} | cut -c1-6` ;;
     esac
     lastime=`echo ${fin_table} | awk '{print $1}'`
#CMIK     trouve_letemps=`ls -d ${transitdir}/${sim}/${letemps} | wc -l`
#CMIK     trouve_nextime=`ls -d ${transitdir}/${sim}/${nextime} | wc -l`
     trouve_letemps=`ls -d ${transitdir}/${letemps} | wc -l`
     trouve_nextime=`ls -d ${transitdir}/${nextime} | wc -l`

     if [ ${letemps} -ne ${lastime} ] ; then
       if [ ${trouve_letemps} -eq 0 -o ${trouve_nextime} -eq 0 ] ; then
#CMIK          echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${sim}/${letemps} 
         echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${letemps} 
         echo "POTENTIELLEMENT INCOMPLET - ON EFFACE "${fichier_job}
         rm ${fichier_job}
         touch `dirname ${rep_table}`/ARCHIVES_EPUISEES_${sim}
       fi

     else
       if [ ${trouve_letemps} -eq 0 ] ; then
#CMIK         echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${sim}/${letemps} 
         echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${letemps} 
         echo "INEXISTANT - ON EFFACE "${fichier_job}
         rm ${fichier_job}
         touch `dirname ${rep_table}`/ARCHIVES_EPUISEES_${sim}
       else
#CMIK         nb_fich_prec=`ls -1 ${transitdir}/${sim}/${avant_dernier}/*_${avant_dernier}_st.nc | wc -l`
#CMIK         nb_fich_=`ls -1 ${transitdir}/${sim}/${letemps}/*_${letemps}_st.nc | wc -l`

         nb_fich_prec=`ls -1 ${transitdir}/${avant_dernier}/*_${avant_dernier}_st.nc | wc -l`
         nb_fich_=`ls -1 ${transitdir}/${letemps}/*_${letemps}_st.nc | wc -l`

         if [ ${nb_fich} -ne ${nb_fich_prec} ] ; then
#CMIK           echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${sim}/${letemps} 
           echo "REPERTOIRE DE SERIES TEMPORELLES " ${transitdir}/${letemps} 
           echo "POTENTIELLEMENT INCOMPLET - ON EFFACE "${fichier_job}
           rm ${fichier_job}
           touch `dirname ${rep_table}`/ARCHIVES_EPUISEES_${sim}
         fi
       fi  
     fi
  fi
else
 lastarchive=`echo ${fin_table} | awk '{ print $4 }'`
 if [ ${lastarchive} -eq 1 ] ; then
  touch `dirname ${rep_table}`/FIN_DES_DIAGS_${sim}
  touch `dirname ${rep_table}`/ARCHIVES_EPUISEES_${sim}
 fi
fi

if [  -s $fichier_job ] ; then
    if [ $actif != 'oui' ] ; then
        #---------------------
	# on dresse liste de job a faire
        #---------------------
	echo JOB A FAIRE
	cat $fichier_job
    fi
else
    echo il n y a pas de job a faire pour l instant
fi
echo ----------------------------------------------------------------------

#-------------------------------------------
# si on est en mode actif on lance les jobs
#-------------------------------------------
if [ $actif = 'oui' ] ; then

   #-------------------------------------------
   # on creer un repertoire registre_$table 
   #-------------------------------------------
   test -d registre_$table || mkdir registre_$table

   #-------------------------------------------
   # on passe a travers la liste des jobs a faire et on les lance
   #-------------------------------------------
   if [ -s $fichier_job ] ; then 

      nombre_de_job=`cat $fichier_job | wc -l `

      compteur=1
      while [ $compteur -le $nombre_de_job ] 
      do
	cat > cmd_sed_tbl <<EOF
${compteur}p
EOF
	job=`cat $fichier_job | sed -n -f cmd_sed_tbl `
	rm cmd_sed_tbl

       #----------------------
	# on va chercher le nom du script
        #----------------------
	nom_script=`echo $job | cut -f1 -d.`

	#----------------------
	# ajustement selon le nom du script
	#----------------------
	code_job=`date +%C%y%m%d_%H%M%S`

	cpu=20
	case "${nom_script}" in
	    traduit_sauve)
#		slurm_extra1="--mem=191000M"
		machine=`hostname` 
		nom_run=`echo $job | awk 'BEGIN {FS="-run"} {printf("%s",$2)}' | awk 'BEGIN {FS="-" } {printf("%s\n",$1)}' | awk '{print $1}' ` 
		dest=$mach_dest 

		cputime=64800 
		;;

	     post_prod_var_extra)

		slurm_extra1="--mem-per-cpu=0M"
  		machine=`hostname`  
                dest=$mach_dest     
                nom_run=`echo $job | awk 'BEGIN {FS="-run"} {printf("%s",$2)}' | awk 'BEGIN {FS="-" } {printf("%s\n",$1)}' | awk '{print $1}' ` 
                cputime=43200
                cat > cmd_$$.py <<EOF
jobname = '$job'
tampon = jobname.split()
nom_sim=tampon[tampon.index('-sim')+1]
temps=tampon[tampon.index('-temps')+1]
print(nom_sim+'_'+temps)
EOF
                nom_run=`python cmd_$$.py` 
                rm cmd_$$.py ;;

	    para_pp_archivage )

		dest=$mach_dest
		cputime=43200
		slurm_extra1="--mem-per-cpu=0M"
#		slurm_extra1="--mem=191000M"
                cat > cmd_$$.py <<EOF
jobname = '$job'
tampon = jobname.split()
nom_sim=tampon[tampon.index('-sim')+1]
temps=tampon[tampon.index('-temps')+1]
print(nom_sim+'_'+temps)
EOF
                nom_run=`python cmd_$$.py`
                rm cmd_$$.py ;;

	    para_stat_mens )
		
#		slurm_extra1="--mem=191000M"
		slurm_extra1="--mem-per-cpu=0M"
		dest=$mach_dest
		cputime=15000
  		machine=`hostname`  
		cat > cmd_$$.py <<EOF
jobname = '$job'
tampon = jobname.split()
nom_sim=tampon[tampon.index('-sim')+1]
temps=tampon[tampon.index('-temps')+1]
print(nom_sim+'_'+temps)
EOF

	        nom_run=`python cmd_$$.py`
		rm cmd_$$.py ;;

	    *)
		exit ;;
	esac	


        queue=beluga

	
	nom_job=${nom_script}_${nom_run}

##	argument_a_ord_soumet=" job_${code_job}.sh -mach ${dest} -t ${cputime} -listing ${HOME}/listings/${dest} -jn N_$nom_job -queue $queue -cpus $cpu -cm $cmemory"
		argument_a_ord_soumet=" job_${code_job}.sh -mach ${dest} -t ${cputime} -listing ${HOME}/listings/${dest} -jn N_$nom_job -queue $queue -cpus $cpu"
	
        #--------------------------------------------------   
	# preparation de la job a lancer en queue
        #--------------------------------------------------   
	date_job=`date +%C%y%m%da%Hh%M`
	echo on lance $nom_script sur $machine, sortie dans registre_$table
	ici=`pwd`

        #--------------------------------------------------   
	# on cree un fichier job_xxx avec xxx correspondant a la date
	# et a l'heure. ce fichier contient la job a lancer. Une fois
	# que la job est finie, le nom du fichier job_xxx est ajoute
	# au fichier .job_a_effacer qui est traite ailleurs
        #--------------------------------------------------   

cat > job_${code_job}.sh <<fin_job
#! /bin/sh 

exec > ${ici}/registre_${table}/out_${nom_script}_${nom_run}_${date_job} 2>&1  ;\\
set -ax ;\\

cd ${ici} ;\\
. ${initfile} ;\\

debug=${debug} ;\\

date ;\\
${job} ;\\
echo \$? ;\\
exitval=\$? ;\\
ls -alF ;\\
echo 'sortie de job=' \$exitval ;\\
echo job_${code_job}.sh >> .job_a_effacer ;\\

fin_job

	chmod 744 job_${code_job}.sh

        #--------------------------------------------------   
	# soumission de la job en queue
        #--------------------------------------------------   

	if [ $verifie_job_queue -eq 1 ] ; then
	    # on verifie si la job est deja en queue
	    # on fait cette verification plusieurs fois car des fois
            # qs ne semble pas fournir l'info correcte (ou assez rapidement?)

	    nb_verif_a_faire=3
	    nb_verif=1

	    while [ "$nb_verif" -le "${nb_verif_a_faire}" ]
	    do

	    #job_deja_en_queue=`qstat -f -u $USER | grep $nom_job | wc -l

		echo $nom_job
		echo "verification # $nb_verif"

		squeue -u $USER -o  "%.j" > ./out_qs_$$

		job_deja_en_queue=`grep ${nom_job} out_qs_$$ | wc -l`

		rm out_qs_$$

		if [ $job_deja_en_queue -eq 0 ] ; then

		    if [ $nb_verif -eq $nb_verif_a_faire ] ; then

			soumet `echo "$argument_a_ord_soumet"`

		    else
			echo "$nom_job ne semble pas en queue mais on verifie encore ..."
		    fi
		else
		    echo "$nom_job est deja en queue ..."
		    rm job_${code_job}.sh
		    break 
		fi
		sleep 1
		nb_verif=`expr ${nb_verif} + 1`
	    done
	else
	    # on soumet la job peu importe
	    soumet `echo "$argument_a_ord_soumet"`
#    	    ord_soumet `echo "$argument_a_ord_soumet"`
	fi
	# on passe a la job suivante ...
	sleep 2
	compteur=`expr ${compteur} + 1`
      done
   fi
fi
 
#--------------------------------------------------   
# on efface le ficher $fichier_job si necessaire
#--------------------------------------------------   
test -f ${fichier_job} && rm ${fichier_job}

#--------------------------------------------------   
# on verifie si un fichier .job_a_effacer est present et non vide. Si
# tel est le cas, on efface les scripts qu'il contient et on efface le
# fichier .job_a_effacer ensuite
#--------------------------------------------------   
if [ -s .job_a_effacer ] ; then
   nb_job_a_effacer=`cat .job_a_effacer | wc -l`
   compteur=1
   while [ "${compteur}" -le "${nb_job_a_effacer}" ] 
   do
     cat > cmd_sed_tbl <<EOF
${compteur}p
EOF
     nom_job=`cat .job_a_effacer | sed -n -f cmd_sed_tbl`
     #rm ${nom_job} cmd_sed_tbl || echo 'pas reussi a effacer  ${nom_job}'
     rm ${nom_job} || echo "pas reussi a effacer ${nom_job}"
     compteur=`expr ${compteur} + 1`
   done
   rm .job_a_effacer
fi

#------------------------------------------------------------------
echo " $jobname" 'se termine normalement'
