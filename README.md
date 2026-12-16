# Fast Reminder

Une app macOS pour ajouter un rappel en quelques secondes avec **⌥ Espace**, directement dans Rappels d’Apple. Reconnaissance des dates en français, choix de liste et aperçu des tâches dans la barre de menus.

Sans abonnement, compte, serveur ni dépendance externe. **macOS 14 minimum · Swift 6.2**.

## Télécharger l’application

**[Télécharger Fast Reminder pour macOS — Apple Silicon (.zip)](https://github.com/Allen-Jacob/fast-reminder/releases/latest/download/Fast-Reminder-macOS-Apple-Silicon.zip)**

Décompresse le ZIP puis déplace **Fast Reminder.app** dans **Applications**. Cette version nécessite macOS 14 ou plus et un Mac avec puce Apple (M1 ou plus récente); elle ne contient pas de version Intel. Aucune compilation n’est nécessaire.

L’app est signée localement et n’est pas notariée par Apple. macOS peut bloquer son ouverture. Après avoir vérifié la provenance du téléchargement, utilise **Réglages Système → Confidentialité et sécurité → Ouvrir quand même** si cette option est proposée.

[Notes de version et fichiers](https://github.com/Allen-Jacob/fast-reminder/releases/latest) · [Tous mes téléchargements](https://jacoballen.ca/downloads/)

## Aperçu

### Saisie rapide en français

Écris une tâche avec sa date : l’app affiche l’échéance reconnue avant l’enregistrement.

![Saisie d’un rappel en français avec reconnaissance de la date et de l’heure](docs/images/saisie-rappel.png)

### Un rappel pour aujourd’hui

Le bouton **Aujourd’hui** programme la tâche sans heure précise.

![Rappel avec le raccourci Aujourd’hui sélectionné](docs/images/aujourdhui.png)

## Utiliser l’app

1. [Télécharger l’application](#télécharger-lapplication) et l’ouvrir depuis Applications, ou [compiler le projet](#compiler-et-vérifier) puis ouvrir `dist/Fast Reminder.app`.
2. Appuyer sur **⌥ Espace**, écrire un rappel et vérifier la date affichée.
3. Cliquer sur la cloche dans la fenêtre de saisie pour choisir une liste (Personnel, École, etc.). Autoriser l’accès à Rappels si macOS le demande.
4. Appuyer sur **Entrée** pour enregistrer.

Les textes longs passent automatiquement à la ligne et la zone de saisie grandit jusqu’à six lignes environ, puis défile. **Majuscule + Entrée** insère un saut de ligne sans enregistrer.

Pour une tâche à faire aujourd’hui, écrire son titre puis cliquer sur **Aujourd’hui** (ou **⌘ T**) : elle sera datée d’aujourd’hui, sans heure précise ni alarme ajoutée. Cliquer à nouveau pour retirer la date. Une date ou une heure écrite dans la saisie reste prioritaire sur ce choix rapide.

La fenêtre utilise un verre translucide natif qui laisse apparaître l’arrière-plan, sans dégradé coloré ajouté, et suit l’apparence claire ou sombre de macOS.

Le rappel est ajouté à la liste sélectionnée avec une alarme à l’heure indiquée. La sélection est conservée entre les ouvertures de l’app et son nom reste visible dans la fenêtre. Le choix « Liste par défaut » suit le réglage de Rappels d’Apple. Si une liste choisie est supprimée ou devient inaccessible, l’app demande d’en choisir une autre au lieu d’enregistrer ailleurs. Le sélecteur affiche les listes modifiables et peut être actualisé. La synchronisation vers l’iPhone dépend des réglages iCloud de la liste. Les notifications, leur son et leur affichage sont gérés par Rappels et macOS. Le réglage « Son à l’ajout » concerne uniquement la confirmation de création.

**Échap** ou un clic à l’extérieur masque la saisie. Le brouillon est conservé pour un retour rapide, puis effacé à la réouverture après plus de deux minutes de fermeture, y compris la veille du Mac. La liste choisie reste mémorisée. L’apparition combine un fondu progressif et un glissement de 20 points vers le haut sur 0,28 s. La disparition utilise un fondu de 0,14 s. Si macOS demande de réduire les animations, le glissement est supprimé et les deux fondus passent à 0,125 s. Une réouverture pendant le fondu de sortie annule la fermeture en cours. L’app reste en arrière-plan pour répondre à **⌥ Espace**. L’icône de cloche dans la barre de menus donne accès à la saisie, aux réglages et à Quitter. Si une autre app utilise déjà ⌥ Espace, libérer ce raccourci dans cette app. Le lancement au démarrage est facultatif et peut nécessiter une autorisation dans Réglages Système.

## Menu de la barre de menus

La section **À faire** affiche les trois premières tâches non terminées de toutes les listes : les échéances les plus anciennes d’abord (y compris les retards), puis les tâches sans date s’il reste de la place. Chaque ligne indique le titre, la date ou l’heure et la liste. Les rappels terminés sont masqués. L’aperçu se recharge à l’ouverture du menu et lors des changements dans Rappels. Si l’accès manque, un bouton permet de le demander; ouvrir le menu seul ne demande aucune autorisation.

Le menu de la cloche propose aussi trois accès rapides : **Rappel pour aujourd’hui** ouvre la saisie avec la date du jour sélectionnée, sans heure; **Liste : …** permet de changer la destination avec une coche sur la liste active; **Ouvrir Rappels** ouvre l’app d’Apple. Le choix de liste est partagé avec la fenêtre de saisie et conservé au prochain lancement. Le sous-menu permet d’actualiser les listes et, au besoin, de demander l’accès à Rappels. Ouvrir le menu seul ne déclenche aucune demande d’autorisation. Une date écrite dans le texte reste prioritaire sur le raccourci Aujourd’hui.

## Exemples reconnus

- `devoir philo demain 8 heures`
- `Appeler Marc demain à 15 h`
- `Dentiste vendredi à 15 h 30`
- `Sortir le gâteau dans 20 minutes`
- `Lire après-demain à midi`
- `Payer le loyer le 1er décembre à 9:45`
- `Rendez-vous le 02/12 à 8h30`
- `Acheter du lait à l’épicerie demain à 18h`

Le lieu reste dans le titre. Les indications de date et d’heure reconnues sont retirées du titre enregistré. Une date sans heure utilise l’heure par défaut, initialement 9 h. Une heure seule vise sa prochaine occurrence. Un jour de semaine seul vise sa prochaine occurrence, à partir de demain. Les dates numériques utilisent jour/mois et, sans année, la prochaine occurrence annuelle.

La détection est une grammaire française locale, pas un modèle d’IA : elle ne comprend pas toutes les formulations, les récurrences ou les jours fériés. Les indications non reconnues peuvent rester dans le titre; vérifier l’aperçu avant de valider. Les heures invalides, dates impossibles, dates passées explicites et plusieurs indications de jour/heure courantes bloquent l’enregistrement. Une saisie sans date reste un rappel sans échéance.

## Compiler et vérifier

Nécessite Xcode ou un outil Swift compatible avec les packages Swift 6.2.

```sh
./scripts/build.sh
./scripts/test.sh
```

Le script produit une app signée localement dans `dist/`. Elle n’est pas notariée pour une distribution publique. Ne pas modifier son identifiant de bundle après avoir accordé l’accès à Rappels. Pour distribuer l’app à d’autres personnes, utiliser une signature Developer ID et la notarisation Apple.

## Projets GitHub consultés

- [Reminders MenuBar](https://github.com/DamascenoRafael/reminders-menubar) : interface de barre de menus, Rappels d’Apple et ajout en langage naturel, licence GPL-3.0.
- [QuickTick](https://github.com/jolleyDesign/QuickTick) : fenêtre globale, dates en anglais et synchronisation facultative avec Rappels, licence MIT.
- [AddToReminders](https://github.com/WickedLynx/AddToReminders--Mac) : ancien projet basé sur les rappels d’iCal.

Cette implémentation est indépendante; aucun code de ces projets n’a été copié.
