# Fiche — Projets C du tronc commun

(libft, ft_printf, get_next_line, push_swap, pipex/minitalk, so_long/fdf/fract-ol, philosophers, minishell, cub3D/miniRT…)

> Le sujet PDF de chaque projet fait foi, notamment pour la liste des fonctions autorisées.

## Nature
C, Norme 42, Makefile imposé.

## Règles impératives
- `norminette` sans erreur sur les `.c` et `.h`
- Compilation avec `cc -Wall -Wextra -Werror`, sans warning
- Makefile : `$(NAME)`, `all`, `clean`, `fclean`, `re` (+ `bonus` si bonus), **pas de relink**
- Aucun crash (segfault, bus error, double free) et aucune fuite mémoire, sinon note 0
- Uniquement les fonctions autorisées par le sujet

## Interdits
- Fonctions hors de la liste du sujet (vérifier avec `nm -u`)
- Variables globales, sauf si le sujet en autorise (ex. une seule pour un signal dans minishell)
- Norme : `for`, `do while`, `switch`, ternaires, VLA ; plus de 25 lignes par fonction, plus de 5 fonctions par fichier, plus de 4 paramètres, plus de 5 variables

## Outils de vérification
- Conformité : `norminette`, `nm -u`, `make` exécuté deux fois (relink)
- Mémoire : `valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes --track-fds=yes`, `-fsanitize=address,undefined`
- Threads (philosophers) : `-fsanitize=thread`, `valgrind --tool=helgrind` ou `drd`
- Processus (pipex, minishell) : fd ouverts, zombies, codes de retour comparés à `bash --posix`
- Débogage : `gdb` / `lldb`
- Les fuites de `readline` ne comptent pas : utiliser un fichier de suppression valgrind

## Pièges classiques
- Oubli de `free` sur les chemins d'erreur
- Off-by-one sur les buffers et le `\0`
- fd non fermés dans les enfants, pipes non fermés qui provoquent un blocage
- Philosophers : data race sur l'état « mort », affichage après une mort, délai de détection supérieur à 10 ms
- `get_next_line` : `BUFFER_SIZE` à 1 ou très grand, fichier sans `\n` final, `fd` invalide

## Ce que demande souvent l'évaluation
- Expliquer la gestion mémoire et les chemins d'erreur
- Tests avec entrées hostiles, `env -i`, signaux (Ctrl-C, Ctrl-D, Ctrl-\)
- Vérification en direct des fuites avec valgrind

## Notions à maîtriser
Pointeurs, allocation, file descriptors, `fork`/`execve`/`waitpid`, `pipe`/`dup2`, signaux, threads/mutex, structures de données (listes, piles).
