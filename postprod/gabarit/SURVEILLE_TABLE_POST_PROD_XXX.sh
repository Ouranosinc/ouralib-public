#!/bin/sh

. $HOME/.profile

# M. Giguere
# MaJ Octobre 2019
# menage pour Beluga

# script de lancement de la postprod des simulations de GEMCLIM3.3.3 

# liste des run a surveiller
# chaque entree comprend un cd et un appel a surveille_table.sh
#
# exemple, pour surveiller la table table_toto dans le repertoire /toto/tata
# cd /toto/tata
# surveille_table_diag.sh -table toto

set -ax

sim=XXX
user=$USER
actif=oui

queue_trad=narval
verifie_job_queue=1


######################################################################
# pour regler des problemes dans les scripts appeles par la suite et qui
# s'attendent a la variable exp au lieu de sim

exp=$sim

initfile=/home/${user}/postprod/${sim}/.ssh_profile_${sim}

mon_prod=${user}
la_machine=narval
le_transit=/home/${user}/postprod/$sim/transit2
stsources=
tchunk=365
lonchunk=100
latchunk=100
zchunk=1

robordir=

######################################################################
# repertoire des fichiers pour traduction 

dirin=/home/${user}/roule/${sim}/Samples

# Liste des variables Offlines à conserver.
# pr sera renommé à PR0
offline='PR:FI:FB:HR:HU:TT:UU:VV:P0'

# SI on garde les niveaux modèles
modlev='oui'

# La ppostprod ne tiendra pas compte des variables pour SPS ou celles sorties sur les niveaux modele.
# si la variable est vide ou non definie
offline=''
modlev=''


#
# repertoire de travail en tmpdir  scratch ou ramdisk

# scratch compute canada   ( si grosse simulation, lscratch est "etroit")
working=/scratch/${user}/${sim}

# Switch pour utilisation du $SLURM_TMPDIR, si active les fichiers tmp sont effaces apres la job
switch_tmpdir='oui'

# entrepot temporaire avant d'envoyer le contenu dans le_transit
work_trad=/home/${user}/postprod/${sim}/work

#
# fichier contenant les attibuts globaux que nous desirons utiliser pour la simulation
globattr=/home/${user}/postprod/${sim}/attributs_globaux_${sim}.dat

# repertoire de sauvegarde des fichiers  temporelles en format netcdf de facon temporaire

rep_archivage=/home/XXXXXX/postprod/Archive

# granularite de la postprod (mois /an)
# Si an alors hypothese: les simulations debute en janvier
frq=mois
stsources=transit

######################################################################



. ${initfile}


postdir=''

# debut travail aller chercher les fichiers de configuration sur le super-ordinateur


sim=$sim
remotedir=/home/${user}/gem/v_5.1.1/Configs/$sim
dirtable=/home/${user}/postprod/$sim
table=table_postprod_$sim

cd  ${dirtable}

# copie des fichiers de config
# pour GEM5.1.1

for i in configexp.cfg outcfg.out gem_settings.nml chunk_job.log
do
    rsync -aruvl ${remotedir}/$i .
done	


. ./configexp.cfg

# Dans le cas ou RAPid est defini dans le fichier configexp.cfg
RAPid=$(cat ${HOME}/.Account)


date
echo ----------------------------------------------------------------------
echo 'debut de surveille_table_post_prod.sh'

cat ${dirtable}/${table}



echo ----------------------------------------------------------------------




surveille_table_post_prod2.sh -sim ${sim} -table $table -efface_original oui -actif ${actif} -debug oui -initfile ${initfile} -transitdir ${le_transit} -postdir ${postdir} -stsources ${stsources} -tchunk ${tchunk} -zchunk ${zchunk} -lonchunk ${lonchunk} -latchunk ${latchunk} -dirin ${dirin} -offline ${offline} -modlev ${modlev} -working ${working} -switch_tmpdir ${switch_tmpdir} -workdir ${work_trad} -globattr ${globattr} -rep_archivage ${rep_archivage}  -queue_trad $queue_trad -verifie_job_queue $verifie_job_queue -eponge 0 -machine $queue_trad

echo ----------------------------------------------------------------------
