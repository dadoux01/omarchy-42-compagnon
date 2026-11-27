# Fiche — webserv / ft_irc

> Le sujet PDF fait foi : vérifier les fonctions autorisées et la version exacte des exigences.

## Nature
Serveur réseau en C++98 : un serveur HTTP (webserv) ou un serveur IRC (ft_irc). Projet souvent réalisé en groupe.

## Règles impératives
- Mêmes règles C++98 que les modules CPP (flags, interdits)
- **I/O non bloquantes** et **une seule boucle `poll()`** (ou équivalent autorisé : `select`, `epoll`, `kqueue`) pour toutes les lectures et écritures
- Ne jamais lire ou écrire sur un fd sans passer par `poll()`, sous peine de note 0
- Le serveur ne doit jamais crasher ni bloquer, même face à un client hostile
- `errno` ne doit pas servir à piloter la logique après un read/write

## Outils de vérification
- `nc` / `telnet` pour envoyer des requêtes à la main, y compris des messages fragmentés (`nc -C`, puis Ctrl-D)
- webserv : comparer avec **nginx** ; `curl -v`, navigateur, `siege` pour la charge
- ft_irc : tester avec le client de référence choisi (irssi, WeeChat, HexChat…) et avec `nc`
- `valgrind`, `-fsanitize=address`, `lsof -p <pid>` pour les fd qui fuient

## Pièges classiques
- Supposer qu'un `recv` renvoie un message complet : il faut des buffers par client
- Client qui se déconnecte au milieu d'une requête ou d'une écriture : gérer `SIGPIPE` (le signal ou `MSG_NOSIGNAL`)
- webserv : chunked transfer encoding, CGI qui bloque, limite de taille du body, codes d'erreur
- ft_irc : commandes reçues en morceaux, modes de canal (`i`, `t`, `k`, `o`, `l`), opérateurs

## Ce que demande souvent l'évaluation
- Montrer la boucle `poll()` et prouver que chaque I/O passe par elle
- Stress test, tests de déconnexion brutale
- webserv : comparaison du comportement avec nginx

## Notions à maîtriser
Sockets TCP (`socket`, `bind`, `listen`, `accept`), I/O non bloquantes, multiplexage, protocole HTTP/1.1 ou RFC IRC (1459, 2812), parsing incrémental.
