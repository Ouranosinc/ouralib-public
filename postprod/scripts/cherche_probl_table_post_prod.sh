#! /bin/sh

# NOM: CHERCHE_PROBL_TABLE_POST_PROD.SH
#
# AUTEUR: OURANOS, JANVIER 2013 - Helene Cote
#
# REVISIONS
#
# DESCRIPTION: Variante du script cherche_probl_table.sh
#              de S. Biner (sept 2002) adapte a la chaine
#              de post-production des sorties de modele regional.
#
#              Script qui verifie dans une table les job qui
#              roulent dans les colonnes
#              EXTRAVAR, STATMENS, et ARCHIVAGE.
#
#              Si les scripts associes a ces job ne semblent
#              pas rouler sur la machine attendue, le script
#              avertit l'usager a l'ecran. Le script envoie
#              egalement un email a $USER la premiere fois que
#              le probleme est constate et il envoie aussi
#              un rappel a une frequence definie par la 
#              clef freq_avis.
#
# HYPOTHESES
#
# APPEL:   table : Obligatoire. Nom de la table a surveiller
#
#        machine : serveur sur lequel de la chaine de post-production est geree et 
#                  ou les jobs sont executes
#                  Defaut: medee
#
#      freq_avis : frequence a laquelle on envoit un courriel pour
#                  rappeler l'usager qu'il y a un probleme
#                  Defaut: 10
#
# ENTREE:
#
# SORTIE:
#
######################################################################
set -a

eval `cclargs \
      -sim ",,,," ",,,," "[nom de la simulation]" \
      -table ",,,," ",,,," "[nom de la table a consulter]" \
      -machine "medee" "medee" "[indique sur quelle machine on fait les jobs]" \
      -freq_avis "10" "10" "[frequence a laquelle on envoi un rappel par courriel]" \
      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
      ++ $*`

######################################################################
set -e
test $debug = 'oui' && set -x

set -x


######################################################################
# Bloc de definition de fonction
#
#  Fonction roule
#  qui retourne "0" par defaut mais qui retourne "1" si un process contenant
#  "job" et "sim" et "temps"  roule sur "machine"

roule() {
job=$1
sim=$2
temps=$3
machine=$4
sortie=0

#sortie=`ps -ef | grep $job | grep ${sim} | grep ${temps} | grep -v grep | wc -l `
sortie=` squeue -o "%.50j" -u $USER | grep $job | grep ${sim} | grep ${temps} | wc -l `

test $sortie -ge 1 && sortie=1
echo $sortie
}

# Fin de bloc de definition de fonction
######################################################################

jobname=`basename $0` ; banner $jobname

#------------------------------------------------------------------------------
# on verifie que le fichier $table est bien lisible 
#------------------------------------------------------------------------------
if [ ! -f $table ] ; then
    banner probleme
    echo le fichier $table n est pas lisible
    exit 10
fi

#------------------------------------------------------------------------------
# on cherche la liste des jobs qui sont supposees rouler et on la met
# dans le fichier .job_a_verifier
#------------------------------------------------------------------------------
test -r .job_a_verifier && rm .job_a_verifier
tail --line=+2 $table | awk 'BEGIN{compteur=1} 
   { 
   # on garde l entete
   if (compteur == 1) {split($0,entete) }
       for (i=1; i<=NF ; i++) {
            if ( $i == 999 ) {printf("%s %s\n",$1,entete[i]) >> fichier}
       }
   compteur++
}' fichier=".job_a_verifier"

#------------------------------------------------------------------------------
# on passe a travers le fichier .job_a_verifier et on verifie chaque
# job. Si une job devrait rouler et ne le fait pas, on l'ajoute au
# fichier .job_probleme_$table. Si c'est la premiere fois ou un
# multiple de freq_avis que la job est ajoutee dans le fichier
# .job_probleme_$table on avise l'usager par mail
#------------------------------------------------------------------------------
if [ -s .job_a_verifier ] ; then
    nb_verification=`cat .job_a_verifier | wc -l`
    compteur=1
    while [ $compteur -le $nb_verification ]
    do
       #---------------------------------------------------
       # on trouve la run et la job qui sont supposes rouler
       #---------------------------------------------------
       cat > cmd_sed_prbl <<EOF
${compteur}p
EOF

       ligne=`cat .job_a_verifier | sed -n -f cmd_sed_prbl `
       rm cmd_sed_prbl
       temps=`echo $ligne | cut -f1 -d' '`
       job=`echo $ligne | cut -f2 -d' '`

       #-----------------------------------------        
       # on verifie que ca roule bien sur $machine
       #-----------------------------------------        
       case $job in 
	   EXTRAVAR) 
	       sortie=`roule post_prod_var_extra $sim $temps $machine` ;;
	   STATMENS)
	       sortie=`roule post_prod_stat_mens $sim $temps $machine` ;;
	   ARCHIVAGE)
	       sortie=`roule post_prod_archivage $sim $temps $machine` ;;
       esac
      
       #---------------------------------------------------
       # s'il y a probleme on avise avec un echo et on met une trace
       # dans le fichier .problemes_${table}
       #---------------------------------------------------
       if [ "$sortie" = '0' ] ; then
	   echo "**********************************************************************"
	   banner probleme 
	   echo "il semble y avoir un probleme avec la job $job sur la run $sim $temps"
	   echo "$run $job" >> .problemes_${table}
	   echo "**********************************************************************"
	   sleep 5
       fi

       #---------------------------------------------------
       # on compte le nombre de fois que job est dans le fichier
       # .problemes_${table}
       #---------------------------------------------------
       declare -i nb=0

       nb=`cat .problemes_${table} | grep $sim | grep $temps | grep $job | wc -l`

       #--------------------------------------------------- 
       # si c'est la premiere fois on avise l'usager par mail
       #---------------------------------------------------
       if [ $nb -eq 1 ] ; then
	   cat > message <<EOF
subject : AVIS : probleme job $job de run $sim $temps
ATTENTION PREMIER AVIS
il y a un probleme avec la job $job de la run $sim $temps
EOF
	   mail $USER < message
	   rm message
       fi

       #---------------------------------------------------
       # si c'est un nombre de fois multiple de freq_avis on avise
       # l'usager par mail
       #---------------------------------------------------


#       if [ $nb -gt 0 -a $nb%$freq_avis -eq 0 ] ; then
#	   cat > message <<EOF
#subject : RAPPEL : probleme job $job de run $sim $temps
#ATTENTION RAPPEL
#il y a un probleme avec la job $job de la run $sim $temps
#EOF
#	 mail $USER < message
#	 rm message
#       fi

       compteur=`expr $compteur + 1`
    done
    rm .job_a_verifier
fi

######################################################################
echo " $jobname" 'se termine normalement'
