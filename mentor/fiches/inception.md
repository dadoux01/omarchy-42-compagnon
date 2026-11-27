# Fiche — Inception

> Le sujet PDF fait foi : ces règles changent selon les versions, relis-le.

## Nature
**Administration système avec Docker, sans code applicatif.** Une infrastructure Docker Compose dans une machine virtuelle : NGINX, WordPress + php-fpm, MariaDB (+ bonus).

## Règles impératives (à confirmer dans le sujet)
- Travail réalisé dans une **VM**
- Un conteneur par service, chacun construit à partir de **son propre Dockerfile**, appelé par le `docker-compose.yml` via le Makefile
- Image de base Alpine ou Debian (la version demandée par le sujet, en général l'avant-dernière stable). **Aucune image toute prête** du Docker Hub, à part l'OS de base
- **Tag `latest` interdit**
- NGINX est l'**unique point d'entrée**, sur le **port 443 uniquement**, en **TLSv1.2 ou TLSv1.3**
- Volumes pour la base de données et les fichiers WordPress, dans `/home/<login>/data`
- Un réseau Docker dédié
- Conteneurs qui redémarrent en cas de crash
- Domaine `<login>.42.fr` pointant vers l'IP locale
- Utilisateur administrateur WordPress dont le nom ne contient pas « admin »
- **Aucun mot de passe dans les Dockerfiles** : variables d'environnement, `.env` (non commité), secrets Docker recommandés

## Interdits
- `network: host`, `--link`, `links:`
- Boucles infinies pour garder un conteneur vivant : `tail -f`, `sleep infinity`, `while true`, `bash` en commande principale
- Commandes lancées en arrière-plan dans l'entrypoint : le service doit tourner au premier plan, en PID 1 (`exec` dans les scripts)

## Outils de vérification
- `docker compose ps`, `docker compose logs <service>`, `docker inspect`, `docker exec -it <c> sh`
- `curl -kv https://<login>.42.fr`, `openssl s_client -connect <login>.42.fr:443 -tls1_2` (et `-tls1_1` qui doit échouer)
- `docker network ls`, `docker volume inspect`
- Test de persistance : redémarrer la VM et vérifier que le site et la base sont intacts

## Pièges classiques
- MariaDB pas encore prêt quand WordPress démarre (attente active propre, pas de `sleep` fixe)
- php-fpm qui écoute sur `127.0.0.1` au lieu de `0.0.0.0:9000`
- Initialisation de la base relancée à chaque démarrage, ou jamais
- Permissions sur les volumes
- Mots de passe visibles dans `git log`

## Ce que demande souvent l'évaluation
- Expliquer : image ou conteneur, Docker ou VM, Compose ou `docker run`, réseau Docker, volumes
- Montrer qu'il n'existe aucun accès autrement que par le 443
- Se connecter à la base en direct et montrer les tables
- Modifier une page dans WordPress, redémarrer, montrer que la modification est persistante

## Notions à maîtriser
Dockerfile (couches, `CMD` et `ENTRYPOINT`, PID 1), Compose, réseaux, volumes, TLS et certificats, configuration NGINX (`fastcgi_pass`), administration de MariaDB.
