# 42 Compagnon

Un compagnon d'études pour les étudiants de [42](https://42.fr) sous [Omarchy](https://omarchy.org) : il vit dans ta barre, t'aide à te concentrer, te prépare aux corrections et aux exams, et prend soin de toi quand le cursus devient dur.

*[English version](README.md)*

> **Bêta.** Utilisé tous les jours par son auteur, encore peu par d'autres. Bugs et idées bienvenus dans les [issues](https://github.com/dadoux01/omarchy-42-compagnon/issues).

<p>
  <img src="assets/screenshots/focus.png" width="260" alt="Focus">
  <img src="assets/screenshots/study.png" width="260" alt="Étude">
  <img src="assets/screenshots/agenda.png" width="260" alt="Agenda">
</p>
<p>
  <img src="assets/screenshots/exam.png" width="260" alt="Mode exam">
  <img src="assets/screenshots/settings.png" width="260" alt="Réglages">
  <img src="assets/screenshots/welcome.png" width="260" alt="Accueil">
</p>

*Captures faites avec les données de démo intégrées (`omarchy-shell 42-compagnon demo on`).*

## Ce qu'il fait

**Dans la barre** : `42 cub3d · 13j`, ton projet et les jours avant ton échéance. Clic pour ouvrir le panneau, clic droit pour lancer une session, clic du milieu pour la mettre en pause.

**Focus**
- Sessions pomodoro avec anneau de progression, intention, petites et grandes pauses.
- Ta journée et ta semaine en un coup d'œil. Pas de série à casser : le temps arrêté tôt compte quand même.
- Une humeur du jour, facultative. Si plusieurs journées de suite sont difficiles, le panneau indique où trouver de l'aide (3114, Nightline, staff du campus). Tout reste sur ta machine.

**Étude**
- **Pré-correction** d'un dossier de projet, dans une copie (ton dépôt reste propre) : règles et flags du Makefile, norminette, compilation sans warning, pas de relink, fonctions autorisées (`nm`), et test de fuites avec valgrind si tu veux.
- **Sujets** : importe le PDF à jour depuis l'intra ; sa liste de fonctions autorisées sert à la pré-correction et aux agents. Tu es prévenu quand le sujet change sur l'intra.
- **Fiches de révision** : 193 cartes en 33 paquets, un par projet du tronc commun, plus des fondamentaux (C, Unix, threads, algorithmique, Git, shell, compilation, débogage, binaire, réseau, sécurité web), en répétition espacée. En français et en anglais.
- **Mode exam** : exercices chronométrés par niveau, corrigés en local avec `-Wall -Wextra -Werror` et les fonctions autorisées, comme à l'exam.
- **IA tuteur** : ouvre ta CLI agentique (Claude Code, Codex, OpenCode ou Gemini CLI) dans le projet, avec un agent mentor : tuteur, chasseur de bugs, contrôle de conformité, testeur, explicateur de sujet ou correcteur blanc. Ils guident par questions et indices, sans faire le projet à ta place.

**Agenda** (avec ton compte intra, en lecture seule)
- Tes corrections et les événements auxquels tu es inscrit·e, dans un calendrier du mois.
- Ajout à Google Agenda, ou export `.ics` (Apple Calendar, Outlook…).

**Notifications** (celles d'Omarchy)
- Rappels avant corrections et événements, nouveautés sur l'intra, inscriptions aux exams (jour et heure de ton campus), alertes d'échéance à 14, 7, 3 et 1 jour(s), et un court récap quotidien (à 10 h, ou à l'allumage du PC si plus tard).

## Installation

```sh
omarchy plugin add https://github.com/dadoux01/omarchy-42-compagnon --enable
```

Clique ensuite sur **42** dans la barre : un court accueil règle ton échéance, l'heure d'inscription aux exams de ton campus et les notifications. Tout se change ensuite avec l'engrenage.

**Prérequis** : Python 3 (fourni avec Omarchy). Facultatif : `norminette` (`pipx install norminette`), `valgrind` et `poppler` pour les sujets (`sudo pacman -S valgrind poppler`), une CLI agentique pour l'IA tuteur.

**Valgrind sous Arch** a besoin des symboles de débogage de glibc exactement à la même version que `glibc` (`pacman -Q glibc glibc-debug`). S'ils diffèrent, valgrind s'arrête sur « Cannot continue » et le panneau le signale au lieu d'afficher un faux succès.

## Connecter ton compte intra

Le plugin ne contient aucun identifiant : tu crées ta propre application sur l'intra.

1. Dans l'onglet **Agenda**, ouvre la page de l'intra et crée une application.
2. Redirect URI : `http://localhost:4242/callback`. Scope : `public` uniquement.
3. Colle l'UID et le SECRET dans le panneau, puis valide dans ton navigateur.

Le secret et les jetons vont dans ton trousseau système (`secret-tool`), ou dans un fichier lisible par toi seul. Le plugin ne fait que lire l'intra.

**À savoir** : l'API de l'intra ne donne ni la Milestone Deadline du nouveau cursus, ni les inscriptions aux exams. Saisis ton échéance une fois (accueil ou réglages) ; les rappels d'exam suivent le jour et l'heure réglés pour ton campus.

## Commandes, données, développement

Voir le [README anglais](README.md) : commandes `omarchy-shell`, fichiers dans `~/.local/state/42-compagnon/`, structure du code et tests.

## Licence

MIT. Sans lien officiel avec 42. Les sujets appartiennent à 42 et ne sont jamais fournis avec le plugin : chaque étudiant importe sa propre copie.
