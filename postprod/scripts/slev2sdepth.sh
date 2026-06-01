#! /bin/sh

# NOM:
#
# AUTEUR:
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
       -dirin ",,,," ",,,," \
       -fich ",,,," ",,,," \
       -dirout ",,,," ",,,," \
       -epaisseur ",,,," ",,,," \
       ++ $*`

set -e

if [ ! -d ${dirout} ] ; then
  mkdir -m 755 -p ${dirout}
fi


#inversion des niveaux
# mettre en netcdf 3  car bug sur beluga dans nco/4.6.6

#m ncks -3 $dirin/$fich $dirout/tmp2.nc
#m ncpdq --rdr=-lev $dirout/tmp2.nc $dirout/tmp.nc
#m rm $dirout/tmp2.nc


ncpdq --rdr=-lev $dirin/$fich $dirout/tmp_$$.nc




# lev devient sdepth
#modif pour faire la variable en meme temps

#ncrename -O -d lev,depth -v lev,depth  tmp.nc zzzz1.nc
ncrename -O -d lev,sdepth $dirout/tmp_$$.nc $dirout/zzzz1_$$.nc

rm $dirout/tmp_$$.nc

# preparation pour le calcul des profondeurs dans le sol

#cat >ligne<<EOF
#epais[\$depth]=0.0 ; 
#epais()={$epaisseur} ;
#EOF


cat >$dirout/ligne_$$<<EOF
epais[\$sdepth]={$epaisseur} ;
EOF

ncap2 -S $dirout/ligne_$$ $dirout/zzzz1_$$.nc $dirout/tmp2_$$


mv $dirout/tmp2_$$ $dirout/zzzz1_$$.nc

# nous faisons le calcul des profondeurs

cat >$dirout/INPUT_$$<<EOF
defdim ("bnds",2);

sdepth[\$sdepth]=0.0;
sdepth_bnds[\$sdepth,\$bnds]=0.0 ;

// initialisation
// deja defini     sdepth_bnds(0,0)=0.0 ;
// epais passe par ncaps -s  vecteur representant l'epaisseur de la couche (m) en partant du haut

sdepth_bnds(0,1)=epais(0) ;

*sz_idx=\$sdepth.size ;
for(*idx=1;idx<sz_idx;idx++)
   sdepth_bnds((idx),1)=sdepth_bnds((idx-1),1) + epais(idx);

*sz_idx=\$sdepth.size - 1  ;   
for(*idx=0;idx<sz_idx;idx++)
   sdepth_bnds((idx+1),0)=sdepth_bnds((idx),0) + epais(idx);

sdepth(:)= 0.5 * ( sdepth_bnds(:,1) + sdepth_bnds(:,0) ) ;

// menage attributs

sdepth@units="m";
sdepth@bounds="sdepth_bnds";
sdepth@standard_name = "sdepth";
sdepth@long_name = "sdepth";
sdepth@actual_range = { sdepth.min() , sdepth.max() } ;
sdepth@axis = "Z";
sdepth@positive = "down";
sdepthy@coordinate_defines = "point";
EOF

ncap2 -O -S $dirout/INPUT_$$ $dirout/zzzz1_$$.nc $dirout/tmp3_$$.nc
rm $dirout/zzzz1_$$.nc $dirout/INPUT_$$ $dirout/ligne_$$


# eliminer  la variable epais
ncks -O -x -v epais $dirout/tmp3_$$.nc $dirout/$fich
rm $dirout/tmp3_$$.nc


echo " $jobname " ' se termine normalement '

