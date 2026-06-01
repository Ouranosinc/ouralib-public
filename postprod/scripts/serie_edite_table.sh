#! /bin/sh

######################################################################
#
# AUTEUR 
# 
# S. Biner sept 2002
#
# REVISIONS:
#           S Biner mars 2004         ajout timing
#
# script pour editer une table
# 
######################################################################
#
# clefs:
#
# table : nom de la table a surveiller
# debug : rend le script bavard (set -x)
# run : nom de la run dont on veut modifier un ou des parametres
# les autres clefs designent la valeur a donner a une colonne designee
#     par la clef pour la run

#biner timing < < <
eval `cclargs \
      -table ",,,," ",,,," "[nom de la table a editer]" \
      -run ",,,," ",,,," "[nom de la run a editer]" \
      -lance "" ",,,," "[indicateur de lancpilomrc]" \
      -roule "" ",,,," "[indicateur que le modele tourne]" \
      -trad "" ",,,," "[nombre total de tranches a faire]" \
      -arch "" ",,,," "[indicateur que la run est archivee]" \
      -xfert "" ",,,," "[indicateur que la run est diagnostiquee]" \
      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
      -timing "non" "oui" "[si = oui, on va editer la table de timing]" \
      ++ $*`

#biner>>>
#biner timing eval `cclargs \
#biner timing      -table ",,,," ",,,," "[nom de la table a editer]" \
#biner timing      -run ",,,," ",,,," "[nom de la run a editer]" \
#biner timing      -lance "" ",,,," "[indicateur de lancpilomrc]" \
#biner timing      -roule "" ",,,," "[indicateur que le modele tourne]" \
#biner timing      -fini "" ",,,," "[nombre de tranche completees]" \
#biner timing     -tot "" ",,,," "[nombre total de tranches a faire]" \
#biner timing      -bombes "" ",,,," "[nombre de bombes]" \
#biner timing      -arch "" ",,,," "[indicateur que la run est archivee]" \
#biner timing      -diag "" ",,,," "[indicateur que la run est diagnostiquee]" \
#biner timing      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
#biner timing      ++ $*`

#
######################################################################
#
#
######################################################################
# definition de fonction

# fonction edition
# retourne 1 si la table est en edition par un autre script. retourne
# 0 sinon.  tire des scripts de NG et AP
# entree : nom de la table dont on veut savoir l'etat

edition() {
#    set -x
    table=$1
    touch ${table}.en_edition
    num_proc=`cat ${table}.en_edition`
    if [ -z "$num_proc" ] ; then
	# la table est en edition par personne. on se s'approprie du
	# fichier ${table}.en_edition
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
#------------------------------------------------------------------------------
jobname=`basename $0` ; echo  $jobname debute
#------------------------------------------------------------------------------
set -ae
test $debug = 'oui' && set -x


# on verifie que le fichier $table est bien lisible 

if [ ! -f $table ] ; then
    echo probleme
    echo le fichier $table n est pas lisible
    exit 10
fi

#biner timing <<<
# si on veut du timing, on verifie que $table.timing est lisible

if [ $timing = 'oui' ] ; then
	 if [ ! -f $table.timing ] ; then
		  echo probleme
		  echo le fichier $table.timing n est pas lisible
		  exit 10
	 fi
fi
#biner timing>>>

# on touche le fichier ${table}.en_edition et on met le numero de
# process du script s'il est vide

touch ${table}.en_edition
test -s ${table}.en_edition || cat > ${table}.en_edition <<EOF
$$
EOF

# on s'assure que la table n'est pas en edition par un autre script

table_en_edition=1
attente_tot=0
attente_limite=60
while [ $table_en_edition -eq 1 ] 
do
  attente=5
  table_en_edition=`edition $table`
  if [ $table_en_edition -eq 1 ] ; then
      echo table $table en edition, on attend 30 s
      sleep $attente
      attente_tot=`expr $attente_tot + $attente`
  else
      # on reverifie que la table n'est pas en edition pour etre certain
      sleep 5
      table_en_edition=`edition $table`
  fi

  if [ $attente_tot -gt $attente_limite ] ; then
      echo probleme
      echo la table est en edition depuis trop longtemps
      exit 10
  fi

done

cat > ${table}.en_edition <<EOF
$$
EOF

# on calcule la mise a jour

maj=`date +%d/%m/%Y' '%Hh%M`

cat $table | awk '{
   if ($1 == run ) {vlance=$2 ; vroule=$3 ; 
      varch=$4 ; vxfert=$5 ; vtrad=$6
      if (lance=="") {lance=vlance}
      if (roule=="") {roule=vroule}
      if (arch=="") {arch=varch}
      if (xfert=="") {xfert=vxfert}
      if (trad=="") {trad=vtrad}
      printf("%20s%10s%10s",run,lance,roule) > "table_bidon"
      printf ("%10s%10s%10s%20s%10s\n",arch,xfert,trad,maj,info) >> "table_bidon"
   }
}' run=$run lance=$lance roule=$roule arch=$arch xfert=$xfert trad=$trad maj="$maj"

# s'il y a des modifs a faire on les fait

if [ -s table_bidon ] ; then
    cat > cmd_sed_edit <<EOF
/$run/s?.*$run .*?`cat table_bidon`?
EOF

    cat $table | sed -f cmd_sed_edit > ${table}_nouv
    mv ${table}_nouv $table
    rm table_bidon cmd_sed_edit

fi

#biner timing < < <
# on edite la table de timing s'il y a lieu
if [ $timing = 'oui' ] ; then
	 
	 # on fait une copie des vieilles valeurs de timing

	 ligne=`cat $table.timing | awk '{if($1 == run){printf("%20s",$0)}}' run=$run`

	 lance_ini=`echo "$ligne" | cut -c21-40`
	 lance_fini=`echo "$ligne" | cut -c41-60`
	 roule_ini=`echo "$ligne" | cut -c61-80`
	 roule_fini=`echo "$ligne" | cut -c81-100`
	 arch_ini=`echo "$ligne" | cut -c101-120`
	 arch_fini=`echo "$ligne" | cut -c121-140`

	 test  -n "$lance_ini"  || lance_ini='vide'
	 test  -n "$lance_fini" || lance_fini='vide'
	 test  -n "$roule_ini"  || roule_ini='vide'
	 test  -n "$roule_fini" || roule_fini='vide'
	 test  -n "$arch_ini"   || arch_ini='vide'
	 test  -n "$arch_fini"  || arch_fini='vide'

	 # calcul de la date et heure
	 maj=`date +%d/%m/%Y_%Hh%M | awk '{printf("%20s",$1)}'`

	 # partie lance
	 if [ -n "$lance" ] ; then
		  if [ $lance -eq 999 ] ; then
		  # on vient de partir le lance
				lance_ini=$maj
				lance_fini='vide'
		  elif [ $lance -eq 1 ] ; then
		  # on vient de finir le lance
				lance_fini=$maj
		  fi
	 fi

	 # partie roule
	 fini=`cat $table | awk '{if($1 == run) {print $4}}' run=$run` 
	 tot=`cat $table | awk '{if($1 == run) {print $5}}' run=$run ` 
	 if [ -n "$roule" ] ; then
		  if [ $roule -eq 999 -a $fini -eq 0 ] ; then
		  # on vient de commencer la run
				roule_ini=$maj
				roule_fini='vide'
###		  elif [ $roule -eq 0 -a $fini -eq $tot ] ; then
		  # on vient de finir la run
# on ecrit chaque fois qu'une tranche fini
		  elif [ $roule -eq 0 ] ; then
				# on vient de finir une tranche
				roule_fini=$maj
		  fi
	 fi

	 # partie arch
	 if [ -n "$arch" ] ; then 
		  if [ $arch -eq 999 ] ; then
		  # on vient de debuter l'archivage
				arch_ini=$maj
				arch_fini='vide'
		  elif [ $arch -eq 1 ] ; then
		  # on vient de finir l'archivage
				arch_fini=$maj
		  fi
	 fi

	 
	 # on met la table de timing a jour si necessaire

	 if [ "$lance_ini" = "$maj" -o "$lance_fini" = "$maj" -o \
	    	"$roule_ini" = "$maj" -o "$roule_fini" = "$maj" -o \
	    	 "$arch_ini" = "$maj" -o  "$arch_fini" = "$maj" ] ; then \

		  # on batit la nouvelle ligne
		  nouv_ligne=`echo $run $lance_ini $lance_fini $roule_ini $roule_fini \
                    $arch_ini $arch_fini | awk '{ \
                           for (i=1;i<=NF;i++){
                           if ($i!="vide") { printf("%20s",$i) } \
                           else { printf("                    ")} \
                           }}'`

		  cat > cmd_sed_timing <<EOF
/$run/s?.*$run.*?$nouv_ligne?
EOF
		  sed -f cmd_sed_timing $table.timing > $table.timing_n
		  mv $table.timing_n $table.timing
		  rm cmd_sed_timing

	 fi
fi
#biner timing>>>

#MG cat ${table}.en_edition

rm ${table}.en_edition


######################################################################
echo " $jobname" 'termine normalement'

