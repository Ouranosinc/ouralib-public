#! /bin/sh

sim=$1
reparchive=$2
work_verif=$3

# Obtenir liste de mois et annee qui sont verifies
annee=$(grep -A1 'mois et annee verifie' ${work_verif}/out_python_${sim}.txt| tail -n1)
annee=($annee)
echo "ANNEE LIST ${annee}"

mois=$(grep -A2 'mois et annee verifie'  ${work_verif}/out_python_${sim}.txt| tail -n1)
mois=($mois)
echo "MOIS LIST ${mois}"

# Generer fichier pour debarrer archive
cat > ${work_verif}/debarre_${sim}_${annee[0]}_${annee[@]: -1}.sh <<EOF
#! /bin/sh

# Script pour debarer archives
archive_dir="$reparchive$sim"
mois=(${mois[@]})
annee=(${annee[@]})

for a in "\${annee[@]}"; do
    dir_se="\${archive_dir}/series/\$a"
    if [ -d "\${dir_se}" ]; then
        echo "Debarre \${dir_se}"
        chmod 755 -R \${dir_se}
    else
        echo "\${dir_se} introuvable"
    fi
done

for m in "\${mois[@]}"; do
    dir_sm="\${archive_dir}/stat/\${m}"
    if [ -d "\${dir_sm}" ]; then
        echo "Debarre \${dir_sm}"
        chmod 755 -R \${dir_sm}
    else
        echo "\${dir_se} introuvable"
    fi
done

EOF
chmod 755 debarre_${sim}_${annee[0]}_${annee[@]: -1}.sh
rm -rf ${work_verif}/out_python_${sim}.txt
