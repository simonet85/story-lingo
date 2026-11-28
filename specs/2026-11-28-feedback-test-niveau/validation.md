# Phase 18 Validation — Retour par question au test de niveau

## Definition of Done

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers touchés.
- `flutter test` vert, dont : révélation correcte, révélation incorrecte avec
  la bonne réponse, verrouillage après révélation, conservation de la
  révélation au retour sur la question.
- Aucun changement serveur.

## Résultat de validation

### Environnement

- Machine : Windows 10.0.26200, Flutter 3.50.1 / Dart 3.14.
- Appareil : Samsung SM-A526B, Android 14 (API 34), build release signée
  avec la clé d'upload.
- Date : 28 novembre 2026.

### Commandes

| Commande | Résultat |
| --- | --- |
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed <fichiers touchés>` | 0 |
| `flutter test` | 386 tests verts (dont 4 nouveaux) |
| `pytest` | inchangé, aucun fichier serveur modifié |

### Constats appareil (SM-A526B, release)

- Test de niveau rejoué après données effacées :
  - question 1 répondue « B : go » (fausse) → option A surlignée verte avec
    ✓, choix B rouge avec ✗, bloc « La bonne réponse est A : went » +
    explication ; options non cliquables ; « Suivant » actif ;
  - question 2 répondue « C : was » (juste) → option C verte avec ✓, bloc
    « Bonne réponse ! » + explication ;
  - TalkBack/arbre d'accessibilité : l'option juste annonce « Bonne
    réponse », le mauvais choix « Ta réponse, incorrecte », les options
    révélées ne sont plus des boutons.

### Écarts assumés

- La note chiffrée évoquée en suggestion n'est pas affichée : l'écran 3/5
  reste une estimation (« pas un examen »), conformément à la décision de
  cadrage.
- La révélation n'existe que pendant l'onboarding : les questions répondues
  restent consultables au retour arrière (dérivées des réponses
  persistées), mais aucun historique après la fin du parcours.

### Conclusion

Le retour par question est livré : bonne réponse révélée avec explication,
verrouillage après réponse, conservation au retour, sans changement du
scoring ni du contenu. `flutter analyze`, le formatage strict des fichiers
touchés et les 386 tests (dont 4 nouveaux) sont verts ; aucun fichier
serveur n'a été modifié.