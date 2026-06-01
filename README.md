# ouralib-public
Bibliothèque de scripts et de programmes pour la création, la gestion et la distribution des simulations du MRCC par l'équipe de Simulations et analyses climatiques d'Ouranos (SAC).

# Structure du répertoire

## Dossiers communs:
- `bin`: Scripts et exécutables utiles pour tout le monde. Ce dossier ne devrait contenir que de très courts et simples scripts.
- `config`: Les fichiers nécessaires pour monter les environnements bash et python selon la machine et les tâches à faire.
- `data`: Fichiers de métadonnées pour les différentes variables du MRCC/SPS. Contient aussi le module python utile à la traduction de RPN vers NetCDF.

## Dossiers par types de tâches
Le reste des dossiers est divisé selon le type de tâche.

- `postprod` : Exécution des simulations MRCC sur le HPC.

 La structure de chaque dossier devrait être assez similaire:

- `README.md` : La documentation de ce qui se trouve dans le dossier et comment l'utiliser.
- `gabarit[-{tâche}]/`: Le ou les gabarits de workflow (cylc) pour la tâche spécifiée.
- `scripts/`: Les scripts, à ajouter dans le $PATH de l'environnement pour ce type de tâche. 
- `python/`: Les modules python à ajouter au paquet `ouralib`.
- `docs/`: De la documentation plus complète sur les outils de cette tâche. 
