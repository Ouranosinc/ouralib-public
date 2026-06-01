#! /bin/sh

# NOM: COEFF_CONV_EAU_COUCHES_SOL.SH
#
# AUTEUR: OURANOS, NOVEMNRE 2016 - HELENE COTE
#
# REVISIONS
#
# DESCRIPTION
#
# HYPOTHESES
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
       -moistfile ",,,," ",,,," \
       -bedrockfile ",,,," ",,,," \
       -gemclimsetfile ",,,," ",,,," \
       -sim ",,,," ",,,," \
       -dirout ",,,," ",,,," \
       ++ $*`

set -e
ici=`pwd`

#----------------------------------------------------------------------------
# Definition des attributs du coefficient de conversion
#----------------------------------------------------------------------------
coeff_units='kg m-2'
coeff_std_name='volume_fraction_to_water_content_conversion_coefficient_in_soil_layers'
coeff_long_name='Soil Layer Fraction to Water Content Conversion Coefficient'

#----------------------------------------------------------------------------
# Verifier l'acces aux intrants
#----------------------------------------------------------------------------
if [ ! -s ${moistfile} ] ; then
    echo "LE FICHIER " ${moistfile} " EST INTROUVABLE - ARRET DU SCRIPT "
    exit 10
fi

if [ ! -s ${bedrockfile} ] ; then
    echo "LE FICHIER " ${bedrockfile} " EST INTROUVABLE - ARRET DU SCRIPT "
    exit 11
fi

if [ ! -s ${gemclimsetfile} ] ; then
    echo "LE FICHIER " ${gemclimsetfile} " EST INTROUVABLE - ARRET DU SCRIPT "
    exit 12
fi

#--------------------------------------------------------------------------
# Faire une copie local du fichier d'eau dans le sol
# afin d'y ajouter toutes les variables requises pour faire
# les calculs
#--------------------------------------------------------------------------
cp ${moistfile} ${ici}/moisture_se.nc
moistvar=`basename ${moistfile} | cut -d'_' -f1`

#---------------------------------------------------------------------------
# A partir des definitions des couches de sol se trouvant
# dans le fichier gemclim_settings.nml de la sinulation,
# calculer les profondeurs des limites superieures (shallow)
# et inferieures (deep) de chacune de chacunes des couches
# pour les ajouter au fichier local d'eau dans le sol
#---------------------------------------------------------------------------
nbniv=`cat ${gemclimsetfile} | grep CLASS_IG | cut -d'=' -f2 | sed 's/,//g'`
ligne1=`cat ${gemclimsetfile} | grep -n SCHMSOL_LEV | cut -d':' -f1 `
ligne2=`echo ${ligne1} | awk '{print $1+1}'`
SCHMSOL_LEV=`cat ${gemclimsetfile} | head -${ligne2} | tail -n +${ligne1} | tr '\12' ' ' | sed 's/,//g' | cut -d'=' -f2`
check_nbniv=`echo $SCHMSOL_LEV | awk '{print NF}'`

if [ ${nbniv} -ne ${check_nbniv} ] ; then
  echo " PROBLEME POTENTIEL AVEC LE DECODAGE DES EPAISSEURS DES COUCHES DE SOL "
  echo " ARRET DU SCRIPT " ${jobname}
  exit 20
fi


#ncap2  -s 'deep=sdepth()' -s 'shallow=(sdepth)' ${ici}/moisture_se.nc ${ici}/moisture2_se.nc
#rm -rf ${ici}/moisture_se.nc

layer=1
old_deep_bound=0
tmp_layers_shallow_bnds=''
tmp_layers_deep_bnds=''
tmp_layers_sdepth=''
tmp_epaisseurs=''
while [ ${layer} -le ${nbniv} ] ; do
   epaisseur=`echo $SCHMSOL_LEV | cut -d' ' -f${layer}`
   shallow_bound=`echo ${old_deep_bound}  | awk '{printf "%.2f", $1}'`
   deep_bound=`echo ${old_deep_bound} ${epaisseur} | awk '{printf "%.2f", $1+$2}'`
   sdepth=`echo ${shallow_bound} ${deep_bound} | awk '{printf "%.2f", $1+($2-$1)/2.0}' `

   tmp_layers_shallow_bnds=${tmp_layers_shallow_bnds}:${shallow_bound}
   tmp_layers_deep_bnds=${tmp_layers_deep_bnds}:${deep_bound}
   tmp_layers_sdepth=${tmp_layers_sdepth}:${sdepth}
   tmp_epaisseurs=${tmp_epaisseurs}:${epaisseur}

   old_deep_bound=${deep_bound}
   layer=`expr ${layer} + 1 `

done

layers_shallow_bnds=`echo ${tmp_layers_shallow_bnds} | sed "s/:/ /g"`
layers_deep_bnds=`echo ${tmp_layers_deep_bnds} | sed "s/:/ /g" `
layers_sdepth=`echo ${tmp_layers_sdepth} | sed "s/:/ /g" `
epaisseurs=`echo ${tmp_epaisseurs} | sed "s/:/ /g" `


les_epaisseurs=`echo ${epaisseurs} | tr '\12' ' ' | awk  'BEGIN {OFS=","}{$1=$1;  print $0}' | sed "s/ //g"`
les_deep=`echo ${layers_deep_bnds} | tr '\12' ' ' | awk  'BEGIN {OFS=","}{$1=$1;  print $0}' | sed "s/ //g"`
les_shallow=`echo ${layers_shallow_bnds} | tr '\12' ' ' | awk  'BEGIN {OFS=","}{$1=$1;  print $0}' | sed "s/ //g"`



cat > ${ici}/deep_shallow.nco <<EOF
deep[\$sdepth]={$les_deep} ;
shallow[\$sdepth]={$les_shallow} ;
EOF

#cat ./tmp_deep_shallow.nco | \
#sed "s/les_deep/${les_deep}/g" | \
#sed "s/les_shallow/${les_shallow}/g"  > ${ici}/deep_shallow.nco
#rm -rf ${ici}/tmp_deep_shallow.nco

ncap2 -O -S ${ici}/deep_shallow.nco ${ici}/moisture_se.nc ${ici}/moisture3_se.nc
rm  ${ici}/moisture_se.nc

#ncap2 -S ${ici}/deep_shallow.nco ${ici}/moisture2_se.nc ${ici}/moisture3_se.nc
#rm -rf ${ici}/moisture2_se.nc
rm -rf ${ici}/deep_shallow.nco

#-----------------------------------------------------------------------------------------
# Ajout du bedrock dans le fichier "moisture"
#-----------------------------------------------------------------------------------------
ncks -A -v dtb  ${bedrockfile} ${ici}/tmp_dtb.nc

######  bedrock n'est plus dependant de time donc ncwa inutile
#MIK mars 2020
cp  ${ici}/tmp_dtb.nc   ${ici}/dtb.nc
###ncwa -O -a time -d time,0,0  ${ici}/tmp_bedrock.nc ${ici}/bedrock.nc

rm  -rf ${ici}/tmp_dtb.nc
ncks -A -v dtb ${ici}/dtb.nc ${ici}/moisture3_se.nc

#------------------------------------------------------------------------------------------
# Calculer le coefficient de conversion en tenant compte de la
# profondeur du bedrock
#   coeff=0.0 si bedrock < shallow
#   coeff=1000.0*(bedrock-shallow)  si shallow<bedrock<deep
#   coeff=1000.0*(deep-shallow) di deep<bedrock
#------------------------------------------------------------------------------------------


case ${moistvar} in 
   volmrsfl ) ncap2 -O -s 'coeff=volmrsfl(0,:,:,:)*0.0' ${ici}/moisture3_se.nc ${ici}/moisture4_se.nc ;;
   volmrsll ) ncap2 -O -s 'coeff=volmrsll(0,:,:,:)*0.0' ${ici}/moisture3_se.nc ${ici}/moisture4_se.nc ;;
   mrsfl ) ncap2 -O -s 'coeff=mrsfl(0,:,:,:)*0.0' ${ici}/moisture3_se.nc ${ici}/moisture4_se.nc ;;
   mrsll ) ncap2 -O -s 'coeff=mrsll(0,:,:,:)*0.0' ${ici}/moisture3_se.nc ${ici}/moisture4_se.nc ;;
esac
rm -rf ${ici}/moisture3_se.nc


#MIK changer lev en depth ligne :  *sz_lev=size(depth)

cat > ${ici}/ajuster_coeff_bedrock.nco <<EOF
*sz_rlat=size(rlat) ;
*sz_rlon=size(rlon) ;
*sz_lev=size(sdepth) ;

for(*ilev=0;ilev<sz_lev;ilev++)
    for(*irlat=0;irlat<sz_rlat;irlat++)
        for(*irlon=0;irlon<sz_rlon;irlon++)
            if(dtb(irlat,irlon)<shallow(ilev)) coeff(ilev,irlat,irlon)=0.0 ;
               else {
                   if(dtb(irlat,irlon)<deep(ilev)) coeff(ilev,irlat,irlon)=(dtb(irlat,irlon)-shallow(ilev))*1000.0 ;
                      else coeff(ilev,irlat,irlon)=(deep(ilev)-shallow(ilev))*1000.0 ;
                }
EOF

ncap2 -O -S ${ici}/ajuster_coeff_bedrock.nco ${ici}/moisture4_se.nc ${ici}/moisture5_se.nc
rm  -rf ${ici}/moisture4_se.nc
rm -rf ${ici}/ajuster_coeff_bedrock.nco

#----------------------------------------------------------------------------------------
# Isoler le coefficient de conversion dans un fichier a part
#----------------------------------------------------------------------------------------
ncks  -A -v coeff,lat,lon,rotated_pole ${ici}/moisture5_se.nc ${ici}/coeff_conv_eau_couches_sol.nc
rm -rf ${ici}/moisture5_se.nc

#------------------------------------------------------------------------------------------
# Ajustement des attributs du coefficient de conversion
#------------------------------------------------------------------------------------------

# mettre le champs de sortie dans $dirout
ncatted -a cell_methods,coeff,d,, -a units,coeff,o,c,"${coeff_units}"  -a long_name,coeff,o,c,"${coeff_long_name}"  -a standard_name,coeff,o,c,"${coeff_std_name}"  ${ici}/coeff_conv_eau_couches_sol.nc

# mettre le champs de sortie dans $dirout

mv ${ici}/coeff_conv_eau_couches_sol.nc ${dirout}/${sim}_coeff_conv_eau_couches_sol.nc


# donc en theorie tout est OK

echo " $jobname " ' se termine normalement '


