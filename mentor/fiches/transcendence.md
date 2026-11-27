# Fiche — ft_transcendence

> **Ce sujet a été réécrit plusieurs fois.** Langages, frameworks imposés, liste des modules et barème changent selon la version. Avant tout, faire analyser **le PDF de ta version** par `explicateur-sujet` et compléter cette fiche avec ce qu'il trouve.

## Nature
Application web full-stack en **équipe** : un site Pong multijoueur dans la version historique, avec un tronc obligatoire et des **modules** à choisir (majeurs et mineurs) pour atteindre le total requis.

## Règles générales (stables d'une version à l'autre, à confirmer)
- Lancement de tout le projet en **une seule commande** (Docker / Docker Compose)
- **Single Page Application** ; navigation précédent/suivant du navigateur fonctionnelle
- Compatible avec la dernière version stable de Firefox (au minimum)
- Aucune erreur ou warning non géré dans la console du navigateur
- **Sécurité** : mots de passe hachés (bcrypt ou argon2), protection contre les injections SQL et le XSS, HTTPS / WSS partout, validation des entrées côté serveur
- **Aucun secret dans le dépôt** : `.env` ignoré par git
- Respect strict des technologies imposées par la version du sujet ; un module ne compte que s'il respecte ses contraintes

## Outils de vérification
- Outils de développement du navigateur (Console, Network, Application)
- Tests d'API : `curl`, collections HTTP
- Linters et tests du framework choisi
- `git log` et `git grep` pour vérifier qu'aucun secret n'a été commité, même dans l'historique
- `docker compose up --build` depuis un clone vierge pour vérifier le lancement en une commande

## Spécificités du travail en équipe (rôle des agents)
- Aider l'étudiant à **comprendre le code de ses coéquipiers** : en évaluation, chacun peut être interrogé sur tout le projet
- Encourager un workflow Git propre : branches, pull requests, relecture, pas de push direct sur `main`
- Signaler les choix de modules risqués (temps estimé par rapport au délai)

## Pièges classiques
- Choisir trop de modules majeurs et n'en terminer aucun correctement
- Jeu dont l'état est calculé côté client (triche possible) au lieu du serveur
- Gestion des déconnexions en cours de partie
- JWT stocké de façon peu sûre, absence d'expiration
- Le projet ne démarre pas sur une machine propre

## Notions à maîtriser
HTTP et REST, WebSockets, authentification (sessions, JWT, OAuth 2.0, 2FA), bases de données SQL, sécurité web (OWASP Top 10), Docker, frontend SPA, boucle de jeu côté serveur.
