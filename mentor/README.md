# Agents mentor de 42 Compagnon

Des agents pédagogiques pour les étudiants de 42 : ils guident par questions et indices, et ne font pas le projet à la place de l'étudiant.

```
mentor/
├── MENTOR.md          règles communes, lues avant chaque rôle
├── agents/            un fichier par rôle
│   ├── tuteur-concepts.md      comprendre une notion
│   ├── chasseur-bugs.md        trouver la cause d'un bug
│   ├── gardien-conformite.md   vérifier les règles avant le rendu
│   ├── testeur.md              tests et cas limites
│   ├── explicateur-sujet.md    décortiquer un sujet, créer une fiche
│   └── evaluateur.md           correction blanche
└── fiches/            règles par domaine (C, C++, NetPractice, Inception…)
```

## Format

Du Markdown avec un en-tête `name` / `description`, et rien d'autre de propre à un outil : pas de liste d'outils ni de modèle imposé. N'importe quel agent qui sait lire un fichier peut suivre ces instructions.

## Depuis le plugin

L'onglet **Étude** ouvre un terminal dans le dossier du projet avec la CLI choisie dans les réglages (« AI tutor »). Le premier message donne à l'agent les fichiers à lire et le contexte : progression, dernière pré-correction, journal, espace de travail hors du rendu.

| CLI | Lancement |
|---|---|
| Claude Code | `claude --append-system-prompt-file <MENTOR + rôle> --agents '<les 6 rôles>' "<message>"`. Le rôle devient le prompt système, les autres rôles des sous-agents. |
| Codex | `codex "<message>"` |
| OpenCode | `opencode --prompt "<message>"` |
| Gemini CLI | `gemini --prompt-interactive "<message>"` |

Pour toutes les CLI sauf Claude Code, le message demande de lire `MENTOR.md` et le fichier du rôle avant de répondre.

## Sans le plugin

- **Claude Code** : copie ou lie `agents/*.md` dans `~/.claude/agents/`, puis `claude --agent tuteur-concepts`. Ajoute `MENTOR.md` au début de la conversation.
- **Autres CLI** : « Lis `<chemin>/mentor/MENTOR.md` puis `<chemin>/mentor/agents/evaluateur.md`, et applique-les. »

Ne copie pas ces fichiers dans un dépôt rendu : aucun fichier pour une IA (`CLAUDE.md`, `AGENTS.md`…) ne doit être rendu.

## Données partagées avec le plugin

Dans `~/.local/state/42-compagnon/` :

| Fichier | Écrit par | Contenu |
|---|---|---|
| `progression.json` | le plugin (fiches de révision) | notions fragiles, en cours, maîtrisées ; projets en cours |
| `last-check.json` | le plugin (pré-correction) | résultats Makefile, norminette, build, relink, fonctions |
| `journal.md` | les agents (ajout en fin de fichier) | ce qui coince et ce qui est acquis, session après session |
| `sujets/` | le plugin (import d'un PDF de l'intra) | `<projet>.pdf`, son texte, sa version et ses fonctions autorisées ; marqué « périmé » quand la session du projet change sur l'intra |
| `fiches/` | l'agent explicateur-sujet | fiches créées pour l'étudiant ; elles passent avant celles du plugin |
| `workspace/<projet>/` | les agents | tests et exemples, hors du dépôt rendu |
