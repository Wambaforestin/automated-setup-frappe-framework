# Auto-Frappe : Démarrage Rapide

Ce projet fournit des scripts d'automatisation pour générer et configurer un environnement de développement Frappe Framework isolé via Docker et VS Code (Dev Containers).

En une seule commande, vous obtenez un système fonctionnel avec MariaDB, Redis, Python, Node.js, et Frappe préconfiguré avec un site par défaut.

## Comment ça marche ?

Que vous soyez sous Windows, Mac ou Linux, le script effectue les actions suivantes de manière autonome :

- Vérifie et installe les prérequis manquants (Docker, VS Code et l'extension Dev Containers).
- Crée un nouveau dossier projet prêt à l'emploi.
- Génère toute la configuration Docker et Dev Container.
- Lance l'installation de Frappe en tâche de fond dans un conteneur Linux isolé.
- Démarre automatiquement le serveur web dès que l'environnement est prêt.

## les guides détaillés

- [Guide V0 - Setup Automatisé Frappe Framework](test-simplified-default-setup/guid-v0.md) : Description de la version initiale du script, ses fonctionnalités, les problèmes résolus et les axes d'amélioration.
