#! /bin/sh

# NOM: GENERE_TABLE_POST_PROD.SH
#
# AUTEUR: OURANOS DECEMBRE 2012 - HELENE COTE
#
# REVISIONS:
#
# DESCRIPTION: Script generant une table pour la post-production de series
#              temporelles en format netCDF issues de modeles climatiques.
#
# HYPOTHESES: 
#
# CLEFS D'APPEL:
#         nom_run : Obligatoire. Nom generique de la simulation
#
#         date_ini : Obligatoire. Date du debut de la serie temporelle
#                    sous la forme AAAAMMJJ
#
#         date_fin : Obligatoire. Date de la fin de la serie temporelle
#                    sous la forme AAAAMMJJ
#
#         fait_trad : oui ou non pour faire une traduction des fichiers en netcdf.
#                     Defaut : oui.
#
#
#         fait_extravar : oui ou non pour activer la creation de nouvelles
#                         variables a partir de celles qui existent en format
#                         netcdf dans le repertoire de transit.
#                         Defaut: non
#
#         fait_stat : oui ou non pour l'activation du calcul des statistiques 
#                     mensuelles. Defaut: oui
#
#         fait_arch : oui ou non pour l'activation de l'archivage. Defaut: oui
#
#SACHR
#SACHR         time_incr : an ou mois. Increment temporel correspondant a la granularite des series
#SACHR                     archivees. Defaut: an 
#SACHR
#         time_incr : mois (ou autre). Increment temporel correspondant a la frequence des traductions
#                     demandees. Defaut: mois  ( Si non, attend de voir si decembre est termine)
#
#
#         debug : rend le script bavard (set -x)
#
#
#         Exemple d'appel: Simulation MRCC5 bak du 1989/01/01 au 2010/12/31 dont
#                          les archives aux 3 heures se trouvent dans des fichiers
#                          annuels. Il n'y a pas de variables supplementaire a
#                          generer mais on doit calculer les statistiques mensuelles.
# 
#         genere_table_post_prod.sh -nom_run bak -date_ini 19890101 \
#                                   -date_fin 20101231 -time_incr an \
#                                   -fait_extravar non -fait_stat oui \
#                                  -fait_arch oui -debug non

# ENTREE:
#
# SORTIE: un fichier nomme table_postprod_$nom_run qui pourra etre consulte
#         par le script surveille_table_postprod.sh
#

#-----------------------------------------------------------
eval `cclargs \
      -nom_run ",,,," ",,,," "[nom de base de la souce de donnees]" \
      -date_ini ",,,," ",,,," "[date initiale (aaaammjjhh) de la serie]" \
      -date_fin ",,,," ",,,," "[date finale (aaaammjjhh) de la serie]" \
      -time_incr "mois" "mois" "[an ou mois pour granularite des archives]" \
      -fait_trad "oui" "oui" "[fait la traduction en netcdf]" \
      -fait_extravar "non" "non" "[generer variables extra en netcdf]" \
      -fait_stat "oui" "oui" "[activation des statiques mensuelles]" \
      -fait_arch "oui" "oui" "[activer archivage]" \
      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
      ++ $*`
#
######################################################################
#
set -ae
test $debug = 'oui' && set -x
#
######################################################################
# definition de fonction

# tire de prepare_parametres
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

######################################################################
#------------------------------------------------------------------------------
jobname=`basename $0`

#------------------------------------------------------------------------------
# on verifie qu'il n'y a pas deja une table pour cette serie de run et
# on en genere l'entete
#------------------------------------------------------------------------------
table=table_postprod_${nom_run}

if [ -r $table ] ; then
    echo probleme
    echo il y a deja un fichier $table local
    exit 10
fi

entete='TEMPS CONV EXTRAVAR STATMENS ARCH MAJ'
echo $entete | awk '{\
    printf("TABLE DE POST PRODUCTION POUR SERIE : %10s\n",nom_run) > table
    printf("%20s%10s%10s%10s%10s%20s\n","TEMPS", "TRAD", "EXTRAVAR",\
           "STATMENS","ARCH","MAJ") >> table}' nom_run=$nom_run table=$table 

#SACHR case ${time_incr} in
#SACHR   an ) premier=`echo ${date_ini} | cut -c1-4`
#SACHR        dernier=`echo ${date_fin} | cut -c1-4`;;
#SACHR   mois) premier=`echo ${date_ini} | cut -c1-6`
#SACHR         dernier=`echo ${date_fin} | cut -c1-6`;;
#SACHR esac
    premier=`echo ${date_ini} | cut -c1-6`
    dernier=`echo ${date_fin} | cut -c1-6`



compteur=${premier}
date=${date_ini}
temps=0

#------------------------------------
# boucle sur les annees ou les mois
#--------------------------------------
while [ $compteur -le ${dernier} ] ; do

  #--------------------------------------------------------------
  # on ajoute une ligne a la table pour chaque increment temporel
  #--------------------------------------------------------------
  #biner<<<
  case ${fait_trad} in
      oui ) tradvar=0 ;;
      non ) tradvar=X ;;
  esac

  #SACHR  Changer le sens de la switch
  #       Si time_incr=mois alors faire la postprod par mois
  #       Sinon attendre que le mois 12 soit termine pour debuter la traduction
  
  if [ ${time_incr} != "mois" -a `echo ${compteur} | cut -c5-6` != 12 ] ; then
      tradvar=X
  fi

  #biner>>>

  case ${fait_extravar} in 
    oui ) extravar=0 ;;
    non ) extravar=X ;;
  esac

  case ${fait_stat} in 
    oui ) statmens=0 ;;
    non ) statmens=X ;;
  esac

  if [ "${fait_arch}" = "oui" ] && [ "${compteur: -2}" = "12" ]; then
     arch=0
  else
     arch=X
  fi
#  case ${fait_arch} in 
#    oui ) arch=0 ;;
#    non ) arch=X ;;
#  esac

  maj=`date +%d/%m/%C%y' '%Hh%M`

  if [ ${temps} -ne ${compteur} ] ; then
    echo bidon | awk '{ \
     printf ("%20s%10s%10s%10s",temps,tradvar, extravar,statmens) >> table
     printf ("%10s%20s\n",arch,maj) >> table
     }' temps=$compteur tradvar=$tradvar extravar=$extravar statmens=$statmens  arch=$arch maj="$maj"  table=$table 

    echo ajout de la ligne pour $compteur dans $table
  fi

  #--------------------------------------------------------
  # incrementation du compteur et de la date du mois suivant
  #--------------------------------------------------------  
  temps=${compteur}
  date=`mois_suivant $date`


  
#SACHR
#SACHR  case ${time_incr} in
#SACHR    an ) compteur=`echo ${date} | cut -c1-4` ;;
#SACHR   mois) compteur=`echo ${date} | cut -c1-6` ;;
#SACHR  esac

  compteur=`echo ${date} | cut -c1-6` 




  
done

######################################################################
echo " $jobname" 'se termine normalement'
