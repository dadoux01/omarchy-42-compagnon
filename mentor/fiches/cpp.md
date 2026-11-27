# Fiche — Modules CPP (00 à 09)

> Le sujet PDF de chaque module fait foi : les autorisations (notamment pour la STL) changent d'un module à l'autre.

## Nature
C++98, plusieurs exercices par module, chacun dans son dossier `ex0X/` avec son Makefile.

## Règles impératives
- Compilation avec `c++ -Wall -Wextra -Werror -std=c++98`, sans warning
- Makefile sans relink, mêmes règles que pour le C
- Pas de fuite mémoire (`new` / `delete`)
- **Forme canonique orthodoxe** à partir du module 02 : constructeur par défaut, constructeur de copie, opérateur d'affectation, destructeur
- Fonctions non templates implémentées dans les `.cpp`, pas dans les headers ; headers protégés par des include guards

## Interdits
- Tout ce qui vient d'après C++98 (`auto`, `nullptr`, lambdas, `std::to_string`…) ; `-std=c++98` le détecte
- `using namespace <ns>` et le mot-clé `friend`, sauf mention contraire du sujet
- `*printf()`, `*alloc()`, `free()`
- **STL (conteneurs, `<algorithm>`) interdite avant les modules qui l'autorisent explicitement** : vérifier dans le sujet

## Outils de vérification
- `c++ -std=c++98 -pedantic` pour repérer les extensions
- `valgrind --leak-check=full`, `-fsanitize=address,undefined`
- `grep -rn "using namespace\|friend\|printf\|malloc"` pour les interdits
- Le norminette **ne s'applique pas** au C++

## Pièges classiques
- Destructeur non virtuel dans une classe de base polymorphe, d'où des fuites et des comportements indéfinis
- Copie superficielle d'un membre pointeur (constructeur de copie ou affectation)
- Auto-affectation non gérée dans `operator=`
- Exceptions : `what()` mal surchargé, objets non libérés lors d'un `throw`
- Templates : définition placée dans un `.cpp`, d'où une erreur d'édition de liens

## Ce que demande souvent l'évaluation
- Expliquer la différence entre copie et affectation, et l'utilité de la forme canonique
- Polymorphisme et `virtual`, classes abstraites, interfaces
- Les quatre casts C++ (module 06) et le choix de chacun
- Justifier le choix d'un conteneur STL (modules 08-09)

## Notions à maîtriser
Classes et encapsulation, références et pointeurs, surcharge d'opérateurs, héritage (y compris en diamant et `virtual`), polymorphisme, exceptions, casts, templates, conteneurs, itérateurs et algorithmes de la STL.
