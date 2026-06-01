#! /bin/sh

# NOM: bilan_humidite
#
# AUTEUR: Dominique Paquin, Ouranos, janvier 2014
#
# REVISIONS:
#
# DESCRIPTION: 
# Calcul du bilan d'humidite MRCC5 a partir de l'equation suivante
#
# Precip - Evap + d(x)/dt + div(xV) = err
# ou
# Precip = precipitation totale 
# Evap = evaporation 
# le terme x = termes d'humidite disponibles (vapeur d'eau + nuage solide/liquide)
# d(x)/dt = integrale temporelle de la derivee locale du terme x integre verticalement
# div(xV) = divergence du flux d'humidite (terme x)
# err = residuel total provenant des termes non disponibles, erreurs d'interpolation, ou de la formulation 
#       eulerienne vs lagrangienne
#
#
# HYPOTHESES tout le monde il est beau, tout le monde il est gentil, et tout le monde il sait coder....
#
# APPEL: bilan_humidite
#
# ENTREE: series de variables en format rpn
#         Precip : "pr" avg of total precip m/s
#         Evap : "av" avg of fv W/m**2
#         termes eau precipitable instantanes: "ih" integrated water vapor kg/m**2 ~ mm
#                    "ie" integrated cloud water/ice kg/m**2 ~ mm
#                    ces termes servent à calculer la variation locale
#         flux d'humidite : valeurs moyennees
#                           "uqvc" vertically averaged U-wind * specific humidity m/s kg/kg avg
#                           "vqvc" vertically averaged V-wind * specific humidity m/s kg/kg avg
#
#        
#
# TERMES MANQUANTS : flux d'humidite cloud water/ice (s'ajoutent a l'erreur)
#
# SORTIE: series de variables en format netcdf
#
#         "dfq" divergence du flux d'humidite 
#         "ebq" erreur du bilan d'humidite
#         "drdt" variation locale de la vapeur d'eau
#         "dedt" variation locale du contenu en eau (sol/liq) des nuages
#
#         "prw" atmosphere water vapor content
#         "clwvi" atmosphere cloud condensed water content
#
#         l'eau precipitable totale (eaup) peut etre obtenue par la somme des prw et clwvi

####### ATTENTION #########

#-----------------------------------------------------------
set -xa
jobname=`basename $0`
banner "$jobname"

eval ` cclargs \
       -rep "/expl4/paquin/MRCC5" "" \
       -run "bh1_197901" "" \
       -res "0.44" "0.22" \
       ++ $*`

set -e

#DATE_FORMAT=AAAAMMDDHH

cd $rep

ici=`pwd`
am=`echo ${run} | cut -c5-10 `


eval "`debut_fin_rpn  ${ici}/split/uqvc`"

date1=`r.date $debut`
date2=`r.date $fin`

####
# creation de l'eau precipitable en rpn a partir des composantes vapeur + eau condensee nuages
#
ici=`pwd`
r.diag addf ${ici}/split/ie ${ici}/split/ih ${ici}/split/eaup 
r.diag relabl ${ici}/split/eaup ${ici}/split/pw -name ADD PW
rm ${ici}/split/eaup


####
# calcul de la divergence
# dfq(t) =  S*[d(rU)/dX + d(rV)/dY]

# calcul de d60 (distance entre 2 points de grille)
# res*2PIE*rayonTerre/360
# res = gemclim_settings.nml = grd_dx

# calcul du facteur d'echelle S = taille mod / taille reelle
# taille mod : Mod = (res*(2*Pi*rayonTerre)/360)**2
# taille reelle = variable dx

lxp1=`expr $nis + 1 `
lyp1=`expr $njs + 1 `

#D60=`echo $res 2.0 3.14159265359 6,37122e+6 360 | awk '{ print ($1 * $2 * $3 * $4 / $5) }' `
D60=`python -c "a=$res ; b=2.0 ; c=3.14159265359 ; d=6.37122e+6 ; e=360.0 ; print(a*b*c*d/e)"`

# cMod=`echo $D60 2 | awk '{ print ($1) ** $2 }' `
Mod=`python -c "a=$D60 ; b=2.0 ; print(a**b)"`

# composante en x
r.diag barx ${ici}/split/uqvc dummy ${ici}/split/barxuq -a 1 -kind 4 -lx $lxp1
r.diag delx ${ici}/split/barxuq dummy ${ici}/split/delxuq -a 0 -lx $lxp1 -d60 $D60

# composante en y
r.diag bary ${ici}/split/vqvc dummy ${ici}/split/baryvq -a 1 -kind 4 -lx $lyp1 
r.diag dely ${ici}/split/baryvq dummy ${ici}/split/delyvq -a 0 -lx $lyp1 -d60 $D60

# utiliser addf avec option -na (associe a la grille)
r.diag addf ${ici}/split/delxuq ${ici}/split/delyvq ${ici}/split/dfqtempo -na

rm ${ici}/split/delyvq ${ici}/split/delxuq ${ici}/split/barxuq  ${ici}/split/baryvq 

# multiplication par le facteur d'echelle (* Mod / dx)
r.diag gdiv ${ici}/split/dfqtempo ${ici}/split/dx ${ici}/split/dfqtempo2 -na
r.diag xlin ${ici}/split/dfqtempo2 ${ici}/split/dfq -a $Mod -name DFQ

rm ${ici}/split/dfqtempo ${ici}/split/dfqtempo2

# fin calcul de divergence

####
# calcul de la variation locale de la vapeur d'eau et du contenu en eau des nuages
# drdt(t) = [r(t)-r(t-T)]/T ou T est l'intervalle entre 2 archivages 
# freq en heures > secondes

#freqs=`echo $freq 3600.0 1.0 | awk '{ print ($3 / ($1 * $2)) }' `
freqs=`python -c  "a=$freq ; b=3600.0 ; c=1.0 ; print(c/(b*a))" `

r.diag dertim ${ici}/split/ih ${ici}/split/ihdertim
r.diag xlin ${ici}/split/ihdertim ${ici}/split/drdt -a $freqs -name DRDT

r.diag dertim ${ici}/split/ie ${ici}/split/iedertim
r.diag xlin ${ici}/split/iedertim ${ici}/split/dedt -a $freqs -name DEDT

rm ${ici}/split/ihdertim ${ici}/split/iedertim 

# fin calcul des variations locales d'eau

#######
# unites
# PR : m/s > mm/s (kg/m**2/s) : multiplier par 1000
# AV : w/m**2 > kg/m**2/s : diviser par le chaleur latente de vaporization = 2.5008 x10E6 J/kg
# IE : kg/m**2 ~ mm pas besoin de conversion 
# IH : kg/m**2 ~ mm pas besoin de conversion
# DFQ : kg/m**2/s : pas besoin de conversion 
# DRDT : mm/s pas besoin de conversion 
# DEDT : mm/s pas besoin de conversion 


# PR
r.diag xlin ${ici}/split/pr ${ici}/split/pr2 -a 1000.0

# AV

# la ligne suivante ne passe plus
#invchlv=`echo 1.0 2.5008e+6 | awk '{ print ($1 / $2) }' `

invchlv=`python -c "a=1.0 ; b=2.5008e+6 ; print(a/b)"`

r.diag xlin ${ici}/split/av ${ici}/split/evap -a $invchlv -name QFS

# fin des unites

####
# calcul de l'erreur du bilan (terme residuel)

# ERREUR = P - E + divq + varlocq
# EBQ = PRT - EVAP + DFQ2 + DRDT + DEDT

#r.diag select ${ici}/split/pr2 ${ici}/split/pr3 -t1 $debut -t2 $fin -t3 $freq  
echo "desire(-1,['^^','>>'])" | ${EDITFST} -s ${ici}/split/pr2 -d ${ici}/split/pr3 -nobox
echo "desire(-1,-1,-1,[$date1,@,$date2,DELTA,3],-1,-1,-1)" | ${EDITFST} -s ${ici}/split/pr2 -d ${ici}/split/pr3 -nobox  

#r.diag select ${ici}/split/pr2 ${ici}/split/pr4 -t1 $fin -t2 $fin 
#r.diag joinup ${ici}/split/prt ${ici}/split/pr3 ${ici}/split/pr4

mv ${ici}/split/pr3 ${ici}/split/prt
r.diag addf ${ici}/split/prt ${ici}/split/dfq ${ici}/split/drdt ${ici}/split/dedt ${ici}/split/bq -na
r.diag subf ${ici}/split/bq ${ici}/split/evap ${ici}/split/ebq2 
r.diag relabl ${ici}/split/ebq2 ${ici}/split/ebq -name SUB EBQ

#rm ${ici}/split/bq ${ici}/split/ebq2 ${ici}/split/pr3 ${ici}/split/pr4 ${ici}/split/pr2
rm ${ici}/split/bq ${ici}/split/ebq2 ${ici}/split/pr2

# fin du calcul du terme d'erreur

# moyenne temporelle
# x 86400 pour mm/j	
liste_champs='prt evap ebq drdt dedt dfq'

rm -rf  ${ici}/split/timavg ${ici}/split/ta_mmj
mkdir ${ici}/split/timavg ${ici}/split/ta_mmj 
for i in ${liste_champs} ; do
r.diag timavg ${ici}/split/$i ${ici}/split/timavg/${i}_avg
r.diag xlin ${ici}/split/timavg/${i}_avg ${ici}/split/ta_mmj/${i} -a 86400.0
done
rm -rf ${ici}/split/timavg  

echo $0 termine




#####
#fin du programme
