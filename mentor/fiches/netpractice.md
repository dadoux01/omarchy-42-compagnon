# Fiche — NetPractice

> Le sujet PDF fait foi.

## Nature
**Aucun code.** Une série de niveaux de configuration réseau à résoudre dans une interface web (adresses IP, masques, passerelles, routes). On rend les fichiers de configuration exportés.

## Règles pour l'équipe d'agents (spécifiques à ce projet)
- **Ne jamais donner la réponse d'un niveau.** En évaluation, l'étudiant refait des niveaux sans aide : seule la méthode compte.
- `chasseur-bugs`, `gardien-conformite` et `testeur` sont peu utiles ici. Le travail passe surtout par `tuteur-concepts`, puis par `evaluateur` pour l'entraînement.
- Le `tuteur-concepts` peut générer des **exercices d'entraînement inventés** (pas ceux du projet), avec correction après tentative.

## Notions à maîtriser
- Adresse IPv4 en binaire, masque, notation CIDR (`/24`, `/27`…)
- Calcul de l'adresse réseau, de la broadcast et de la plage utilisable (le nombre d'hôtes utilisables vaut 2^(32−n) − 2)
- Chevauchement de sous-réseaux : deux réseaux reliés à un même routeur ne doivent pas se chevaucher
- Rôle d'un switch (même réseau) et d'un routeur (entre réseaux)
- Table de routage, route par défaut (`default` ou `0.0.0.0/0`), passerelle (*gateway*)
- Plages privées (RFC 1918) : `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`. Une plage privée n'est pas routée sur Internet
- Adresses réservées : `127.0.0.0/8` (loopback), `0.0.0.0`

## Outils
- `ipcalc` pour vérifier les calculs **après** les avoir faits à la main
- Papier et conversion binaire à la main : il faut savoir le faire sans outil

## Pièges classiques
- Choisir l'adresse réseau ou l'adresse de broadcast pour un hôte
- Masques incohérents entre les deux extrémités d'un lien
- Oublier la route de retour
- Adresse de passerelle qui n'est pas dans le réseau de l'interface

## Entraînement type
Chronométrer la résolution de niveaux, et expliquer à voix haute chaque choix d'adresse et de masque.
