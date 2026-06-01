#! /bin/bash

#   Ouranos Janvier 2017      M. Giguere
#
#   Mise au point pour la version 1.4 de OURALIB


eval `cclargs \
     -sim ",,,," ",,,," "[nom de la run]" \
     -table ",,,," ",,,," "[nom de la table de gestion ]" \
     -temps ",,,," ",,,," "[identificateur temporel associe a une ligne de la table ]" \
     -transitdir ",,,," ",,,," "[acces aux archives ]" \
     -stsources ",,,," ",,,," "[transit, local, ou multi ]" \
     -working ",,,," ",,,," \
     -switch_tmpdir "" "" \
     -frq "an" "mois"  "[ si nous travaillons par mois ou par an]" \
     -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
    ++ $*`

######################################################################

set -aex

# test $debug = 'oui' && set -x
case ${debug} in
  oui ) option_verbose=' -v' ;;
  non ) option_verbose='' ;;
esac
######################################################################

jobname=`basename $0` ; banner $jobname

# On verifie si on utilise le slurm_tmpdir
if [[ -n "$switch_tmpdir" ]]; then
    rest="${working#/*/}"
    working="$SLURM_TMPDIR/$rest"
    echo "On utilise SLURM_TMPDIR"
    echo ${working}
fi


# temps format YYYYMM

old_temps=$temps
an=`echo $temps | cut -c 1-4`
mois=`echo $temps | cut -c 5-6`
ici=`pwd`

montmp=${ici}/out_para_stat_$$
touch $montmp

monthslist='01 02 03 04 05 06 07 08 09 10 11 12'


months=${monthslist}

if [ ${frq} = 'mois' ]
then
    months=${mois}
fi


#  for i in 01 02 03 04 05 06 07 08 09 10 11 12

for i in ${months}
do
    
    idtime=${an}${i}

    edite_table_post_prod.sh  -table $table -temps ${idtime} -statmens 999

    (post_prod_stat_mens.sh -sim $sim -table $table -temps "${idtime}" -stsources $stsources -working $working/statmens -transitdir $transitdir -debug $debug ||  echo "no_ok=${idtime}" >>${montmp}) &
done

wait


erreur=`cat $montmp | grep  no_ok | wc -l`


if [ "${erreur}" -ne 0 ]
then
    echo 'erreur dans para_stat_mens.sh'
    exit 6
fi

rm -f $montmp


for i in $months
do
    edite_table_post_prod.sh -table $table -temps ${an}$i -statmens 1   
done
echo fin 

######################################################################
echo " $jobname" 'se termine normalement'
