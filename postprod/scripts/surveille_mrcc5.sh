#!/bin/sh

set -ae

# si une job est a faire...

eval `cclargs \
      -run ",,,," ",,,," "[nom de base de la serie de run]" \
      -table  ",,,," ",,,," "[nom de la table a editer]" \
      -phase "entry" "entry" "[ quel phase est demande? Entry Model ou Arch? ]" \
      -rep_config ",,,," ",,,," \
      -rep_archiv "" "" \
      -machine "guillimin" "guillimin" "[machine qui fait le travail]" \
      -timing "oui" "oui" "[si = oui, on veut une table de timing]" \
      -debug "non" "oui" "[si = oui, ke script devient bavard ]" \
      ++ $*`

test $debug = 'oui' && set -x

input=${rep_config}/chunk_job.log


#exemple....   date --date='Thu Apr 11 01:08:42 EDT 2013' +"%D %Hh%M"
# donne comme table..		

# prendre entry(E) ou modele (M)et ensuite starting ou finishing du fichier

Entry=0
Model=0
Arch=0
Date=$mrcdate

JJ=`echo $phase| cut -c 1 | tr "a-z" "A-Z"`

# chercher ce qui est demander!

case $JJ in
    E|M)  Cherche=${run}_$Job ;;
    A)    Cherche=Adefinir ;;
    *)    exit 5 ;;
esac


mfile=./chunk_job_tmp_$$
cat $input | grep $Cherche > $mfile

# Si  chunk_job_tmp est vide alors pas debute alors E|M=0
# Si  chunk_job_tmp contient 1 ligne seulement alors il a debute
# 
# Si  chunk_job_tmp plus de 1 lignes alors prendre la derniere et analyse

TRY=1
JOB=0

if [ -s "$mfile" ]
then

   nbline=`cat $mfile | wc -l`

   JOB=1 
   DATE1=`head -1 $mfile| cut -f 6- -d' '`     

   if [ "${DATE1}" = 'ran in advance' ]
   then
       JOBE=''
   else
       JOBE=`date  --date="$DATE1" +"%d/%m/%y_%Hh%M"`
   fi

   if [ "$nbline" -eq 1 ]
   then
       if `cat $mfile | grep finished >/dev/null 2>&1`
       then
          JOB=2       
	  JOBF=''
       else

       :   # status: started   et rien de plus
 
       fi
  else
       if `tail -1 $mfile | grep finished >/dev/null 2>&1`
       then

	   JOB=2 # status de la job finished 
	   DATE2=`tail -1 $mfile| cut -f 6- -d' '`
	   JOBF=`date  --date="$DATE2" +"%d/%m/%y_%Hh%M"`
       else
	   TRY=`tail -1 $mfile | awk '{print $1}'`
       fi

   fi

fi

rm $mfile

# faire entete du fichier

echo 'run='$run
echo 'PHASE='$phase
echo 'TRY='$TRY
echo 'JOB='$JOB
echo 'DATE1='$JOBE
echo 'DATE2='$JOBF




if [ "${JJ}" = 'E' ]
then
    
    if [ "${JOB}" -eq '1' ]
    then
	
	serie_edite_table.sh -run $run -table $table -lance 999 -debug $debug -timing $timing    
    fi

    if [ "${JOB}" -eq '2' ]
    then
	serie_edite_table.sh -run $run -table $table -lance 1  -debug $debug -timing $timing    
    fi


fi

if [ "${JJ}" = 'M' ]
then
    
    if [ "${JOB}" -eq '1' ]
    then
	
	serie_edite_table.sh -run $run -table $table -roule 999 -debug $debug -timing $timing    
    fi

    if [ "${JOB}" -eq '2' ]
    then
	serie_edite_table.sh -run $run -table $table -roule 1 -debug $debug -timing $timing    
    fi


fi

