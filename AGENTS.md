# AGENTS.md

## Structure du dépôt

- Dépôt de scripts Bash autonomes. Chaque sous-dossier contient un outil avec son `README.md` et son script principal ; aucun gestionnaire de paquets, build, tests ni CI.
- Le `README.md` à la racine est généré : ne jamais le modifier à la main.
- Sources de vérité : `intro.md` et `<outil>/README.md`. **Toute modification de l'un de ces fichiers doit être suivie de `./build-readme.sh`** ; sinon le README racine reste périmé.
- `build-readme.sh` parcourt chaque sous-dossier non caché contenant un `README.md`, reprend sa première ligne comme titre et ne garde que le texte avant le prochain `##`. Placer la description avant le premier `##`.

## Vérification

- Contrôle syntaxique : `bash -n <script>`.
- `shellcheck` est disponible mais signale des avertissements préexistants : `SC2129` dans `build-readme.sh`, `SC2155` dans `weather/weather.sh`.
- Contrôler que la documentation générée est à jour : `./build-readme.sh` puis `git diff README.md` (le diff doit correspondre aux modifications apportées).
- `weather` nécessite Internet, `curl` et `jq`. `PHP-webserver/start-webserver` nécessite `php`, Xdebug 2 (`xdebug.so`, options `xdebug.remote_*`) et un dossier `public/` dans le projet cible. Pas de tests hors ligne.

## Publication de weather

- `weather/VERSION` et la ligne `VERSION=` de `weather/weather.sh` doivent rester identiques ; `weather/commit.sh` met à jour les deux.
- Lancer `bash commit.sh` depuis `weather/`. Le script est interactif, calcule la version sémantique selon le type de commit et crée un tag annoté `weather-vX.Y.Z`.
- Pousser le tag avant la branche. `install.sh` et `weather --update` téléchargent `weather.sh` depuis le tag `weather-v<version>` et échouent si le tag n'est pas encore publié.
- `commit.sh` exécute `git add .` depuis `weather/` : il n'indexe que les changements de ce dossier.

## Conventions

- Documentation, commentaires, messages et sortie utilisateur en français ; conserver cette langue.
- `PHP-webserver/start-webserver` est téléchargé directement dans un projet cible et code en dur des réglages Xdebug 2 ; ne pas supposer Xdebug 3.
