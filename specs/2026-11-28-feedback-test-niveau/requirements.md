# Phase 18 — Retour par question au test de niveau

## Contexte

Le test de niveau (étape 2/5 de l'onboarding) sert uniquement à estimer un
niveau A2/B1/B2. Chaque question dispose déjà d'une `explanation_fr` dans
`assets/onboarding/level_test_fr.json`, validée par
`test/level_test_asset_test.dart`, mais jamais affichée. L'apprenant répond
sans savoir s'il a juste : l'occasion d'apprendre est manquée.

L'écran 3/5 précise « C'est une estimation, pas un examen » : une note
chiffrée contredirait ce ton.

## Décision de cadrage

- **Retour immédiat par question**, sans note chiffrée : après sélection, la
  bonne réponse est révélée avec son explication, puis l'apprenant passe à
  la question suivante.
- **Réponse verrouillée** une fois révélée : on ne peut pas changer son
  choix après avoir vu la correction.
- Aucun changement du scoring (`LevelScoring`), du contenu JSON, du
  serveur, ni du contrat de persistance (les réponses déjà enregistrées
  suffisent : la révélation est dérivée).

## Périmètre

### 1. Révélation sur l'écran 2/5

- La réponse choisie est marquée correcte (icône ✓) ou incorrecte (icône ✗) ;
  l'option juste est surlignée quelle que soit la réponse choisie.
- Bloc de retour sous les options : « Bonne réponse ! » ou « La bonne
  réponse est B : … », suivi de l'explication en français.
- « Suivant » reste actif dès la sélection.
- Retour à une question déjà répondue : la révélation est conservée
  (dérivée des réponses persistées, y compris après reprise d'un draft).
- Pas de note chiffrée sur l'écran 3/5.

### 2. Accessibilité et ton

- L'information passe par icône + texte, jamais par la couleur seule ;
  le bloc de retour est annoncé (`liveRegion`).
- Les options révélées ne sont plus annoncées comme boutons ; la réponse
  correcte et le mauvais choix portent un libellé sémantique.
- `textScaler` 2,0 sans débordement (bloc dans la zone défilante).
- Copies au « tu », cohérentes avec le parcours d'entrée.

## Hors périmètre

- Score chiffré ou récapitulatif de réussite
- Modification du scoring, des seuils ou du contenu du test
- Historique détaillé des réponses après l'onboarding
- Changements serveur, CI, autres écrans

## Definition of Done

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers touchés.
- `flutter test` vert, dont de nouveaux tests : révélation correcte,
  révélation incorrecte avec la bonne réponse, verrouillage après
  révélation, conservation de la révélation au retour sur la question.
- Aucun changement serveur (`pytest` inchangé).