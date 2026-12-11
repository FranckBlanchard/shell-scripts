# Shell-scripts

Dépots de scripts Shell pour utiliser avec des systèmes Linux.

Le dépot a été créé dans le but de regrouper des scripts shells utilisable au quotidien.
Chaque script est enregistré dans un repertoire dédié.

## Licence

Ce projet est distribué sous licence MIT. Vous êtes libre d'utiliser, de modifier, de redistribuer et de vendre les scripts, à condition de conserver l'avis de droit d'auteur et le texte de la licence dans les copies ou parties substantielles du logiciel. Le logiciel est fourni « tel quel », sans garantie. Consultez le fichier [LICENSE](./LICENSE) pour le texte complet.

## 📂 Liste des scripts

### Start-Webserver


`start-webserver` démarre le serveur Web intégré de PHP pour le projet situé
dans le répertoire courant.

Le serveur écoute sur `localhost:8000` et utilise le dossier `public/` comme
racine Web. Ce serveur est destiné au développement et ne doit pas être utilisé
en production.


[👉 Voir la documentation complète et l'usage de ce script](./PHP-webserver/README.md)

---

### weather


`weather` affiche les conditions météorologiques actuelles et les températures
minimale et maximale du jour pour une ville.

Le script utilise les services de géocodage et de prévisions
d'[Open-Meteo](https://open-meteo.com/). Une connexion Internet est nécessaire.
Aucune clé API n'est requise. Consultez la
[documentation de l'API](https://open-meteo.com/en/docs) pour plus de détails.


[👉 Voir la documentation complète et l'usage de ce script](./weather/README.md)

---

