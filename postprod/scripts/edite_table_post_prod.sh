#! /bin/sh

######################################################################
# NOM:  EDITE_TABLE_POST_PROD.SH
# 
# AUTEUR: OURANOS JANVIER 2013 - HELENE COTE
#
# REVISIONS:
#
# DESCRIPTION:  script pour editer une table de post-production
#               automatisee de donnees climatiques simulees.
#               Les colonnes centrales de la table peuvent prendre
#               les valeurs suivantes
#                      0 : tache a faire
#                      1 : tache completee
#                    999 : tache en cours
#       
# APPEL:
#     table: (obligatoire) nom de la table a editer
#
#     temps: (obligatoire) Identificateur temporel de la forme
#            AAAA ou AAAMM correspondant a une ligne de la table
#  
#  extravar: (facultative avec les valeurs 0, 1 ou 999)
#            sert a modifier la valeur de la colonne
#            responsable de la gestion du calculs de variables
#            supplementaires via genere_var_extra.sh. 
#       
#  statmens: (facultative avec les valeurs 0, 1 ou 999)
#            sert a modifier la valeur de la colonne
#            responsable de la gestion du calculs des
#            statistiques mensuelles via post_prod_stat_mens.sh 
#       
#      arch: (facultative avec les valeurs 0, 1 ou 999)
#            sert a modifier la valeur de la colonne
#            responsable de l'archivage des divers fichiers issus
#            de la post-production via post_prod_archivage.sh 
#
#    debug: oui ou non pour rendre, au besoin, le scripts bavard
#           Defaut: non
#
#
# ENTREE
#
# SORTIE
# 
######################################################################
eval `cclargs \
      -table ",,,," ",,,," "[nom de la table a editer]" \
      -temps ",,,," ",,,," "[annee ou mois de la run a editer]" \
      -trad "" "" "[indicateur de traduction]" \
      -extravar "" "" "[indicateur de extravar]" \
      -statmens "" "" "[indicateur des statmens]" \
      -arch "" "" "[indicateur que la run est archivee]" \
      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
      ++ $*`

######################################################################
# Bloc de definition de fonction
#
######################################################################
# fonction edition
#    retourne 1 si la table est en edition par un autre script. retourne
#    0 sinon.  tire des scripts de NG et AP
#    entree : nom de la table dont on veut savoir l'etat
#----------------------------------------------------------------------
edition() {
    set -x
    table=$1
    touch ${table}.en_edition
    num_proc=`cat ${table}.en_edition`
    if [ -z "$num_proc" ] ; then
        #------------------------------------------------
	# la table est en edition par personne. 
        # on s'approprie le fichier ${table}.en_edition
        #------------------------------------------------
	num_proc=$$
	cat > ${table}.en_edition <<EOF
$$
EOF
    fi
    if [ $num_proc -eq $$ ] ; then
	sortie=0
    else
	sortie=1
    fi
    echo $sortie
}

######################################################################
# Debut du script
#---------------------------------------------------------------------
jobname=`basename $0` ; banner $jobname

set -ae
test $debug = 'oui' && set -x

#----------------------------------------------------
# on verifie que le fichier $table est bien lisible 
#----------------------------------------------------
if [ ! -f $table ] ; then
    banner probleme
    echo le fichier $table n est pas lisible
    exit 10
fi

#----------------------------------------------------
# on touche le fichier ${table}.en_edition et on met
# le numero de process du script s'il est vide
#----------------------------------------------------
touch ${table}.en_edition
test -s ${table}.en_edition || cat > ${table}.en_edition <<EOF
$$
EOF

#----------------------------------------------------
# on s'assure que la table n'est pas en edition par
#  un autre script
#----------------------------------------------------
table_en_edition=1
attente_tot=0
attente_limite=180
while [ $table_en_edition -eq 1 ] ; do
  attente=5
  table_en_edition=`edition $table`
  if [ $table_en_edition -eq 1 ] ; then
      echo table $table en edition, on attend 30 s
      sleep $attente
      attente_tot=`expr $attente_tot + $attente`
  else
      #---------------------------------------------------- 
      # on reverifie que la table n'est pas en edition
      # pour etre certain
      #----------------------------------------------------
      sleep 5
      table_en_edition=`edition $table`
  fi

  if [ $attente_tot -gt $attente_limite ] ; then
      banner probleme
      echo la table est en edition depuis trop longtemps
      exit 10
  fi
done

cat > ${table}.en_edition <<EOF
$$
EOF

#------------------------------------------------------
# on calcule le moment ou se fait la mise a jour
#-----------------------------------------------------
maj=`date +%d/%m/%C%y' '%Hh%M`

cat $table | awk '{
   if ($1 == temps ) {vtrad=$2 ; vextravar=$3 ; vstatmens=$4 ; varch=$5
      if (trad=="") {trad=vtrad}
      if (extravar=="") {extravar=vextravar}
      if (statmens=="") {statmens=vstatmens}
      if (arch=="") {arch=varch}
      printf("%20s%10s%10s%10s%10s",temps,trad, extravar,statmens,arch) > "table_bidon"
      printf ("%20s\n",maj) >> "table_bidon"
   }
}' temps=$temps trad=$trad extravar=$extravar statmens=$statmens arch=$arch maj="$maj"

#--------------------------------------------
# s'il y a des modifs a faire on les fait
#----------------------------------------------
if [ -s table_bidon ] ; then
    cat > cmd_sed_edit <<EOF
/$temps/s?.*$temps .*?`cat table_bidon`?
EOF

    cat $table | sed -f cmd_sed_edit > ${table}_nouv
    mv ${table}_nouv $table
    rm table_bidon cmd_sed_edit
fi

rm ${table}.en_edition

#---------------------------------------------------------------------
echo " $jobname" 'se termine normalement'
exit 0
