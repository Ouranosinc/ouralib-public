#! /bin/sh

# Michel Giguere                     Novembre 2014


######################################################################
#

# DESCRIPTION:
# 
#
# la table est editee afin de refleter l'evolution des jobs. les codes
# de la table sont les suivants:
#
# 0   -> tache a faire
# 1   -> tache terminee
# 999 -> tache en cour 
# X   -> tache pas a faire
# 
######################################################################
#
# CLEFS :
# 
# table : nom de la table a surveiller
#
# rep_archivage : repertoire ou archiver les resultats du modele
# efface_original : indique qu'on efface les fichier originaux apres l'archivage
# machine : machine sur laquelle les jobs sont faites
# actif : indique qu'on veut que le script lance les jobs a faire. Par defaut il ne
#         fait que nous en aviser
# debug : rend le script bavard (set -x)
# initfile Fichier servant a initialiser sur $machine
# nb_mois_lance : nombre de mois d'avance des lance_pilomrc sur la run qui roule
#biner<<<
# qsub : indique qu'on utilise qsub pour lancer les job
#biner>>>

eval `cclargs_lite -D '' \
    -table ",,,," ",,,," "[nom de la table de gestion a surveiller]" \
    -rep_config ",,,," ",,,," "[repertoire ou sont les fichiers de configuration]" \
    -rep_archivage ",,,," ",,,," "[ repertoire ou mettre les archives (format netcdf) ]" \
    -rep_medus  ",,,," ",,,," "[ repertoire ou mettre les archives en transit sur medus(format netcdf) ]" \
    -sauve_serie_rpn  "" "" "[ repertoire ou mettre une copie des series rpn ]" \
    -workdir  ",,,," ",,,," "[ repertoire ou faire les traductions ]" \
    -dirin  ",,,," ",,,," "[ repertoire contenant les donnees ]" \
    -resultats  ",,,," ",,,," "[ repertoire ou sont les resultats sur guillimin ]" \
    -actif "non" "oui" "[indique qu'on veut lancer les jobs a faire]" \
    -timing "non" "oui" "[si = oui, on va editer la table de timing]" \
    -web "0" "1" "[indique qu'on veut generer une page web]" \
    -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
    -initfile "$HOME/.profile"  "$HOME/.profile"  "[fichier pour initialisation]" \
    -nb_mois_lance "1" "1" "[nb de mois d'avance des lance sur la run qui roule]" \
    -rst "12" "12" "[definir les mois des fichiers restarts a conserver 01, 02... 12 ou encore all]" \
    -qsub "non" "oui" "[si = oui, indique qu'on a utlise qsub pour lancer le jobs]" \
    -eponge "1" "1" \
    -globattr "" "" \
    ++ $*`

######################################################################

debug='oui'

set -ae
test $debug = 'oui' && set -x

######################################################################
# definition de fonctions


######################################################################
#------------------------------------------------------------------------------
jobname=`basename $0` ; echo $jobname
#------------------------------------------------------------------------------


#NONinitialisation

#NONecho initfile=$initfile
#NON. ${initfile}

# on verifie que la table a surveiller est bien lisible

if [ ! -r $table ] ; then
    echo probleme
    echo $table n\'est pas lisible
    exit 10
fi

##########
# partie qui verifie que les jobs qui roulent sont en accord avec la table 


##  cherche_probleme_table.sh -table $table -rep_config ${rep_config} -debug ${debug} -qsub ${qsub}


#Determinons quel machine fait quoi!

mlance=`cat $table | grep MACHINE | awk '{ print $2}'`
mroule=`cat $table | grep MACHINE | awk '{ print $3}'`
march=`cat $table  | grep MACHINE | awk '{ print $4}'`


##########
# partie pour trouver la ou les prochaine(s) job(s) a faire
# la liste des jobs a faire est dans un fichier JOB_A_FAIRE

fichier_job='JOB_A_FAIRE'
test -r $fichier_job && rm $fichier_job

tail  --line=+4 $table | awk 'BEGIN { roule_prec=1 ; xfert_prec=1 ; swtrad=0 } 
   {

# avance variables pour les lance_pilomrc
# increment de mois_avance_depuis_roule si passe la run qui roule

   if (mois_avance_depuis_roule >= 0 ) { mois_avance_depuis_roule+=1}

   #
   # on lit les info de la run pour chaque ligne
   #

   nom_run=$1 ; lance=$2 ; roule=$3 ; arch=$4 ; xfert=$5 ; trad=$6

   # 

   print_debug=0

   if (print_debug == 1 ) { print("nom_run,lance,roule,arch,xfert,trad,roule_prec=",nom_run,lance,roule,arch,xfert,trad,roule_prec) }

   #
   # peut-on faire un lance_pilomrc ?
   #

   # avance variables pour les lance_pilomrc
   
   if ( ( roule_prec != 0  || \
        ( mois_avance_depuis_roule > 1 && mois_avance_depuis_roule <= nb_mois_lance  )) \
        && lance == 0 ) {
#
#       verifie entry!!

       printf ("surveille_mrcc5.sh -run %s -table %s -phase entry  -rep_config %s -debug %s -timing %s \n",nom_run,table,rep_config,debug,timing) >> fichier_job


   }

#  avance variables pour les lance_pilomrc
#
#  viens-t-on de passer la run qui roule
#
  if ( roule !=0  ) { mois_avance_depuis_roule=0 }

   #
   # peut-on partir une tranche de la run?
   #
   if ( lance == 1 && roule == 0 ) {

    # verifie model! 

#       printf ("verifier modele \n") >> fichier_job

       printf ("surveille_mrcc5.sh -run %s -table %s -phase model  -rep_config %s -debug %s -timing %s \n",nom_run,table,rep_config,debug,timing) >> fichier_job


   }

   #
   # peut-on archiver la run sur le dmf?
   #

   if ( roule == 1 && arch == 0 ) {


   #choix machine
   # Dans la variable CLIMAT_archdir du fichier configexp.dot.cfg
   

       printf ("verifie_fin_mrcc5.sh -run %s -table %s  -rep_config . -machine %s -debug %s -timing %s \n",nom_run,table,mroule,debug,timing) >> fichier_job


   }

   #
   # peut-on faire le transfert?
   # 

   if ( xfert_prec == 1 && arch == 1 && xfert == 0 )  {
          printf("gui2our -run %s -cible %s:'$resultats' -destination '$dirin' -transit medus -table %s -recup '$recup' \n",nom_run,march,table) >> fichier_job

#
   }

   #
   # peut-on faire la traduction de rpn vers netcdf?
   # 

   if ( xfert == 1 && trad == 0 && swtrad == 0 ) {

          printf("traduit_sauve.sh -run %s -exp '$exp' -table %s -destination %s -sauve_serie_rpn '${sauve_serie_rpn}' -workdir '$workdir' -dirdata '$dirin'   -eponge '$eponge'   -globattr '$globattr' \n",nom_run,table,rep_archivage) >> fichier_job
          swtrad=1

#
   }

   #
   # on garde des info de la run pour la run suivantea
   #
#   # un seul traduit a la fois

   if ( trad == 999 && swtrad == 0 ) { swtrad=1 } 

   if (xfert != 0 ) { xfert_prec=1 } else { xfert_prec=0 }

   if (roule != 0 ) { roule_prec=1 } else { roule_prec=0 }

}' fichier_job=$fichier_job debug=$debug rep_config=$rep_config rep_archivage=$rep_archivage rst=$rst table=$table efface_original=$efface_original debug=$debug mroule=$mroule march=$march timing=$timing nb_mois_lance=$nb_mois_lance 


# on informe des resultats

echo ----------------------------------------------------------------------
if [  -s $fichier_job ] ; then
   if [ $actif != 'oui' ] ; then
   # on dresse liste de job a faire
      echo JOB A FAIRE
      cat $fichier_job
   fi
else
   echo il n y a pas de job a faire pour l instant
fi
echo ----------------------------------------------------------------------



# si on est en mode actif on lance les jobs

if [ $actif = 'oui' ] ; then
    
   # on creer un repertoire registre_$table 
    
    test -d registre_$table || mkdir registre_$table
    
   # on passe a travers la liste des jobs a faire et on les lance
    
    if [ -s $fichier_job ] ; then 
	nombre_de_job=`cat $fichier_job | wc -l `
	compteur=1
	
	while [ $compteur -le $nombre_de_job ] 
	do
	    cat > cmd_sed_tbl_1_$$ <<EOF
${compteur}p
EOF
	    job=`cat $fichier_job | sed -n -f cmd_sed_tbl_1_$$ `
	    rm cmd_sed_tbl_1_$$
	    
	# on va chercher le nom du script
	    
	    
	    nom_script=`echo $job | awk '{ print $1 }'| cut -f1 -d.`
	    
	# on va chercher le nom de la run
	    
	    nom_run=`echo $job | awk 'BEGIN {FS="-run"} {printf("%s",$2)}' | awk 'BEGIN {FS="-" } {printf("%s\n",$1)}' | awk '{print $1}' `
	    
	    date_job=`date +%C%y%m%da%Hh%M`
	    
	    ici=`pwd`
	    
	    if [ "$HOST" = 'medee.ouranos.ca' ]
            then
		MACH=medee     
		ici=`echo $ici | sed "s/home/$MACH/g"`
	    fi
	  
	# on cree un fichier job_xxx avec xxx correspondant a la date
	# et a l'heure. ce fichier contient la job a lancer. Une fois
	# que la job est finie, le nom du fichier job_xxx est ajoute
	# au fichier .job_a_effacer qui est traitee ailleurs
	  
	    code_job=`date +%C%y%m%d_%H%M%S`
	    
#       sur quelle machine fait-on le travail?
	    
	    to_do=` echo $job | awk '{ print $1 }'`
	    
	    rmtmachine=''
	    machine=''          
	    case ${to_do} in 
		
		surveille_mrcc5.sh)    machine=`hostname`  ;;
		verifie_fin_mrcc5.sh) rmtmachine=$mroule ; machine=`hostname` ;;
		gui2our)  machine=`hostname` ;
                    initfile=${initfile} ;
                    ici=${rep_config}  ;;
		traduit_sauve.sh) externe=$mroule ;
		    machine=`hostname` ;
                    initfile=${initfile} ;;
		*)   machine=`hostname` ;   echo '???' ;;
	    esac
	    
	    
	    
              # On verifie si il y a deja des jobs en attente dans la queue at. Si
              # tel est le cas on ne lance pas les jobs.
	    
            sleep 5
	    job_en_attente=`ssh $machine "at -l | wc -l"`
	    
            if [ $job_en_attente -gt 10 ] ; then
		echo --------------------------------------------------------------
		echo ATTENTION
		echo --------------------------------------------------------------
		echo 
		echo il y a deja $job_en_attente jobs en attente dans la queue at
		echo ca peut inidiquer un probleme
		echo on n envoit pas les jobs sur $machine
		echo
		echo --------------------------------------------------------------
		
                  # on essaie la prochaine
		
		compteur=`expr ${compteur} + 1`
		
	    else
		
                  # on envoie!
		
		echo on lance $nom_script sur $machine, sortie dans registre_$table
		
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
		if [ "$ici" = `pwd` ]
		then
		    :
		else
		    scp  job_${code_job}.sh $machine:$ici
		fi
		
#GUI		ssh $machine " cd $ici ; at -f job_${code_job}.sh now "

		dest=guillimin
		cputime=86400
		cpu=12   # je veux de la memoire
		export SOUMET_EXTRAS="-q lm2"
		soumet job_${code_job}.sh  -mach ${dest}  -t ${cputime}  -c $cpu\
		       -listing ${HOME}/listings/${dest} -jn soumet_${nom_run}_${to_do}
		

		compteur=`expr ${compteur} + 1`
	    fi
	    
	done
    fi
fi

# on efface le ficher $fichier_job si necessaire

test -f ${fichier_job} && rm ${fichier_job}

# on verifie si un fichier .job_a_effacer est present et non vide. Si
# tel est le cas, on efface les scripts qu'il contient et on efface le
# fichier .job_a_effacer ensuite

if [ -s .job_a_effacer ] ; then
   nb_job_a_effacer=`cat .job_a_effacer | wc -l`
   compteur=1
   while [ "${compteur}" -le "${nb_job_a_effacer}" ] 
   do
     cat > cmd_sed_tbl_$$ <<EOF
${compteur}p
EOF
     nom_job=`cat .job_a_effacer | sed -n -f cmd_sed_tbl_$$`
     rm ${nom_job} cmd_sed_tbl_$$
     compteur=`expr ${compteur} + 1`
   done
   rm .job_a_effacer
fi

  
#page web
# on appelle le programme python permettant de generer une page web refletant l'evolution de la table


if [ "$HOST" = "rhea" ] 
then
   PYTHON=/rhea/biner/bin/python
   filepython=/rhea/climato/CODE/python/affiche_table_html.py
else
   PYTHON=python   
   filepython=$OURALIB/python/affiche_table_html.py
fi


if [ "$web" -eq 1 ] ; then
   echo "option web demandee"
   echo "le fichier ${table}.html sera cree"

  
   ${PYTHON} $filepython --table=$table --rep_parametres=$rep_config


fi




######################################################################
echo " $jobname" 'termine normalement'


