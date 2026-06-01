#! /bin/sh

# appel :  ./unpack_netcdf.sh -var tas -filein tas.nc -fileout zzzz_t1
#
# pre-requis: cclargs (outil armn)  cdo et nco

# script pour unpacker les champs netcdf si ncpdq ne le fait pas correctement.

set -ax

eval `cclargs \
     -var ,,,, ,,,,\
     -filein ,,,, ,,,, \
     -fileout  ,,,, ,,,, \
     ++ $*`

set -e

# 

# unpack la variable de $filein
cdo -b f32 copy ${filein} tmp_$$


# extraction de la variable et des dimensions spatiales du fichier unpacked produit
ncks -O -C -v time,$var  tmp_$$ $$_aaa
rm tmp_$$
ncrename -O -h -d y,rlat  $$_aaa
ncrename -O -h -d x,rlon  $$_aaa
            
# xtraction de $filein du reste de l'information (complement)
ncks -O -x -v time,$var ${filein} $$_bbb
            
            
# Jonction de l'information
ncks -A  $$_aaa  $$_bbb

rm $$_aaa     
mv $$_bbb ${fileout}

echo termine

