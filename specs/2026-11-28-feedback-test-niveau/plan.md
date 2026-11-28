# Plan — Phase 18

## Tranche 1 — Révélation et verrouillage

- `lib/features/onboarding/presentation/level_test_screen.dart` :
  - `_AnswerOption` reçoit `revealed` et `correct` ; couleurs
    `primaryContainer` (bonne réponse) / `errorContainer` (mauvais choix),
    icônes `check_circle` / `cancel` avec libellés sémantiques ;
  - `onTap` nul quand la question est déjà répondue (verrouillage) ;
  - nouveau bloc `_AnswerFeedback` sous les options : titre (bonne réponse
    ou correction avec la lettre) + `explanationFr`, dans un `AppCard`,
    annoncé en `liveRegion`.
- `test/onboarding_flow_test.dart` : tests widget
  - bonne réponse → « Bonne réponse ! » + explication ;
  - mauvaise réponse → « La bonne réponse est … » + explication ;
  - verrouillage : retaper une autre option ne change pas la révélation ;
  - retour sur une question répondue → révélation conservée.

## Tranche 2 — Validation

- `flutter analyze`, format des fichiers touchés, `flutter test` (suite
  complète, dont les boucles a11y 1,3 / 1,6 / 2,0 qui traversent le test de
  niveau).
- `pytest` inchangé (aucun fichier serveur).
- Remplir `validation.md`.