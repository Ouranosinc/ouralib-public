#! /bin/sh

# NOM: GENERE_VAR_EXTRA.SH
#
# AUTEUR: OURANOS, DECEMBRE 2012 - Helene Cote
#
# REVISIONS:
#
# DESCRIPTION: A partir des series temporelles des variables
#              disponibles a la frequence d'archivage
#              du modele, on derive un certain nombre additionnel 
#              de variables d'interet.
#              Ces dernieres ne sont calculees
#              qui si tous leurs intrants requis sont disponibles
#              et archives a la meme frequence
#              Lorsqu'il manque un ou des intrant(s), il n'y a pas
#              d'arret du script mais un message apparait dans le
#              fichier ${POSTDIR}/LOG_POST_PROD_${run}_${IDTIME}
#               
#              ***************************************************
#              ***********  ATTENTION   **************************
#               Il n'est prevu d'activer ce script dans un avenir
#               rapproche car les variables supplementaires seront
#               generees en format RPN avant leur arrivee dans le 
#               repetoire de transit.
#
#               Dans l'etat actuel, les variables produites a 
#               l'interieur de ce script auront des attributs
#               ALTERES ou MEME MANQUANTS comparativement a
#               leurs intrants
#              ****************************************************
#
#
#                  ********** mettre a jour avec Michel*******
# HYPOTHESES:  Les sorties brutes du modele ont prealablement
#              subies les traitements suivants: 
#               1) Conversion en format netCDF
#               2) Une seule variable par fichier
#               3) Chaque fichier contient la serie temporelle
#                  de la variable a la frequence d'archivage
#                  pour une annee complete
#               4) Les variables atmopheriques multi-niveaux
#                  ont ete converties en niveaux de pression
#
#               5) Les varaibles multi-niveaux dans le sol ???
#               6) Grille ????
#                  *****************************************
#
# APPEL:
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
       -temps ",,,," ",,,," \
       -transitdir "/dmf2/climato/transit" "/dmf2/climato/transit" \
       -dirout "" "" \
       ++ $*`

set -e

#-------------------------------------------------------------
# Gestion des repertoires lecture/ecriture
#------------------------------------------------------------
ici=`pwd`

IDTIME=${temps}
SIM=${sim}

if [ ! -d "${transitdir}" ] ; then
  echo "LE REPERTOIRE" "${transitdir}" "CONTENANT LES DONNEES D""'""ORIGINE"
  echo "EST INTROUVABLE ; ARRET DU SCRIPT "
  echo 10
fi 

CHEMIN_ENTREE=${transitdir}/${sim}/${IDTIME}
if [ ! -d ${CHEMIN_ENTREE} ] ; then
  echo "LE REPERTOIRE" "${CHEMIN_ENTREE}" "CONTENANT LES DONNEES A TRAITER"
  echo "EST INTROUVABLE ; ARRET DU SCRIPT "
  echo 20
fi

CHEMIN_SORTIE=${dirout}/EXTRA_VAR
if [ ! -d ${CHEMIN_SORTIE} ] ; then
  mkdir -m 755 -p ${CHEMIN_SORTIE}
fi

#-----------------------------------------------------------
# Traitement des termes du bilan radiatif
# Variables primaires:
# Variables secondaire:
# Par defaut, 
# LISTE_DE_BASE=
#------------------------------------------------------------
termes_bilan_radiatif.sh

#------------------------------------------------------------

echo " $jobname " ' se termine normalement '


