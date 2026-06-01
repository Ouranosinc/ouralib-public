#!/bin/sh

set -ae

# si une job est a faire...

eval `cclargs \
      -run ",,,," ",,,," "[nom de base de la serie de run]" \
      -table  ",,,," ",,,," "[nom de la table a editer]" \
      -rep_config ",,,," ",,,," \
      -rep_archiv "" "" \
      -machine "guillimin" "guillimin" "[machine qui fait le travail]" \
      -timing "oui" "oui" "[si = oui, on veut une table de timing]" \
      -debug "non" "oui" "[si = oui, ke script devient bavard ]" \
      ++ $*`

test $debug = 'oui' && set -x

input=${rep_config}/configexp.dot.cfg

Arch=0

#nous allons verifier si le repertoire Samples contient au moins 1 fichier dm, 1 dp et 1 pm
# et le repertoire listing!

# 
JOB=0

. $input

nbdm=`ssh $machine ls ${CLIMAT_archdir}/Samples/$run/dm\* 2>/dev/null | wc -l`
nbdp=`ssh $machine ls ${CLIMAT_archdir}/Samples/$run/dp\* 2>/dev/null | wc -l`
nbpm=`ssh $machine ls ${CLIMAT_archdir}/Samples/$run/pm\* 2>/dev/null | wc -l`

if [ $nbdm -gt 0 -a   $nbdp -gt 0 -a  $nbpm -gt 0  ]
then
   echo 'Les 3 fichiers sont  presents'
   JOB=999
fi


filelistings="${CLIMAT_archdir}/Listings/listings_${run}.zip"
nbpm=`ssh $machine ls ${CLIMAT_archdir}/Listings/listings_${run}.zip 2>/dev/null | wc -l`

if [ "$JOB" -eq 999 -a "$nbpm" -gt 0 ]
then
   JOB=1
fi


if [ "${JOB}" -eq '1' ]
then
    
    serie_edite_table.sh -run $run -table $table -arch 1 -debug $debug -timing $timing    
fi

if [ "${JOB}" -eq '999' ]
then
    serie_edite_table.sh -run $run -table $table -arch 999  -debug $debug -timing $timing    
fi

echo termine

