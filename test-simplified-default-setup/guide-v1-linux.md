# Guide V1 - Setup Natif Linux (Ubuntu/Debian) pour Frappe Framework

Ce document détaille le fonctionnement de la version 1 (V1) du script d'installation de l'environnement de développement Frappe spécialement conçu pour les systèmes Linux natifs.

Contrairement à l'approche Windows qui nécessite Docker pour des raisons de compatibilité, ce script propose une installation "Bare-Metal" (directement sur le système hôte). Cette approche garantit des performances maximales, une utilisation réduite de la RAM et des temps de compilation (bench build) beaucoup plus rapides.

## Prérequis Système

Avant d'exécuter le script, assurez-vous d'avoir :

- Un système d'exploitation basé sur Debian ou Ubuntu (vérifié par la présence de `/etc/debian_version`).
- Un accès avec privilèges administrateur (sudo).
- Une connexion internet stable.

Temps d'exécution estimé : Environ 10 à 15 minutes, selon la puissance de votre processeur et la vitesse de votre connexion internet (le téléchargement des paquets apt et npm constituant la majeure partie du temps).

## Fonctionnalités du Script (Ce qu'il fait)

Le script automatise de bout en bout la préparation d'un poste de travail Linux pour le développement Frappe :

- **Vérification de l'OS & Sudo** : S'assure que vous êtes sur une distribution compatible et maintient les droits sudo actifs en arrière-plan pendant toute la durée de l'installation.
- **Idempotence & Emplacement** : Par défaut, le projet est installé sur votre Bureau (`~/Desktop`). Si le dossier de destination existe déjà, il est proprement supprimé pour garantir une installation fraîche.
- **Installation des dépendances système (apt-get)** : Télécharge et installe nativement MariaDB, Redis, Python 3, wkhtmltopdf, Git, curl, ainsi que tous les outils de compilation nécessaires (build-essential).
- **Environnement Node.js** : Installe Node.js 18 (LTS recommandée pour Frappe v15) et le gestionnaire de paquets Yarn de manière globale.
- **Configuration stricte de MariaDB** : Injecte automatiquement un fichier de configuration (`frappe.cnf`) dans `/etc/mysql/mariadb.conf.d/` pour forcer l'encodage utf8mb4 (requis par Frappe) et configure le mot de passe root.
- **Installation de Frappe Bench via pipx** : Utilise l'outil pipx pour installer le CLI bench globalement sans polluer l'environnement Python du système (respect de la norme PEP 668).
- **Bootstrapping complet** : Initialise Frappe version 15 (`bench init`), corrige les avertissements browserslist, crée le site par défaut (`site1.local`) avec les mots de passe configurés, et compile les assets (`bench build`).
- **Time Tracking** : Chronomètre avec précision la durée de chaque étape et affiche le temps total à la fin.

## Comment utiliser le script

Ouvrez un terminal et exécutez les commandes suivantes :

```bash
# 1. Rendre le script exécutable
chmod +x setup-linux.sh

# 2. Lancer l'installation (vous pouvez préciser le nom du dossier en paramètre)
./setup-linux.sh mon-projet-frappe
```

Si vous ne précisez pas de nom de projet, le dossier par défaut sera `frappe-dev`.

Le script vous demandera votre mot de passe utilisateur une seule fois au début pour acquérir les droits sudo.

## Défis techniques résolus dans cette V1

Cette version native Linux résout plusieurs problèmes fréquents rencontrés par les développeurs Frappe :

- **L'erreur "Externally Managed Environment" de Python** : Sur les versions récentes d'Ubuntu (24.04+) et Debian (12+), exécuter `pip install` globalement bloque avec une erreur de sécurité. Solution : Le script utilise `pipx ensurepath` et `pipx install frappe-bench` pour créer un environnement isolé parfait pour le CLI.
- **Problèmes d'encodage de la base de données** : Une installation classique de MariaDB provoque des erreurs de création de site Frappe si le format Barracuda/utf8mb4 n'est pas forcé. Solution : Le script génère le fichier `frappe.cnf` et redémarre le service automatiquement.
- **Le blocage de la commande `npx update-browserslist-db`** : Frappe v15 lève des avertissements Yarn. Le script lance la mise à jour avec le flag `--yes` pour éviter que l'automatisation ne reste bloquée en attente d'une validation humaine (O/N).

## Prochaines Étapes après installation

Une fois le message de succès affiché ("Native Linux Setup completed successfully!"), vous pouvez commencer à développer :

Accédez à votre dossier projet :

```bash
cd ~/Desktop/mon-projet-frappe
```

Démarrez le serveur de développement :

```bash
bench start
```

Ouvrez votre navigateur sur [http://localhost:8000](http://localhost:8000).

- **Utilisateur** : Administrator
- **Mot de passe** : admin