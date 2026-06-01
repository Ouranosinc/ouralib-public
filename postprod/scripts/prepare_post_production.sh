#! /bin/sh

set -aex
#
# NOM : PREPARE_POST_PRODUCTION.SH
#
# AUTEURE: OURANOS FEVRIER 2013 - Helene Cote
#
# REVISIONS :
#    OURANOS, JANVIER 2014 - Helene Cote
#                            Nettoyage du code et edition des commentaires
#
# DESCRIPTION : Script qui prepare l'environnement requis pour une chaine
#               de post-production automatisee d'une simulation climatiques
#               MRCC5 executee par un usager du groupe prod sur un serveur
#               local linux d'Ouranos. 
#
#               Taches effecutees (voir les commentaire dans le code pour
#               plus d'informations):
#               - Creation du repertoire de post-production
#               - verification de l'acces aux archives en transit
#               - creation des divers repertoires sur disque et/ou dmf
#                 ou seront archives les series temporelles en niveau de 
#                 pression et les statistiques mensuelles.
#               - Creation de la table_postprod_${sim} pour la gestion
#                 du la chaine de post-production
#               - Creation du repertoire pour le journal du crontab
#               - Gestion des directives d'archivage des series en pression
#                 ou en Galchen si l'une ou l'autre des options est activee
#               - Cree ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh
#               - Execute un surveille_table_post_prod.sh en mode inactif
#                 pour verifier le tout.
#
#              ***********************************************************
#              ATTENTION:
#               1) CE SCRIPT DOIT ABSOLUMENT ETRE EXECUTE SUR LE SERVEUR
#                  CHOISI POUR L'EXECUTION DE LA CHAINE DE POST-PRODUCTION
#              ***********************************************************      
#
# HYPOTHESES: 1) Les fichiers d'archives de la simulation ${sim} contiennent 
#                des series temporelles (annuelles ou mensuelles ) a la frequence 
#                d'archivage en format netCDF ans eponge et sans halo et sont archives
#                dans un repertoire de transit sur dmf ou sur disque.
#
#             2) Le compte ${USER} qui execute ce script ie l'usagaer "post-postproducteur" 
#                doit avoir les persmissions requises sur effecturer des commandes en 
#                rsh et ssh vers tous les serveurs impliques dans la chaine. 
#                Pour plus d'informations, contacter l'administrateur des systemes d'Ouranos.
#
# APPEL : 
#
# CLES D'APPEL :
#            sim: (obligatoire) Identificateur de la simulation climatique MRCC5
#                 EX: bak
#
#       initfile: Path complet du fichier .profile utilise pour
#                 initialiser l'environnement Korn Shell
#                 Valeur de defaut: $HOME/.profile
#                 EX: ${HOME}/.profile_bak
#
#     transitdir: Nom du repertoire ou sont archives les fichiers a
#                 traiter de la simulation climatique "sim" en format
#                 netCDF, sans eponge et sans halo.
#                 DEFAUT: /dmf2/climato/transit
#
#       workdisk: (obligatoire) Disque ou sera cree le repertoire de travail pour
#                 la chaine de post-production
#                 postdir=${workdisk}/${USER}/postprod
#                 EX: /expl5
#
#  surveille_dir: (obligatoire) Repertoire contenant le script 
#                 SURVEILLE_TABLE_POST_PROD_${sim}.sh
#                 EX: ${HOME}/PROD_SURVEILLE_1
#                
#     date_debut: (obligatoire) Date du premier mois de la simulation
#                 dans le format AAAAMM
#                 EX: 197901
#
#       date_fin: (obligatoire) Date du premier mois de la simulation
#                 dans le format AAAAMM
#                 EX: 207012
#
#    def_usagers: (obligatoire) Liste des fichiers definissant les profils 
#                 d'usager separes par ":". Doit minimalement contenir celui de
#                 l'usager post-producteur qui est reponsable de la base de donnees
#                 simulees et des backup sur le robot d'archivage. Les autres usagers sont
#                 des clients ayant fait prealablement des requetes de donnees.
#                 EX1: USAGER_PROD1
#                 EX2: USAGER_PROD1:USAGER_FORET
#
#  fait_extravar: oui ou non pour activer le calcul de variables derivees
#                 a partir de celles presentes dans le transit.
#                 Permet de gerer l'execution du script post_prod_var_extra.sh
#                 ******* Cette option n'est pas utlisee pour l'instant******
#                 DEFAUT: non
#
#      fait_stat: oui ou non pour activer le calcul des diverses 
#                 statistiques mensuelles.
#                 Permet de gerer l'execution du script post_prod_stat_mens.sh
#                 DEFAUT: oui
#
#      fait_arch: oui ou non pour activer l'archivage des fichiers
#                 netCDF issus de la chaine de post-production.
#                 Permet de gerer l'execution du script post_prod_archivage.sh
#                 DEFAUT: oui
#     
#      time_incr: (obligatoire) an ou mois selon la granularite des fichiers netCDF
#                 de le repertoire de transit.
# 
#       datahost: nom du serveur d'Ouranos controlant le disque qui contient
#                 ${transitdir}
#                 DEFAUT: hera    (pour le repertoire /dmf2/climato/transit)
#
#   dataserv_usr: nom de l'usager sur le serveur ${datahost}  qui est
#                 proprietaire du repertoire de transit.
#                 DEFAUT: climato (pour le repertoire /dmf2/climato/transit)
#
#      stsources: transit, local ou multi selon l'origine des fichiers contenant
#                 les series temporelles a traiter. 
#                 DEFAUT: transit
#                 EX1: -stsources transit  lorsque les fichiers proviennent 
#                                          exclusivement du repertoire de transit
#                                          (ce qui implique fait_extravar=non).
#
#                 EX2: -stsources local    lorsque les fichiers proviennent 
#                                          exclusivement du repertoire local
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#                                          (ce qui implique fait_extravar=oui ).
#                 EX3: -stsources multi    lorsque les fichiers proviennent 
#                                          a la fois du repertoire de transit et de
#                                          ${postdir}/${sim}/${temps}_WORK/EXTRA_VAR
#                                          (ce qui implique fait_extravar=oui ).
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
#
#--------------------------------------------------------------------
jobname=` basename $0` 
banner $jobname debute
#--------------------------------------------------------------------
set +e
eval ` cclargs \
       -sim ",,,," ",,,," \
       -initfile "$HOME/.profile" "$HOME/.profile" \
       -transitdir "/dmf2/climato/transit" "/dmf1/climato/transit" \
       -workdisk ",,,," ",,,," \
       -surveille_dir ",,,," ",,,," \
       -date_debut ",,,," ",,,," \
       -date_fin ",,,," ",,,," \
       -def_usagers ",,,," ",,,," \
       -fait_extravar "non" "non" \
       -fait_stat "oui" "oui" \
       -fait_arch "oui" "oui" \
       -time_incr "an" "an" \
       -datahost "hera" "hera" \
       -dataserv_usr "climato" "climato" \
       -stsources "transit" "transit" \
       -tchunk "250" "250" \
       -lonchunk "50" "50" \
       -latchunk "50" "50" \
       -zchunk "1" "1" \
       ++ $*`
set -e

ici=`pwd`
biguser=`echo ${USER} | tr '[a-z]' '[A-Z]'`

#------------------------------------------------
# Effacer les fichiers CONSERVATION_FICHIERS_ST
# resultant d'une execution prealable du script
#--------------------------------------------------
touch ${ici}/CONSERVATION_FICHIERS_ST ; rm -rf ${ici}/CONSERVATION_FICHIERS_ST
  
#-----------------------------------------
# Verifier qu on est bien sur medee ou jason
#-----------------------------------------
LE_HOST=`echo $HOST | cut -d'.' -f1`
if [ "$LE_HOST" = medee -o "$LE_HOST" = jason ] ; then
  :
else
   echo 'PROBLEME CAR PAS PARTI' $jobname 'SUR MEDEE OU JASON'
   echo ' MAIS SUR ' $LE_HOST
   echo 'ARRET DU SCRIPT ' $jobname 
   exit 10
fi

#--------------------------------------------
# Verifier la presence du $initfile
#--------------------------------------------
if [ ! -r ${initfile} ] ; then
   echo 'PROBLEME CAR FICHIER initfile=' $initfile 'EST INTROUVABLE '
   echo 'ARRET DU SCRIPT ' $jobname 
   exit 20
fi
. ${initfile}

#-----------------------------------------------
#  model_serv : Gabarit du script de surveillance de
#               la postproduction
#  postdir: Repertoire dans lequel sera effectuee la
#           post-production de la simulation
#--------------------------------------------------
model_surv=${OURALIB}/DEV/SURVEILLE_TABLE_POST_PROD.modele

#--------------------------------------------
# Verifier l'existance de ${surveille_dir}
# et l'existance prealable de  
# ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh
#--------------------------------------------
if [ ! -d ${surveille_dir} ] ; then
  mkdir -m 770 -p ${surveille_dir} 
else
  if [ -s ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh ] ; then
    echo " IL EXISTE DEJA UN SCRIPT "
    echo ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh
    echo  " SVP MODIFIER LA CLE surveille_dir "
    echo " ARRET DE " ${jobname}
    exit 30
  fi
fi

#----------------------------------------------
# Validation du nom du disque de travail
#--------------------------------------------
 if [ ! -d ${workdisk} ] ; then
  echo "DISQUE INVISIBLE DE "$LE_HOST
  exit 40
 fi

#--------------------------------------------
# Definition de postdir/${sim} ie le repertoire d'ou
# sera effectuee la post-production de la 
# simulation 
#----------------------------------------------
postdir=${workdisk}/${USER}/postprod
if [ -d ${postdir}/${sim} ] ; then
  echo " IL EXISTE DEJA UN REPERTOIRE "
  echo ${postdir}/${sim}
  echo " SVP CHOISIR UN AUTRE REPERTOIRE POUR WORKDISK "
  echo " ARRET DE " ${jobname}
  exit 50
else
  mkdir -m 755 -p ${postdir}/${sim}
fi

#---------------------------------------------------
# repertoire pour les output de la chaine de 
# post-production ie les journaux du crontab
#---------------------------------------------------
journaldir=${postdir}/journaux

if [ ! -d ${journaldir} ] ; then
  mkdir -m 755 -p ${journaldir}
fi

#*************************************************************
# Verification de la presence des archives a traiter
# de la simulation
#*************************************************************
if [ ! -d ${transitdir}/${sim} ] ; then
  echo " ARCHIVES DE LA SIMULATION A TRAITER NE SONT PAS DANS "
  echo ${transitdir}/${sim}
  echo " ARRET DE " ${jobname}
  exit 60
fi

#*************************************************************
# Verification de la compatibilite entre les cles
# -fait_extravar et -stsources.
# Si le calcul de variables supplementaires est descative, 
# alors stsources ne peut pas prendre la valeur multi
#*************************************************************
if [ "${fait_extravar}" = "non" -a "${stsources}" = "multi" ] ; then
   echo "LES CLES FAIT_EXTRAVAR ET STSOURCES SONT INCOMPATIBLES"
   echo "ARRET DU SCRIPT "${jobname}
   exit 61
fi

#*************************************************************
# Analyse de la description de chaque usagers
#     - gestion des repertoires pour l'archivage
#     - archivage de series en niveaux de pression
#     - archivage des statistiques mensuelles
#*************************************************************
robo_outserver=${datahost}
liste_usagers=`echo ${def_usagers} | sed "s/:/ /g"`
mon_user=`id -u ${USER}`
mon_group=`id -g ${USER} `

for userfile in ${liste_usagers} ; do
 . ${userfile}
 cp ${userfile} ${postdir}/${sim}

 for typ in st sm ; do
   eval sauve=\$sauve_${typ}
   eval outserver=\$${typ}_outserver
   eval repertoire=\$${typ}dir
   servnogb=`echo ${outserver} | sed "s/_gb//g"`

   case ${typ} in
     st ) subdir=series ;;
     sm ) subdir=statmens ;;
   esac

   if [ ${sauve} = 'oui' ] ; then
     if [ ${repertoire} != non ] ; then
       trouve=0
       case ${outserver} in 
         ${LE_HOST} | hera ) test -d ${repertoire} && trouve=1 ;;
                         * ) trouve=`rsh ${USER}@${servnogb} "ls ${repertoire} | wc -w " 2>/dev/null` ;;   
       esac
       
       if [ ${trouve} -eq 1 ] ; then
         #--------------------------------
         # Verification des permissions
         #-------------------------------
         case ${outserver} in 
           ${LE_HOST} | hera ) perm=`stat --format=%a ${repertoire} `
                               rep_user=`stat --format=%u ${repertoire} `
                               rep_group=`stat --format=%g ${repertoire} `;;
                           * ) perm=`ssh ${USER}@${servnogb} "stat --format=%a ${repertoire}"`
                               rep_user=`ssh ${USER}@${servnogb} "stat --format=%u ${repertoire}"`
                               rep_group=`ssh ${USER}@${servnogb} "stat --format=%g ${repertoire}"` ;;
         esac

         perm1=`echo ${perm} | cut -c1`
         perm2=`echo ${perm} | cut -c2`
         perm3=`echo ${perm} | cut -c3`

         if [ ${mon_user} -eq ${rep_user} ] ; then
           case ${perm1} in 
             7 ) : ;;
             * )  if [ ${outserver} = ${LE_HOST} ] ; then
                    chmod u+w
                  else
                    ssh ${USER}@$servnogb} "chmod u+w"
                  fi ;;
           esac

         elif [ ${mon_group} -eq ${rep_group} ] ; then
           case ${perm2} in
             7 ) : ;;
             * ) echo "ARCHIVAGE IMPOSSIBLE DANS LE REPERTORIE "${repertoire}/${sim}
                 echo " FAIRE CHANGER LES PERMISSIONS PAR LE PROPRIETAIRE "
                 echo " DU REPERTOIRE. ATTENTION ARRET DU SCRIPT "${jobname}
                 exit 70 ;;
           esac
         else
           case ${perm3} in
             7 ) : ;;
             * ) echo "ARCHIVAGE IMPOSSIBLE DANS LE REPERTORIE "${repertoire}
                 echo " FAIRE CHANGER LES PERMISSIONS PAR LE PROPRIETAIRE "
                 echo " DU REPERTOIRE. ATTENTION ARRET DU SCRIPT "${jobname}
                 exit 71 ;;
           esac
         fi
       fi # fin du test sur trouve 
         #----------------------------------
         # Le repertoire est defini mais il n'existe pas  
         #----------------------------------
       case ${outserver} in
           ${LE_HOST} ) mkdir -m 755 -p ${repertoire}/${sim}/${subdir} ;;
                    * ) rsh ${servnogb} " mkdir -m 755 -p ${repertoire}/${sim}/${subdir}" ;;
       esac

     else
        echo "LA VARIABLE " ${typ}dir " DEVRAIT ETRE DEFINIE"
        echo "DANS LE FICHIER " ${userfile}
        echo "ARRET DU SCRIPT " ${jobname}
        exit 80
     fi #Fin du test de definition de ${repertoire}   
   fi # fin du test sur ${sauve}
 done # fin de la boucle sur les type de fichiers st,sm

 #------------------------------------------------
 # Gestion de l'archivage des backup sur DMF par 
 # l'usager post-producteur
 #------------------------------------------------
 if [ ${userfile} = USAGER_${biguser} ] ; then
   if [ -n "${robodir}" -a ${robodir} != non ] ; then
     robo_perm=`stat --format=%a ${repertoire} `
     robo_rep_user=`stat --format=%u ${repertoire} `
     robo_rep_group=`stat --format=%g ${repertoire} `

     roboperm1=`echo ${robo_perm} | cut -c1`
     roboperm2=`echo ${robo_perm} | cut -c2`
     roboperm3=`echo ${robo_perm} | cut -c3`

     if [ ${mon_user} -eq ${robo_rep_user} ] ; then
       case ${roboperm1} in 
         7 ) : ;;
         * ) rsh hera "chmod u+w" ;;
       esac
     elif [ ${mon_group} -eq ${robo_rep_group} ] ; then
       case ${roboperm2} in
         7 ) : ;;
         * ) echo "ARCHIVAGE IMPOSSIBLE DANS LE REPERTOIRE "${robodir}/${sim}
             echo " FAIRE CHANGER LES PERMISSIONS PAR LE PROPRIETAIRE "
             echo " DU REPERTOIRE. ATTENTION ARRET DU SCRIPT "${jobname}
             exit 90 ;;
       esac
     else
       case ${roboperm3} in
         7 ) : ;;
         * ) echo "ARCHIVAGE IMPOSSIBLE DANS LE REPERTOIRE "${robodir}
             echo " FAIRE CHANGER LES PERMISSIONS PAR LE PROPRIETAIRE "
             echo " DU REPERTOIRE. ATTENTION ARRET DU SCRIPT "${jobname}
             exit 91 ;;
       esac
     fi     

     if [ ! -d ${robodir}/${sim} ] ; then
       rsh hera "mkdir -m 755 -p ${robodir}/${sim} "       
     fi 
   else
     echo "LA VARIABLE robodir DOIT ETRE DEFINIE CAR"
     echo "L'USAGER " ${USER} " EST LE POST_PRODUCTEUR "
     echo "ET DOIT PAR CONSEQUENT EFFECTUER LES BACKUPS SUR DMF"
     echo "ARRET DU SCRIPT " ${jobname}
     exit 100

   fi #Fin de test de definition de robodir 
 fi # Fin du test usager post-producteur

 #--------------------------------------------
 # Rassembler en un seul fichier les listes de series 
 # temporelles a conserver pour chaque usager
 #--------------------------------------------
 if [ -n "${series_temporelles}" -a ${series_temporelles} != non ] ; then
   cat ${series_temporelles} | tail --line=+2 >> ${ici}/CONSERVATION_FICHIERS_ST
 fi  

done # fin de la boucle sur liste_usagers

if [ -s ${ici}/CONSERVATION_FICHIERS_ST ] ; then
  cp ${ici}/CONSERVATION_FICHIERS_ST ${postdir}/${sim}
else
  echo "PAS DE SERIES TEMPORELLES SUR NIVEAUX DE PRESSION ARCHIVEES "
fi 

#****************************************************
# On genere le script SURVEILLE_TABLE_POST_PROD_${sim}.sh
# a partir d'un modele standard
#****************************************************
cat ${model_surv} |
    sed "/^initfile=/ s?initfile=.*?initfile=${initfile}?g" |
    sed "/^sim=/ s?sim=.*?sim=${sim}?g" |
    sed "/^mon_prod=/ s?mon_prod=.*?mon_prod=${USER}?g" |
    sed "/^la_machine=/ s?la_machine=.*?la_machine=${LE_HOST}?g" |
    sed "/^workdisk=/ s?workdisk=.*?workdisk=${workdisk}?g" |
    sed "/^le_transit=/ s?le_transit=.*?le_transit=${transitdir}?g" |
    sed "/^stsources=/ s?stsources=.*?stsources=${stsources}?g" |
    sed "/^tchunk=/ s?tchunk=.*?tchunk=${tchunk}?g" |
    sed "/^lonchunk=/ s?lonchunk=.*?lonchunk=${lonchunk}?g" |
    sed "/^latchunk=/ s?latchunk=.*?latchunk=${latchunk}?g" |
    sed "/^zchunk=/ s?zchunk=.*?zchunk=${zchunk}?g" |
    sed "/^datahost=/ s?datahost=.*?datahost=${datahost}?g" |
    sed "/^dataserv_usr=/ s?dataserv_usr=.*?dataserv_usr=${dataserv_usr}?g" \
> ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh

chmod u+x ${surveille_dir}/SURVEILLE_TABLE_POST_PROD_${sim}.sh


#******************************************************
# On genere la table et on surveille en mode test (inactif)
#******************************************************

if [ -s ${postdir}/${sim}/table_postprod_${sim} ] ; then
  lignes=`wc -l ${postdir}/${sim}/table_postprod_${sim} | awk '{ print $1 }'`
  case ${lignes} in
    1 ) mv ${postdir}/${sim}/table_postprod_${sim} ${postdir}/${sim}/scrap_table_postdir_${sim} ;;
    * ) echo 'ARRET: LA TABLE EXISTE DEJA '
        exit 33 ;;
  esac
fi
cd ${postdir}/${sim}

${OURALIB}/scripts/genere_table_post_prod.sh \
-nom_run ${sim} \
-time_incr ${time_incr} \
-fait_extravar ${fait_extravar} \
-fait_stat ${fait_stat} \
-fait_arch ${fait_arch} \
-date_ini ${date_debut}0100 \
-date_fin ${date_fin}0100 \
-debug ${debug}

${OURALIB}/scripts/surveille_table_post_prod.sh \
-sim ${sim} \
-table table_postprod_${sim} \
-actif non \
-efface_original oui \
-initfile ${initfile} \
-machine ${LE_HOST} \
-postdir ${postdir} \
-transitdir ${transitdir} \
-tchunk ${tchunk} \
-lonchunk ${lonchunk} \
-latchunk ${latchunk} \
-zchunk ${zchunk} \
-stsources ${stsources} \
-datahost ${datahost} \
-dataserv_usr ${dataserv_usr} \
-debug oui

if [ -s ${postdir}/${sim}/scrap_table_postprod_${sim} ] ; then
  rm ${postdir}/${sim}/scrap_table_postprod_${sim}
fi

#--------------------------------------------------------------------
echo $jobname se termine normalement
