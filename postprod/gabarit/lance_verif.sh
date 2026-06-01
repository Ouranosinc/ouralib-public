#! /bin/sh
set -ax



sim=XXX
reparchive=/home/XXXXX/postprod/Archive/

ici=`pwd`
cpus=1

time=3600


todo=verifie_archives_$sim

cat > $todo <<EOF
set -ax

cd $HOME/verifie

. .ssh_profile_verif


python verifie_archives.py --nom_sim $sim --rep_archive ${reparchive} | tee out_python_$sim.txt


python cherche_pdt_manquants.py --nom_sim $sim --rep_archive $reparchive


genere_script_verif.sh $sim $reparchive $HOME/verifie

echo
echo
echo termine

EOF

soumet $todo -cpus $cpus -t $time  -listing $ici

