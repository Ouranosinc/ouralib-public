# Guide PR Github

### Qu'est-ce qu'une demande de tirage / Pull Request (PR)?
Selon la documentation de [github](https://docs.github.com/fr/pull-requests/collaborating-with-pull-requests/proposing-changes-to-your-work-with-pull-requests/about-pull-requests),
_une demande de tirage est une demande de fusion d’une série de modifications d’une branche à une autre. 
Dans une demande de tirage, les collaborateurs peuvent examiner et discuter de l’ensemble proposé de modifications avant
d’intégrer les modifications dans la base de code principale. Les demandes de tirage affichent les différences, ou 
diffs, entre le contenu de la branche source et le contenu de la branche cible._

Les PR sont donc utiles pour s'assurer que les changements au code sont bien documentés et disctués avant qu'ils soient 
incorporés et qu'ils causent potentiellement des erreurs. De façon générale, les étapes pour ajouter du code sont les 
suivantes:

1. Créer une copie du répertoire dans lequel on veut effectuer des changements.
2. Créer une branche dans notre copie dédiée à nos changements.
3. Effectuer les changements dans notre branche.
4. Pousser notre nouvelle branche vers le répertoire d'origine.
5. Incorporer nos changements dans la base de code à l'aide d'une PR.

### Créer une copie du répertoire pour le développement
Si l'on prévoit contribuer au développement d'ouralib, on se crée d'abord une copie locale du répertoire qu'on pourra 
utiliser pour tous nos futurs changements à implémenter.

```
git clone git@github.com:Ouranosinc/ouralib-public.git
```

Ainsi, la copie que l'on a faite ci-haut sert à faire le développement de Ouralib et on peut donc s'en servir pour tester
et développer nos changements.

### Faire des changements au code avec une Pull Request
Dans cet exemple, on veut ajouter un fichier .dat dans la postprod d'ouralib. En suivant les étapes décrites plus haut, 
on est rendu à l'étape de créer une branche pour incorporer nos changements. Avant de créer la branche, on se déplace 
dans notre copie du répertoire et on s'assure d'avoir une copie qui est à jour.
```
cd ~/ouralib-public
git pull
git checkout -b ajout-dat
```
La commande `git pull` va chercher les derniers changements du répertoire en ligne d'ouralib. Il est 
coutume de faire `git pull` avant de créer notre branche afin de s'assurer d'avoir la copie la plus récente possible. 
Ici notre branche s'appelle `ajout-dat`, en faisant la commande `git checkout -b`, on crée la branche et on se déplace 
sur celle-ci. Il est coutûme de garder le nom des branches simples et court.
On peut ensuite effectuer les changements désirés au code, dans cet exemple l'ajout d'un fichier .dat:
```
cd data
touch nouv.dat
** autres instructions pour l'ajout du nouv.dat***
```
Une fois nos modifications effectuées, on devrait voir que Git a suivi les fichiers qui ont été modifiés en faisant:
```
git status
```
Les fichiers modifiés/ajoutés/supprimé devraient être affiché sous _untracked files_. Pour ajouter nos changements à 
notre branche, il faut les enregistrer à l'aide de commits. Les commits sont comme une capture d'écran du répertoire de 
code dans l'état où il se trouve au moment du commit. Avant de faire notre commit, il faut donc inclure les fichiers 
qu'on veut mettre dans le commit. Pour se faire on exécute la commande:

```
git add nouv.dat
```

On peut aussi faire `git add -A` pour ajouter tous les fichiers qui auraient été modifiés en même temps. En faisant 
encore une fois `git status`, on peut voir que nos fichiers sont maintenant sous _Changes to be commited_. On peut donc 
faire notre commit pour ajouter nos changements à notre branche:
```
git commit -m 'Ajout nouv.dat'
```
Chaque commit doit contenir un court message indiquant le changement qui est ajouté. Lorsqu'on travaille avec git, on 
peut faire plusieurs commits sur notre branche avant que celle-ci soit prête à être intégrée à la base de code. Pour cet 
exemple, un seul commit est nécessaire et on est donc prêt à pousser notre branche vers la base de code d'origine. Pour 
y arriver, on utilise la commande `git push`:
```
git push --set-upstream origin ajout-dat
```
Ici, notre branche `ajout-dat` est une branche locale. Le répertoire github d'ouralib en ligne ne connait pas son 
existence. Pour ajouter notre branche au répertoire d'ouralib, on utilise la clé `--set-upstream`. `upstream` désigne le 
répertoire github qui est la source de notre copie locale. Par défaut, `upstream` a le nom `origin`.
Une fois la commande `git push` effectuée, on devrait voir qu'une branche `ajout-dat` a été crée sur le github Ouralib 
et que _Branch 'ajout-dat' set up to track remote branch 'ajout-dat' from origin_. Ce message nous indique que notre 
branche locale `ajout-dat` est maintenant synchronisée à la branche `ajout-dat` sur le répertoire en ligne d'ouralib.

Puisqu'on a ajouté nos changements à notre branche et qu'on a ajouté notre branche au répertoire en ligne d'Ouralib, on 
est maintenant prêt à créer notre Pull Request pour incorporer nos changements dans la base de code d'ouralib. Pour se 
faire, on se rend sur le [github d'ouralib](https://github.com/Ouranosinc/ouralib).
Une fois sur la page d'acceuil, il est possible que l'on voie directement un message nous indiquant que notre branche a 
reçu des nouveaux changements, sur ce message, on peut cliquer directement sur le bouton _Compare & pull request_ pour 
créer notre PR. S'il n'y a pas de message, on sélectionne simplement notre branche dans le menu défilant sous _master_. 
Une fois sur notre branche, on sélectionne le bouton compare, puis le bouton Pull request.

On remplit notre PR en lui donnant un titre conscis et une description. Il est possible et recommandé d'assigner 
quelqu'un pour réviser notre PR. On peut mentionner d'autres membres du gituhb avec `@`. On peut aussi mentionner des 
_issues_ ou d'autre PR à l'aide de leur numéro unique au répertoire à l'aide d'un `#`, p.ex. _Cette PR règle le problème 
mentionné dans l'issue #4_. Les liens se feront automatiquement vers les autres PR/Issues du répertoire et ça permettra 
de rendre notre PR plus claire.

### Contribuer à une PR
La procédure pour contribuer à une PR existante est similaire à celle pour en ouvrir une nouvelle. Ici, on utilise une 
continuation de l'exemple précédent où la PR a été ouverte par une autre personne et on doit y contribuer. Premièrement, 
on se déplace dans notre copie du répertoire et on s'assure que notre copie est à jour:
```
cd ~/ouralib-public
git pull
```
En faisant `git pull`, on s'assure d'avoir les plus récents changements. Ensuite, on peut se placer sur la branche qui 
contient les changements que la PR tente d'intégrer dans la base de code.

```
git checkout ajout-dat
```
On remarque ici que l'on n'a pas besoin d'ajouter la clé `-b` puisque la branche `ajout-dat` existe déjà sur le
répertoire en ligne d'ouralib. Maintenant que l'on est sur la branche `ajout-dat` on peut faire des commits 
pour ajouter nos changements. La procédure est la même; on effectue les changements, on _stage_ les changements et on 
effectue les commits:
```
vi nouv.dat
*modifications*
git add nouv.dat
git commit -m 'Ajout details nouv.dat'

vi script.sh
*modifications*
git add script.sh
git commit -m 'Ajout de nouv.dat a script.sh'
```
Une fois nos changements ajoutés avec des commits, on peut pousser nos changements vers la branche `ajout-dat` sur le 
répertoire en ligne d'ouralib pour les ajouter à la PR:

```
git push
```

Ici, pas besoin d'utiliser la clé `--set-upstream` puisque la branche `ajout-dat` existe déjà. Ainsi, la commande 
`git push` devrait avoir ajouté nos changements à la PR.