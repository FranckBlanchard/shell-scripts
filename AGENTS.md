# AGENTS.md

## Structure du dépôt

- Dépôt de scripts Bash autonomes. Chaque sous-dossier contient un outil avec son `README.md` et son script principal ; aucun gestionnaire de paquets, système de build, tests ni CI.
- Le `README.md` à la racine est généré : ne jamais le modifier à la main.
- Sources de vérité : `intro.md` et `<outil>/README.md`. **Toute modification de l'un de ces fichiers doit être suivie de `./build-readme.sh`** ; sinon le README racine reste périmé.
- `build-readme.sh` parcourt chaque sous-dossier non caché contenant un `README.md`, reprend sa première ligne comme titre et ne garde que le texte avant le prochain `##`. Placer la description avant le premier `##`.

## Conventions

- Documentation, commentaires, messages et sortie utilisateur en français ; conserver cette langue.

## Bash

- Ce dépôt cible Bash uniquement (`#!/usr/bin/env bash`).
- Ne pas réécrire du code Bash en syntaxe POSIX uniquement pour des raisons de compatibilité.
- L'utilisation des fonctionnalités Bash est encouragée lorsqu'elles améliorent la lisibilité ou simplifient le code :
  - `local`
  - tableaux Bash
  - `[[ ... ]]`
  - `mapfile`
  - substitutions de processus (`<(...)`)
  - arithmétique (`(( ... ))`)
- Préférer les variables locales dans les fonctions.
- Citer systématiquement les expansions de variables, sauf découpage volontaire.
- Éviter les dépendances externes supplémentaires lorsqu'une solution Bash simple existe.
- Préserver la compatibilité avec Bash sous Debian, Ubuntu et WSL.

## Méthode de travail

- Procéder par modifications ciblées et minimales, limitées aux sections concernées par la demande.
- Préserver la structure et le style du code existant.
- Éviter les refactorisations globales et les changements non demandés, même s'ils semblent être des améliorations.
- Ne pas renommer de fonctions, variables ou options existantes sans nécessité.
- Expliquer les changements importants avant leur implémentation.
- Toute nouvelle option utilisateur doit être documentée dans le README correspondant.
- Toute modification de l'aide utilisateur doit être répercutée dans la documentation.
- Lorsqu'une proposition comporte plusieurs approches possibles, privilégier la solution la plus simple et la plus lisible.

## Vérification

- Contrôle syntaxique : `bash -n <script>`.
- `shellcheck` est disponible mais signale des avertissements préexistants : `SC2129` dans `build-readme.sh`, `SC2155` dans `weather/weather.sh`.
- Contrôler que la documentation générée est à jour : `./build-readme.sh` puis `git diff README.md` (le diff doit correspondre aux modifications apportées).
- `weather` nécessite Internet, `curl` et `jq`. `PHP-webserver/start-webserver` nécessite `php`, Xdebug 2 (`xdebug.so`, options `xdebug.remote_*`) et un dossier `public/` dans le projet cible ; le script code en dur cette configuration Xdebug 2, ne pas la migrer vers Xdebug 3. Pas de tests hors ligne.

## Git

- Ne jamais créer de commit, de tag ni pousser (`git push`) sans demande explicite ; les tags de publication sont créés uniquement par `weather/commit.sh`, jamais manuellement.
- Rester sur la branche `master` ; ne pas créer de branche, de PR ni de worktree sans demande.
- Messages de commit conventionnels et en français : `type(scope): description`, avec `scope` = dossier de l'outil (ex. `feat(weather): …`, `refactor(php-webserver): …`).
- Types utilisés : `feat`, `fix`, `refactor`, `docs`, `chore` (et `major` pour une rupture).
- Ne pas modifier `weather/.vs/` (dossier ignoré par Git).

## Publication de weather

- `weather/VERSION` et la ligne `VERSION=` de `weather/weather.sh` doivent rester identiques ; `weather/commit.sh` met à jour les deux.
- Lancer `bash commit.sh` depuis `weather/`. Le script est interactif, calcule la version sémantique selon le type de commit et crée un tag annoté `weather-vX.Y.Z`.
- `commit.sh` propose de publier sur GitHub ; s'il est accepté, il pousse le tag **avant** la branche. `install.sh` et `weather --update` téléchargent `weather.sh` depuis le tag `weather-v<version>` et échouent si le tag n'est pas encore publié.
- `commit.sh` exécute `git add .` depuis `weather/` : il n'indexe que les changements de ce dossier.
