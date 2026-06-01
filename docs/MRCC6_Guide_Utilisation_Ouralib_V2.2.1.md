# Guide d'utilisation pour simulation et post-production utilisant MRCC6 sur narval

## Post-Production d'une nouvelle simulation

La post-production effectue plusieurs opérations sur les résultats d'une simulation. Tout d'abord, elle effectue la traduction des fichiers RPN générés par le modèle vers des fichiers netCDF, par mois par variable. Ensuite, le calcul de variables secondaires et de bilans découlant des variables simulées par le modèle est effectué. Ensuite des statistiques mensuelles sont calculées. Finalement, les fichiers découlant de la post-production sont archivés et barrés afin de demeurer intact pour pouvoir effectuer la vérification qui s'assure qu'il ne manque pas de variable ou de pas de temps.

Pour faire la post-prod d'une nouvelle simulation, on commence par lui créer un dossier d'archive et un dossier pour notre simulation `sim`.

```
mkdir -p ~/postprod/Archive/sim
mkdir -p ~/postprod/sim
```

On clone ensuite le répertoire github d'ouralib

```
git clone git@github.com:Ouranosinc/ouralib-public.git
```

On copie les fichiers du gabarit de post-prod:

```
cp -rT ~/ouralib/postprod/gabarit/ ~/postprod/sim/
```

Ensuite, dans les gabarits, on doit s'assurer de remplacer les xxx par le nom de notre simulation, tant dans le nom des

fichiers de gabarits que dans les fichiers eux-mêmes. Voici une liste des changements à effectuer pour chaque fichier:

Dans le fichier`.ssh_profile_XXX`:

* Changer `XXX` dans le nom du fichier pour le nom de notre sim
* Assigner la variable `sim=XXX` pour le nom de notre sim

Dans le fichier `SURVEILLE_TABLE_POST_PROD_XXX.sh`:

* Changer `XXX` dans le nom pour le nom de notre sim
* Assigner la variable `sim=XXX` pour le nom de notre sim
* Assigner la variable `rep_archivage=/home/XXXXXX/postprod/Archive` pour `/home/[user]/postprod/Archive`
* S'assurer que les Offlines et les niveaux modèles sont activés ou non selon le besoin. Pour les activer, commenter la ligne `offline="` ou `modlev="`

> [!NOTE]
> On peut ne conserver qu'une seule fois les variables dans le `SURVEILLE_TABLE_POST_PROD_XXX.sh` de référence.

Dans le fichier `attributs_globaux_XXX.dat`:

* Changer `XXX` dans le nom pour notre sim
* Changer les GLOBAL ATTRIBUTES pour qu'ils correspondent à notre simulation et retirer les commentaires `# Généraux`, `# CORDEX` et `# Internes` une fois l'information mise à jour.

Pour le fichier `lance_genere_table_post_prod.sh`:

* Dans le fichier changer la ligne `. .ssh_profile_XXX` par `. .ssh_profile_sim`
* Dans la ligne d'appel à genere_table_post_prod.sh, remplacer `-nom_run XXX` par `-nom_run sim`, remplacer `-date_ini AAAAMMDD00` par la date de début souhaitée de la postprod et `-date_fin AAAAMMDD18` par la date de fin souhaitée.

Pour lancer la postprod, on se rend dans le répertoire associé à notre simulation et on exécute le script `lance_genere_table_post_prod.sh`:

```
cd ~/postprod/sim
lance_genere_table_post_prod.sh
```

Une fois l'exécution du script terminée, on devrait avoir généré la table de la postprod sous le nom `table_postprod_sim` on peut l'inspecter et s'assurer que tous les mois de notre simulation y sont présents. Ensuite, pour démarrer la postprod, on exécute le script `SURVEILLE_TABLE_POST_PROD_sim.sh`

Une fois la post-prod lancée, on peut regarder le fichier `table_postprod_sim` pour avoir un aperçu de la progression

de la post-prod. Dans le tableau, la colonne `TEMPS` indique les mois de notre simulation à traiter. La colonne `TRAD` indique la traduction des fichiers RPN en fichiers netCDF. La colonne `EXTRAVAR` indique le calcul des variables secondaires à partir des variables simulées par le modèle. La colonne `STATMENS` indique le calcul des statistiques mensuelles. La colonne `ARCH` indique l'archivage des variables. Chaque élément du tableau contient un code numérique; 1 indique que l'élément a été effectué sans problème. 0 indique que l'élément reste à faire. 999 indique qu'un problème est survenu dans la post-prod.

## Post-production d'une simulation qui en poursuit une autre
> [!NOTE]
> Pour cette section, on considérera une simulation simf qui débute en 201501 qui poursuit une simulation sim qui termine en 201412.

On effectue d'abord les mêmes étapes de configuration qu'à la section précédente. Ensuite, pour que notre postprod poursuive celle d'une autre simulation, trois étapes supplémentaires sont à faire. 

Premièrement, on fait un lien symbolique vers le fichier `sim_coeff_conv_eau_couches_sol.nc`:
```bash
ln -s ~/postprod/sim/sim_coeff_conv_eau_couches_sol.nc ~/postprod/simf/simf_coeff_conv_eau_couches_sol.nc
```

Deuxièmement, on doit copier les initfiles produits par la postprod de sim dans le dossier `work` de la postprod de simf:

```bash
mkdir -p ~/postprod/simf/work/initfiles/
cp ~/postprod/sim/work/initfiles/*20150100.nc ~/postprod/simf/work/initfiles/
```

Troisièmement, on crée un lien symbolique vers le fichier `TRAD_GEOP` de sim:

```bash
ln -s ~/postprod/sim/TRAD_GEOP ~/postprod/simf/TRAD_GEOP
```

Finalement on peut lancer notre nouvelle post-production en suivant les étapes de la section précédente.

### Repartir une post-prod de zéro

Dans le répertoire `~/postprod/sim`, on efface les fichiers suivants:

```
TRAD_GEOP

XXX_coeff_conv_couches_sol.nc
/work
```

Puis on relance avec `SURVEILLE_TABLE_POST_PROD_XXX.sh`

### Repartir la postprod pour un mois

Dans le répertoire `~/postprod/sim/work/` on efface les fichiers suivants:

```
work/config.dot.exp

work/gemclim_settings.nml

work/outcfg.out

work/TRAD_en_cours
```

On modifie la rangée correspondante au mois qu'on veut recommencer dans le `table_postprod_sim` en remplaçant les 1 et

les 999 par des zéros. Ensuite, on relance avec `SURVEILLE_TABLE_POST_PROD_XXX.sh`.

## Vérification

Une fois la post-production terminée, il faut effectuer une vérification afin de s'assurer que toutes les variables attendues sont présentes et qu'il ne manque pas de pas de temps dans les données.

Pour notre première vérification, on doit copier les scripts nécessaires dans notre dossier verifie que l'on a créé au préalable. Les scripts sont contenus dans le dossier de la version d'ouralib que l'on a utilisé pour la post-production

de notre simulation.

```
cp ouralib-public/postprod/scripts/{cherche_pdt_manquants.py,verifie_archives.py} ~/verifie/

cp ouralib-public/postprod/gabarit/{lance_verif.sh,.ssh_profile_verif} ~/verifie
```

Une fois les fichiers au bon endroit, on effectue les changements suivants pour ajuster les scripts à notre simulation:

Fichier `lance_verif`:

* Assigner la variable `sim=XXX` pour le nom de notre sim
* (si nécessaire) ajuster la variable `time` pour le temps d'exécution demandé

Une fois les ajustements faits, on peut lancer la vérification en exécutant le script `lance_verif.sh`

### Débarrer les archives
Une fois la tâche de vérification terminée, un script `debarre_sim_AAAA_BBBB.sh` sera généré. Lorsqu'éxécuté, le script débarre les archives pour les années qui ont été couvertes par la vérification. 
>[!IMPORTANT]
> Le script `debarre_sim_AAAA_BBBB.sh` est généré même si la vérification a identifiée des problèmes. Il faut l'exécuter uniquement si on est sûr que les archives peuvent être débarrées.

### Offlines et niveaux modèles
Pour rapatrier les offlines et les niveaux modèles, il faut s'assurer que leur répertoire respectif se trouve dans notre dossier d'archive. S'ils sont présent, ils seront rapatriés automatiquement.
## Effacer les fichiers

### Pendant la simulation pour les mois rapatriés
Une fois le courriel de Pascal-Borg confirmant que des mois on été rapatriés, on peut faire le ménage pour ces mois dans nos dossiers de post-prod.
#### Répertoire /postprod/sim:
* Garder les 2 années les plus récentes déjà transférées pour permettre à la vérification faite sur Narval de s'initialiser avec une série déjà validée. On peut effacer le reste des archives
* Transit: garder uniquement la dernière année vérifiée.
* Work: pour les initfiles, enlever les fichiers déjà transférés et vérifiés (sauf la dernière)

#### Répertoire ~/roule/sim:
* Restarts: Garder uniquement les mois de décembre des mois rapatriés
* Samples: Garder uniquement la dernière année qui a été rapatriée
* Offline: Garder uniquement la dernière année qui a été rapatriée

### Une fois la simulation complète terminée et rapatriée
#### Répertoire `~/postprod/sim/registre_table_postprod_sim/`
Faire un tarfile du répertoire `~/postprod/sim/registre_table_postprod_sim/` et le compresser:
```bash
tar -cvf registre_table_postprod_tst.tar ~/postprod/sim/registre_table_postprod_sim/
gzip registre_table_postprod_tst.tar
rm -rf ~/postprod/sim/registre_table_postprod_sim/
```
  
#### Répertoires `~/postprod/sim/transit2` et `~/postprod/sim/work`
On supprime le transit2 et le workdir
```bash
rm -rf ~/postprod/sim/transit2/
```
**ATTENTION!!** Il faut impérativement conserver les initfiles (`~/postprod/sim/work/initfiles`) du janvier de l'année suivant la fin de notre simulation (e.g. 201501) afin de poursuivre une simulation. Ceux-ci seront transférés dans le `~/postprod/sim/work/initfiles` de la nouvelle simulation avec le nouveau nom.
```bash
mv ~/postprod/sim/work/initfiles/*_2015010.nc ~/postprod/sim_future/work/initfiles/
rm -rf ~/postprod/sim/work
```

#### Répertoires `~/gem/v_5.1.1/Configs/sim` et ~/listings/narval
Le fichier `chunk_job.log` du répertoire `~/gem/v_5.1.1/Configs/sim` et le fichier `sim_AAAAMM_S` du répertoire `~/listings/narval/`doivent être conservés si la simulation sera poursuivie. Une fois ces fichiers déplacé dans un endroit sûr, on peut supprimer les listings de notre simulation.

#### Répertoire ~/roule/sim/Restarts
On garde un fichier Restart par décennie de simulation et on supprime les autres.
