#! /bin/sh

######################################################################
#
# AUTEUR
#
# M Giguere  Mai 2013
#
# script generant une table de job a faire avec le MRCC5 fait a partir du
# script genere_table_mrc.sh de S. Biner
#
# hypothese : Une run dure un mois.
#             
#
# sortie : un fichier nomme table_$nom_run qui pourra etre consulte
#          par le script surveille_table.sh
#
######################################################################
#
# clefs:
#   
# nom_run : nom generique de la serie de run (comme prepare parametres)
# mrcdate : date du debut de la premiere run de la table
# nb_mois : nombre de mois contenus dans la table
# debug : rend le script bavard (set -x)

#biner choix machine timing<<<
eval `cclargs \
      -nom_run ",,,," ",,,," "[nom de base de la serie de run]" \
      -mrcdate ",,,," ",,,," "[date (format=aaaammjjhh) de la premiere run de la serie}]" \
      -nb_mois ",,,," ",,,," "[nombre de run a mettre dans la table]" \
      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
      -machine_lance "guillimin" ",,,," "[machine qui fait lance_pilomrc]" \
      -machine_roule "guillimin" ",,,," "[machine qui roule le MRC]" \
      -machine_arch  "guillimin" ",,,," "[machine qui fait l'archivage]" \
      -timing "oui" "oui" "[si = oui, on veut une table de timing]" \
      ++ $*`
#biner choix machine>>>
#biner choix machineeval `cclargs \
#biner choix machine      -nom_run ",,,," ",,,," "[nom de base de la serie de run]" \
#biner choix machine      -mrcdate ",,,," ",,,," "[date (format=aaaammjjhh) de la premiere run de la serie}]" \
#biner choix machine      -nb_mois ",,,," ",,,," "[nombre de run a mettre dans la table]" \
#biner choix machine      -debug "non" "oui" "[si = oui, rend le script bavard (i.e. set -x)]" \
#biner choix machine      ++ $*`
#
######################################################################
#
set -ae
test $debug = 'oui' && set -x
#
######################################################################
# definition de fonction

# tire de prepare_parametres
# Defini la date du mois suivant
#   Entree   : date (aaaammjjhh)
#   Sortie   : date du mois suivant (aaaammjjhh)
#   appel    : mois_suivant date

mois_suivant ()
{
  date=$1
  aaaa=`echo $date | cut -c1-4`
  mm=`echo $date | cut -c5-6`
  jjhh=`echo $date | cut -c7-10`

  mm=`echo $mm | awk '{printf "%02d", $1 + 1}'`
  if [ $mm -gt 12 ] ; then
     mm=`echo $mm | awk '{printf "%02d", $1 - 12}'`
     aaaa=`echo $aaaa | awk '{printf "%0004d", $1 + 1}'`
  fi
  echo ${aaaa}${mm}${jjhh}
}

######################################################################
#------------------------------------------------------------------------------
jobname=`basename $0` ; echo $jobname debute
#------------------------------------------------------------------------------

#
# on verifie qu'il n'y a pas deja une table pour cette serie de run et
# on en genere l'entete
#
table=table_mrc_${nom_run}

if [ -r $table ] ; then
    echo PROBLEME
    echo il y a deja un fichier $table local
    exit 10
fi


entete='LANCE ROULE ARCH XFERT TRAD MAJ INFO'

echo $entete | awk '{\
    printf("TABLE GESTION MRC POUR SERIE : %s \n",nom_run) > table
# biner choix machine
    printf("       MACHINE:     %35s %35s %35s\n",machine_lance,machine_roule,machine_arch) >> table
    printf("         RUN        %10s%10s%10s%10s%10s%20s%10s\n","LANCE","ROULE",\
           "ARCH","XFERT","TRAD","MAJ","INFO") >> table
}' nom_run=$nom_run table=$table machine_lance=$machine_lance machine_roule=$machine_roule machine_arch=$machine_arch

#biner timing <<<
# on genere l'entete de la table de timing

if [ $timing = 'oui' ] ; then

	 if [ -r $table.timing ] ; then
		  echo probleme
		  echo il y a deja un fichier $table.timing local
		  exit 12
	 fi
	 
	 echo toto | awk '{ \
   printf("TABLE DE TIMING POUR SERIE %s \n",nom_run) > table_timing
   printf("         RUN        %20s%20s%20s%20s%20s%20s\n","LANCE_INI","LANCE_FINI",\
          "ROULE_INI","ROULE_FINI","ARCH_INI","ARCH_FINI") >> table_timing
   }' nom_run=$nom_run table_timing=$table.timing 

fi
#biner timing>>>

# boucle sur les mois

compteur=1
date=$mrcdate

while [ $compteur -le $nb_mois ] 
do

  run=${nom_run}_`gem_MM $date`

  # on ajoute la ligne associee a la run dans la table

  lance=0
  roule=0
  arch=0
  xfert=0
  trad=0
  maj=`date +%d/%m/%C%y' '%Hh%M`
  info=''

  echo bidon | awk '{ \
     printf ("%20s%10d%10d",run,lance,roule) >> table
     printf ("%10d%10d%10d%20s%10s\n",arch,xfert,trad,maj,info) >> table
     }' run=$run lance=$lance roule=$roule arch=$arch xfert=$xfert trad=$trad maj="$maj" info=$info table=$table 

  #biner timing< < <
  if [ $timing = 'oui' ] ; then
		echo bidon | awk '{ \
        printf("%20s\n",run) >> table_timing }' run=$run table_timing=$table.timing
  fi
  #biner timing>>>

  echo ajout de la ligne pour $run dans $table

  # incrementation du compteur et de la date du mois suivant
  
  compteur=` expr $compteur + 1`
  date=`mois_suivant $date`

done

######################################################################
echo " $jobname" 'termine normalement'
