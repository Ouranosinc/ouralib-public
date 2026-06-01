#! /usr/bin/python
#
# script qui s'assure que tout est ok pour partir une post_prod
#
import os
import sys
nom_job = sys.argv[0]
print('debut de ' + nom_job)

ici = os.path.abspath('.')
nom_sim = os.path.basename(ici)
user = os.environ['USER']

rep_work = '/home/' + user + '/roule/' + nom_sim + '/work'

# verifie que rep_work n'existe pas deja
print('verification absence de ' + rep_work)
if os.path.isdir(rep_work) :
    raise RuntimeError(rep_work, ' ne devrait pas exister')

# verifie que certains fichier clef sont bien present
rep_postprod =  '/home/' + user + '/postprod/' + nom_sim
l_fichiers = 'configexp.dot.cfg gemclim_settings.nml outcfg.out'.split()
l_fichiers.append('attributs_globaux_' + nom_sim + '.dat')
l_fichiers.append('.ssh_profile_' + nom_sim)

for fichier in l_fichiers :
    print('verification presence de ' + fichier)
    assert(os.path.isfile(rep_postprod + '/' + fichier))

print('fin normale de ' + nom_job)



