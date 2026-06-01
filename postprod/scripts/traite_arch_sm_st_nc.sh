#! /bin/sh

# NOM: TRAITE_ARCH_SM_ST_NC.SH
#
# AUTEUR: OURANOS, MARS 2013 - Helene Cote
#
# REVISIONS
#
# DESCRIPTION: Ce script place dans une arborescence les fichiers netCDF 
#              contenant les statistiques mensuelles (sm) et les 
#              series temporelles a la frequence d'archivage (st)
#              d'une simulation MRCC5. Ce traitement peut etre effectue
#              meme si la chaine de post-production n'est pas terminee.
#
#              A noter que les series temporelles (*_st.nc) a la frequence
#              d'archivage sont toujours archivees de facon mensuelle
#              tandis que les resultats des statistiques mensuelles
#              (*_sm.nc) peuvent l'etre de de facon mensuelle ou annuelle
#              selon la valeur de time_incr.
#
#              Le traitement des tarfiles est gere a partir des fichiers
#                ${traitedir}/${sim}_st_liste_dates
#                ${traitedir}/${sim}_sm_liste_dates
#
#              Lorsque que les listes de fichiers a traitees sont epuisees,
#              le statut de l'arborescence passe de "en traitement" a
#              "integral" comme le refletent les fichiers vides suivants
#               ${smdir}/${sim}/.BD_EN_TRAITEMENT
#               ${stdir}/${sim}/.BD_EN_TRAITEMENT
#               ${smdir}/${sim}/.BD_INTEGRALE
#               ${stdir}/${sim}/.BD_INTEGRALE
#
#
# HYPOTHESES: ************* IMPORTANT ****************************
#             Le compte du ${USER} qui effectue ce traitement doit
#             avoir ete prealablement regle pour lancer au besoin 
#             des commandes "rsh" a partir de ${HOST} ie le serveur
#             sur lequel est execute ce script vers les serveurs 
#             ${smhost} et ${sthost} qui hebergent les donnees.
#             Contactez Mourad Labassi pour avoir de l'aide a ce sujet.   
#
# APPEL:
#
#          sim: Code de 3 lettres identifiant la simulation
#
#        smdir: Repertoire ou se trouve l'arborescence ${sim}/statmens 
#               dans laquelle sont archives les tarfiles contenant les 
#               statistiques mensuelles.
#               EX: -smdir /expl5/climato/ARCH2 
#
#       smhost: Serveur qui controle le disque ou se trouve ${smdir}
#               EX: -smhost medee
#
#        stdir: Repertoire ou se trouve l'arborescence ${sim}/series 
#               dans laquelle sont archives les tarfiles contenant les 
#               series temporelles a la frequence d'archivage.
#               EX: -stdir /dmf2/climato/arch
# 
#       sthost: Serveur qui controle le disque ou se trouve ${stdir}
#               EX: -sthost hera
#
#     date_ini: Date de debut de la simulation sous la forme AAAAMM
#               (peut importe la valeur de time_incr)
#               EX: -date_ini 197901
#
#     date_fin: Date de fin de la simulation sous la forme AAAAMM
#               (peut importe la valeur de time_incr)
#               EX: -date_fin 201012
#
#    time_incr: an ou mois selon que les fichiers de statistiques
#               mensuelles contiennent les resulats pour les 12 mois
#               ou un seul. Doit correspondre a la meme valeur que
#               celle utilisee pour la table de post-production de
#               la simulation
#               EX: -time_incr mois
#
#    traitedir: Repertoire de travail pour l'execution du script
#               traite_arch_sm_st_nc.sh
#
#
# ENTREE:
#
# SORTIE:
#
#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

eval ` cclargs \
       -sim ",,,," ",,,," \
       -smdir ",,,," ",,,," \
       -stdir ",,,," ",,,," \
       -smhost ",,,," ",,,," \
       -sthost ",,,," ",,,," \
       -date_ini ",,,," ",,,," \
       -date_fin ",,,," ",,,," \
       -time_incr ",,,," ",,,," \
       -traitedir ",,,," ",,,," \
       ++ $*`
set -e

#**********************************************************
# Debut des fonctions
#**********************************************************
# Fonction: mois_suivant
#
#   Genere la date du mois suivant
#   Entree   : date (aaaammjjhh)
#   Sortie   : date du mois suivant (aaaammjjhh)
#   appel    : mois_suivant date
#___________________________________________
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

#*******************************************************
# Fin des fonctions 
#*******************************************************

ici=`pwd`
machine=`hostname | cut -d'.' -f1`

if [ ! -d ${traitedir} ] ; then
  mkdir -m 755 -p ${traitedir}
fi

#----------------------------------------------
# Generer les listes de dates a traiter pour
# chacun des repertoires
#   "st" : toujours archives au mois
#   "sm" : annuel ou mensuel selon ${time_incr}
#------------------------------------------------

premier=`echo ${date_ini} | cut -c1-6`
dernier=`echo ${date_fin} | cut -c1-6`
compteur=${premier}
date=${premier}0100

#-----------------------------------------
# Creation des liste de dates a traiter
# (boucle sur les mois )
#------------------------------------------
if [ ! -s ${traitedir}/${sim}_st_liste_dates -a ! -s ${traitedir}/${sim}_sm_liste_dates ]
then
  while [ ${compteur} -le ${dernier} ] ; do

    #-------------------------------------------
    # Generer la liste de fichiers de series temporelles
    #-------------------------------------------
    echo ${compteur} >> ${traitedir}/${sim}_st_liste_dates

    #--------------------------------------------------------
    # incrementation du compteur et
    #  de la date du mois suivant
    #---------------------------------------------------- 
    date=`mois_suivant $date` 
    compteur=`echo ${date} | cut -c1-6`

  done # Fin de la boucle sur les mois

  case ${time_incr} in 
    mois ) cp ${traitedir}/${sim}_st_liste_dates ${traitedir}/${sim}_sm_liste_dates ;;
      an ) cat ${traitedir}/${sim}_st_liste_dates | cut -c1-4 | sort -u > ${traitedir}/${sim}_sm_liste_dates ;;
  esac
fi

#--------------------------------------------------
# "Detarer" les archives dans stdir et smdir
#--------------------------------------------------
rep_st=${stdir}/${sim}/series
rep_sm=${smdir}/${sim}/statmens

for typ in sm st ; do
  eval rep=\$rep_${typ}
  eval serv=\$${typ}host
  liste_dates=${traitedir}/${sim}_${typ}_liste_dates
  
  if [ ! -d ${rep} ] ; then
   echo ${rep} " INTROUVABLE - ARRET DU SCRIPT " ${jobname}
   exit 10
  fi

  cp ${liste_dates} ${ici}/tempo_liste_${typ}

  cd ${rep}
  tarlist=`ls ${sim}_*_${typ}.tar`
  cd ${ici}
  base=`dirname ${rep}`
  case ${serv} in 
     "${machine}" ) touch ${base}/.BD_EN_TRAITEMENT ;;
                * ) rsh ${serv} "touch ${base}/.BD_EN_TRAITEMENT" ;;
  esac

  for tarfile in ${tarlist} ; do
    temps=`echo ${tarfile} | cut -d'_' -f2`
    case ${serv} in 
     "${machine}" ) cd ${rep}
                    tar xf ${tarfile}
                    rm ${tarfile}
                    cd ${ici} ;;
                * ) rsh ${serv} "cd ${rep} ; tar xf ${tarfile}"
                    rsh ${serv} "cd ${rep} ; rm ${tarfile}" ;;
    esac
    cat ${ici}/tempo_liste_${typ} | sed "/${temps}/d" > ${ici}/TEMPO_DATES
    mv ${ici}/TEMPO_DATES ${ici}/tempo_liste_${typ}
  done
  mv ${ici}/tempo_liste_${typ} ${liste_dates}

  if [ -s ${liste_dates} ] ; then
    :
  else
    case ${serv} in 
       "${machine}" ) rm ${base}/.BD_EN_TRAITEMENT
                      touch ${base}/.BD_INTEGRALE ;;
                  * ) rsh ${serv} "rm ${base}/.BD_EN_TRAITEMENT"
                      rsh ${serv} "touch ${base}/.BD_INTEGRALE" ;;
    esac
  fi
done # Fin de la boucle sur st, sm

#---------------------------------------------------------------
echo " $jobname " ' se termine normalement '


