#! /bin/sh

# NOM: ESTIME_STOCKAGE_MRCC5.SH
#
# AUTEUR: OURANOS, JUILLET 2013 - HELENE COTE
#
# REVISIONS
#
# DESCRIPTION: Produit une estimation de l'espace requis pour 
#              stocker les fichiers netCDF d'une simulation
#              MRCC5. Le calcul de l'espace requis tient compte
#              au besoin de la charge supplementaire des attributs
#              si les fichiers des statistiques mensuelles
#              contiennent 12 ou 1 seul mois.
#
#              L'etalonnage a ete fait sur la simulation bak
#              dont la taille finale est de 76X76 archivee
#              aux 3 heures dont les statistiques mensuelles
#              ne contenaient que la moyenne et l'ecart-type
#
# HYPOTHESES
#
# APPEL:
#       ******* Attention, tous les nombres dans les cles ******
#       ******* sont des reels (float)                    ******
#
#       nbsim: Nombre de simulations dont on veut estimer l'espace
#              de stockage et qui respectent la configuration
#              decrites par les autres cles d'appel.
#              Defaut: 1.0
# 
#      nbannees: Nombre d'annees a simuler
#                Ex. 40.0
#
#      sauveparmois: Granularite desiree pour les fichiers de 
#                    statistiques mensuelles
#                    oui si un mois par fichier
#                    non si 12 mois par fichier
#                    Defaut: non
#
#      atmlev: nombre de niveaux atmospherique, normalement
#              en niveaux de pression
#              Defaut: 23.0
#
#    groundlev: nombre de niveaux dans le sol utilises 
#               par le schema du surface
#              Defaut: 3.0
#
#        rlat: Taille de la grille tournee sans eponge et sans halo selon "Y"
#              Ex: 76.0
# 
#        rlon: Taille de la grille tournee sans eponge et sans halo selon "X"
#              Ex: 76.0
#
#     archfreq: Frequence d'archivage en heures
#               Defaut: 3.0
#    
#     atmfields: Nombre de variables multi-niveaux atmospheriques
#                (pression) 
#
#     groundfiels: Nombre de variables multi-niveaux dans le sol
#                  produits par le schema de surface
# 
#     onelevfields: Nombre de champs a un seul niveau incluant:
#                   la surface, TOA, 2m, 10m et les variables 
#                   resultant d'une integrale verticale.
#                             
#                
# ENTREE:
#
# SORTIE: un fichier texte local appele rapport_stockage
#
#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

eval ` cclargs \
       -nbsim "1.0" "1.0" \
       -nbannees ",,,," ",,,," \
       -sauveparmois ",,,," "non" \
       -atmlev "23.0" "23.0" \
       -groundlev "3.0" "3.0" \
       -rlat ",,,," ",,,," \
       -rlon ",,,," ",,,," \
       -archfreq "3.0" "3.0" \
       -atmfields ",,,," ",,,," \
       -groundfields ",,,," ",,,," \
       -onelevfields ",,,," ",,,," \
       ++ $*`

set -e

#-------------------------------------------------
# total du nombre de mois simules
#-------------------------------------------------
mois_sim=`echo 12 ${nbannees} ${nbsim} | awk '{print $1*$2*$3}'`

echo "mois_sim= " ${mois_sim} 

case ${sauveparmois} in
    'oui' ) granularite='mensuelle'
            mens=1.0 ;;
    'non' ) granularite='annuelle'
            mens=12.0 ;;
esac
#-------------------------------------------------
# Calcul des differents facteurs calcules a partir
# des dimensions du fichier etalon et des dimensions
# de la nouvelle configuration decrite par les cles
# d'appel
#--------------------------------------------------
rlatbase=76.0
rlonbase=76.0
lat_ratio=`echo ${rlon} ${rlonbase} | awk '{print $1/$2}'`
lon_ratio=`echo ${rlat} ${rlatbase} | awk '{print $1/$2}'`
freq_base=3.0
temps=`echo 31.0 24.0 ${freq_base} | awk '{print $1*$2/$3}'`
temps_ratio=`echo ${archfreq} ${freq_base} | awk '{print $2/$1}'`
fact2d=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${temps} ${temps_ratio} | awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$5*$6+$1*$2*$3*$4*$5*$6) / (2*$1*$3+$1+$3+$5+$1*$3*$5)}'`

#-------------------------------------------------
# Espace occupe par les attributs (ko)
# (ncdump -h fichier.nc > header) 
#-------------------------------------------------
header_size=4.0

#-------------------------------------------------
# Espace occupe par la partie "data" du fichier
# sans les attributs (variable + toutes ses coordonnees)
#-------------------------------------------------
var2d_size=2340.0

#-------------------------------------------------
# Espace total par un seul fichier d'une serie 2d
#------------------------------------------------
total_serie_2d=`echo ${header_size} ${var2d_size} ${fact2d} | awk '{print $1+$2*$3}'`

#-----------------------------------------------------
# Espace total occupe par les series temporelles de toutes
# les variables 2d pour tous les mois simules
#-------------------------------------------------------
stockage_series_var2d=`echo ${total_serie_2d} ${mois_sim} ${onelevfields} | awk '{printf "%10.4f", $1*$2*$3/1000000.0}'`

#-------------------------------------------------------
#  Calcul de l'espace necessaire au stockage des variables
#  multi-niveaux dans le sols
#---------------------------------------------------------
factgrnd=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${temps} ${temps_ratio} ${groundlev} | awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$5*$6+$1*$2*$3*$4*$5*$6*$7) / (2*$1*$2*$3*$4+$1*$2+$3*$4+$5*$6+$1*$2*$3*$4*$5*$6)}'`

total_serie_ground=`echo ${header_size} ${var2d_size} ${fact2d} ${factgrnd} | awk '{print $1+$2*$3*$4/1000000.0}'`

#-----------------------------------------------------
# Espace total occupe par les series temporelles de toutes
# les variables 2d pour tous les mois simules
#-------------------------------------------------------
stockage_series_ground=`echo ${total_serie_ground} ${mois_sim} ${groundfields} | awk '{printf "%10.4f", $1*$2*$3/1000000.0}'`

#-------------------------------------------------------
#  Calcul de l'espace necessaire au stockage des variables
#  multi-niveaux atmospheriques
#---------------------------------------------------------
factatm=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${temps} ${temps_ratio} ${atmlev} | awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$5*$6+$1*$2*$3*$4*$5*$6*$7) / (2*$1*$2*$3*$4+$1*$2+$3*$4+$5*$6+$1*$2*$3*$4*$5*$6)}'`

total_serie_atm=`echo ${header_size} ${var2d_size} ${fact2d} ${factatm} | awk '{print $1+$2*$3*$4}'`

stockage_series_atm=`echo ${total_serie_atm} ${mois_sim} ${atmfields} | awk '{printf "%10.4f", $1*$2*$3/1000000.0}'`

tot_series=`echo ${stockage_series_atm} ${stockage_series_ground} ${stockage_series_var2d} | awk '{printf "%10.4f", $1+$2+$3}'`

#---------------------------------------------------------------
# Calcul de l'espace necessaire au stockage des statistiques
# mensuelles des variables 2d, multi-niveaux dans le sol et
# multi-niveaux atmospheriques
#
# Pour l'instant, statis=2 pour tous les champs ie
#                          moy std min max alors
#                          que l'etalon ne contient que moy std 
# Ce ne sera pas vrai pour toutes les variables, mais pour simplifier
# on prefere surestimer l'espace occupe plutot que l'inverse.
#-----------------------------------------------------------------
mens_var2d_size=140.0    # en k
statis=2.0               

case ${sauveparmois} in
 'oui' ) yearfich=12.0 ;;
 'non' ) yearfich=1.0 ;;
esac

smfact_var2d=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${statis} ${mens} | awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$1*$2*$3*$4*$5*$6) / (2*$1*$3+$1+$3*+$1*$3)}'`

total_un_fich_mens=`echo ${header_size} ${mens_var2d_size} ${smfact_var2d} | awk '{print $1+$2*$3}'`

stockage_mens_2d=`echo ${nbsim} ${nbannees} ${yearfich} ${onelevfields} ${total_un_fich_mens} | awk '{printf "%10.4f", $1*$2*$3*$4*$5/1000000.0}'`


smfact_ground=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${statis} ${mens} ${groundlev}| awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$1*$2*$3*$4*$5*$6*$7) / (2*$1*$3+$1+$3*+$1*$3)}'`
total_mens_ground=`echo ${header_size} ${mens_var2d_size} ${smfact_ground} | awk '{print $1+$2*$3}'`

stockage_mens_ground=`echo ${nbsim} ${nbannees} ${yearfich} ${groundfields} ${total_mens_ground} | awk '{printf "%10.4f", $1*$2*$3*$4*$5/1000000.0}'`

smfact_atm=`echo ${rlat} ${lat_ratio} ${rlon} ${lon_ratio} ${statis} ${mens} ${atmlev}| awk '{ print (2*$1*$2*$3*$4+$1*$2+$3*$4+$1*$2*$3*$4*$5*$6*$7) / (2*$1*$3+$1+$3*+$1*$3)}'`
total_mens_atm=`echo ${header_size} ${mens_var2d_size} ${smfact_atm} | awk '{print $1+$2*$3}'`

stockage_mens_atm=`echo ${nbsim} ${nbannees} ${yearfich} ${atmfields} ${total_mens_atm} | awk '{printf "%10.4f", $1*$2*$3*$4*$5/1000000.0}'`

total_statis_mensuelles=`echo ${stockage_mens_2d} ${stockage_mens_ground} ${stockage_mens_atm}  | awk '{printf "%10.4f", $1+$2+$3}'`

#--------------------------------------
# Grand total
#--------------------------------------
grand_total=`echo ${tot_series} ${total_statis_mensuelles} | awk '{printf "%10.4f", $1+$2}'`
#------------------------------------------------------------
# Ecriture d'un rapport
#------------------------------------------------------------
eval "`fill_blanks 15 stockage_series_var2d`"
eval "`fill_blanks 15 stockage_series_atm`"
eval "`fill_blanks 15 stockage_series_ground`"
eval "`fill_blanks 15 tot_series`"
eval "`fill_blanks 15 total_statis_mensuelles`"
eval "`fill_blanks 15 grand_total`"

echo "================================================================================" >> rapport_stockage
echo "Estimation de l'espace disque necessaire pour archiver une simulation MRCC5 " >> rapport_stockage
echo "      ***************************************************************        " >> rapport_stockage
echo "      *** ATTENTION: ce script suppose que les champs sauvegardes ***" >> rapport_stockage
echo "      *** dans les fichiers de series temporelles sont les memes  ***" >> rapport_stockage
echo "      *** que dans les fichier de statistiques mensuelles.        ***" >> rapport_stockage
echo "      ***************************************************************        " >> rapport_stockage
echo "                                                                      " >> rapport_stockage
echo "      Taille de la grille: " ${rlat}" X "${rlon} >> rapport_stockage
echo "      Frequence d'archivage: " ${archfreq}" heures" >> rapport_stockage
echo "      Nombre de niveaux atmospheriques: " ${atmlev} >> rapport_stockage
echo "      Nombre de niveaux dans le sol: " ${groundlev} >> rapport_stockage
echo "      Nombre d'annees simulees: " ${nbannees} >> rapport_stockage
echo "-----------------------------------------------------------------------------" >> rapport_stockage
echo " Espace de stockage requis pour les series temporelles " >> rapport_stockage
echo "                 Contribution des variables 2D: " "${stockage_series_var2d}"" Go" >> rapport_stockage
echo "      Contribution des variables atmosheriques: " "${stockage_series_atm}"" Go" >> rapport_stockage
echo "        Contribution des variables dans le sol: " "${stockage_series_ground}"" Go" >> rapport_stockage
echo "                                             ------------------------------- "  >> rapport_stockage 
echo "                  Total des series temporelles: " "${tot_series}"" Go" >> rapport_stockage
echo "-----------------------------------------------------------------------------" >> rapport_stockage
echo "                                                " >> rapport_stockage
echo " Espace de stockage requis pour les fichiers contenant les statistiques " >> rapport_stockage
echo " mensuelles archivees sur une base "${granularite} >> rapport_stockage
echo "              Pour tous les types de variables: " "${total_statis_mensuelles}"" Go" >>rapport_stockage
echo "-----------------------------------------------------------------------------" >> rapport_stockage
echo "                           Espace total requis: " "${grand_total}"" Go"  >> rapport_stockage 
echo "================================================================================" >> rapport_stockage
 
echo " $jobname " ' se termine normalement '
