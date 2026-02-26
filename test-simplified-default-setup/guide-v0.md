# Guide V0 - Setup Automatisé Frappe Framework

Ce guide décrit la version 0 du script d'installation automatisée de l'environnement de développement Frappe. Il présente les fonctionnalités, les problèmes résolus et les axes d'amélioration.

---

## Prérequis Système

- **Git** installé et configuré
- **Docker Desktop** (ou Docker Engine) en cours d'exécution
- **Visual Studio Code** avec l'extension "Dev Containers"
- **Connexion internet stable**

> **Note** : L'installation complète prend en moyenne 38 minutes, selon les performances de la machine et la bande passante.

---

## Fonctionnalités de la V0

- **Idempotence & Nettoyage** : Nettoyage automatique en cas d'échec ou d'annulation. Suppression propre des conteneurs Docker si le répertoire existe déjà.
- **Installation des outils** : Vérification et installation automatique de VS Code et Docker via `winget` (Windows).
- **Génération des configurations** : Création automatique des fichiers `.devcontainer.json`, `Dockerfile`, `docker-compose.yml`.
- **Bootstrapping en arrière-plan** : Exécution automatique de `bootstrap.sh` pour initialiser Bench, configurer Redis/MariaDB, créer le site par défaut et compiler les ressources.
- **Démarrage automatique du serveur** : Surveillance de la fin d'installation et lancement automatique de `bench start` via `.vscode/tasks.json`.
- **Suivi du temps** : Affichage de la durée de chaque étape dans la console.

---

## Problèmes résolus dans la V0

- **Fins de ligne Windows (CRLF vs LF)** : Conversion automatique en LF pour éviter les erreurs Bash sous Linux.
- **Compatibilité PowerShell** : Réécriture pour assurer la compatibilité avec PowerShell 5.1.
- **Blocage NPM** : Ajout de `--yes` pour automatiser l'installation sans confirmation utilisateur.

---

## Améliorations prévues (V1+)

- **Réduction du temps d'installation** : Utilisation d'images Docker Frappe pré-construites.
- **Mise en cache des dépendances** : Volumes Docker dédiés pour `~/.cache/pip` et `~/.npm`.
- **Paramétrage dynamique des ports** : Détection et attribution automatique de ports alternatifs si 8000/9000 sont occupés.
- **Script unifié cross-platform** : Fusion des scripts PowerShell et Bash en un utilitaire unique.

---

*Document rédigé pour faciliter la prise en main et l'amélioration continue du setup automatisé Frappe Framework.*