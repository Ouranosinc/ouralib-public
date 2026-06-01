#! /bin/sh

. .profile



# liste des run a surveiller
# chaque entree comprend un cd et un appel a surveille_table.sh
#
# exemple, pour surveiller la table table_toto dans le repertoire /toto/tata
# cd /toto/tata
# surveille_table_diag.sh -table toto

set -ax

sim=bbf
user=$USER
actif=oui
#queue_trad=lm
#queue_trad=xlm2
queue_trad=lm2
verifie_job_queue=1
#queue_trad=scalemp

######################################################################
# pour regler des probleme dans les scripts appeles par la suite et qui
# s'attende a la variable exp au lieu de sim
exp=$sim



initfile=/home/${user}/postprod/bbf/.ssh_profile_bbf

mon_prod=${user}
la_machine=guillimin
le_transit=/home/${user}/postprod/bbf/transit2
stsources=
tchunk=
lonchunk=
latchunk=
zchunk=

robordir=

######################################################################
# pour traduction
dirin=/home/$user/roule/bbf/Output/Samples
# sauvegarde des serie rpn ( si vide alors pas de sauvegarde) sur hera 
# ex:
#  sauve_serie_rpn='all'
#  sauve_serie_rpn='tas:tasmax:tasmin:ua:va:ps'
sauve_serie_rpn=''
#
# repertoire de travail en tmpdir  scratch ou ramdisk
working=scratch       

# entrepot temporaire avant d'envoyer le contenu dans le_transit
work_trad=/home/${user}/postprod/bbf/work

#
# fichier contenant les attibuts globaux que nous desirons utiliser pour la simulation
globattr=/home/${user}/postprod/${sim}/attributs_globaux_${sim}.dat

# repertoire de sauvegarde des fichiers  temporelles en format netcdf de facon temporaire

rep_archivage=/gs/project/qbc-452-aa/simclim/Archive
rep_archivage=/home/mgiguere12/postprod/ARCHIVES

stsources=transit

######################################################################

. ${initfile}

JOB_RAPid=${RAPid:-qbc-452-ae}

postdir=''

# debut travail aller chercher les fichiers de configuration sur le super-ordinateur

answ='nook'

if `ssh -o "BatchMode yes" ${usergui} ls >/dev/null 2>&1`
then
   answ='ok'
fi

remotedir=/home/$user/gemclim/v_3.3.3.1/Configs/bbf

if [ "$answ" = 'ok' ]
then

    for i in configexp.dot.cfg outcfg.out gemclim_settings.nml chunk_job.log
    do
	rsync -aruvl ${remotedir}/$i .
    done	
fi

. configexp.dot.cfg

# On ne prend PAS le RAPid  de configexp.dot.cfg ( seul. pour simul.

RAPid=${JOB_RAPid}

# fin de la copie des fichiers de config

sim=bbf


dirtable=/home/${user}/postprod/bbf
table=table_postprod_bbf


date
echo ----------------------------------------------------------------------
echo 'passe ici'

cat ${dirtable}/${table}

cd  ${dirtable}

echo ----------------------------------------------------------------------

# cd ${postdir}/${sim}

surveille_table_post_prod.sh -sim ${sim} -table $table -efface_original oui -actif ${actif} -debug oui -initfile ${initfile} -transitdir ${le_transit} -postdir ${postdir} -stsources ${stsources} -tchunk ${tchunk} -zchunk ${zchunk} -lonchunk ${lonchunk} -latchunk ${latchunk} -dirin ${dirin} -sauve_serie_rpn ${sauve_serie_rpn} -working ${working} -workdir ${work_trad} -globattr ${globattr} -rep_archivage ${rep_archivage}  -queue_trad $queue_trad -verifie_job_queue $verifie_job_queue -eponge 0
echo ----------------------------------------------------------------------
