# Phase 19 Validation — Contenu supplémentaire : un second livre B1

## Definition of Done

Voir `requirements.md` §Definition of Done. Récapitulatif :

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers de la
  phase.
- `flutter test` vert (catalogue multi-livres, sélection, livre actif,
  nouveau pack, outils).
- `pytest server/tests tools/content/tests` vert, dont `validate_packs` sur
  les deux packs.
- Validation SM-A526B en release : deux livres, onboarding B1 → Speckled
  Band, « Aujourd'hui » sur le livre actif, Lire + Écouter synchronisé,
  dictionnaire au tap, révision après fin de chapitre, non-régression
  Sleepy Hollow.
- Aucun changement serveur.

## Résultat de validation

### Environnement

- Machine : Windows 10.0.26200, Flutter 3.50.1 / Dart 3.14.
- Appareil : le SM-A526B n'était pas branché au moment de la validation ;
  le parcours complet a été rejoué sur l'émulateur `emulator-5554`
  (1080 × 2400, densité 420) avec l'APK release `app-release.apk`
  (65,3 Mo) installé après `pm clear`.
- Serveur : `.venv-server` local, code serveur inchangé.
- Date : 29 novembre 2026.

### Commandes

| Commande | Résultat |
| --- | --- |
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed <fichiers de la phase>` | 0 |
| `flutter test` | 409 tests verts |
| `.venv-server/Scripts/python -m pytest server/tests tools/content/tests` | 171 tests verts, dont `validate_packs` |
| `flutter build apk --release` | `app-release.apk` 65,3 Mo, code 0 |

### Outillage de validation des packs

- `tools/content/validate_packs.py` passe sur les deux packs embarqués :
  `OK sleepy-hollow-a2`, `OK speckled-band-b1`, `2 pack(s) validé(s)`.
- 10 cas pytest couvrent les rejets : timing audio désaligné, `durationMs`
  avant le dernier `endMs`, MP3 manquant, `vocabId` inconnu, vocabulaire
  orphelin, numéro de chapitre dupliqué, `genres` invalides, et le code
  de sortie du CLI (0 / 1).

### Constats émulateur (release)

- **Onboarding → B1** : intérêts Policier & mystère + Aventure, test de
  niveau 10/10 questions joué avec les réponses justes sur A2/B1 et trois
  erreurs volontaires sur les questions B2 → « Ton niveau estimé :
  B1 · Intermédiaire ». L'étape 3/5 propose « Ton premier livre : The
  Speckled Band — La Bande mouchetée », soit le pack B1 choisi par niveau
  exact.
- **Aujourd'hui** : « THE SPECKLED BAND, Jour 1 sur 28 », chapitre 1
  « A Frightened Visitor », CTA « Commencer la session » ; après lecture,
  « Série de 1 jour » et « 8 cartes à réviser ».
- **Bibliothèque** : deux livres embarqués visibles — Sleepy Hollow (A2,
  « Lire le chapitre 1 ») et The Speckled Band (B1, badge « Pour toi »).
  Après la session, le CTA Speckled devient « Relire le chapitre 1 ».
- **Lire + Écouter synchronisé** : sélecteur Lire / Écouter /
  Lire + Écouter ; transport présent (0:00 / 2:19, ±15 s, vitesse 1.0×) ;
  lecture lancée jusqu'à 0:17 puis 0:55 avec surlignage karaoké qui suit
  la phrase (« …that someone wants to kill me », puis « …accident years
  before ») et défilement automatique.
- **Dictionnaire au tap** : tap sur « terrified » → fiche « /ˈter.ə.faɪd/,
  adjectif, terrifié, extremely afraid », exemple et « Écouter » ;
  « Ajouter à ma liste de mots » met le badge de liste à 1.
- **Fin de chapitre → révision** : « Terminer le chapitre » →
  « Chapitre terminé · Jour 1 validé · série de 1 j », 12 mots
  rencontrés, « 8 nouveaux mots ajoutés à votre révision · 8 cartes
  prêtes à réviser », puis « Réviser ces mots » → « Révision · Carte 1
  sur 8 » (première carte : terrified).
- **Non-régression Sleepy Hollow** : ouverture de « A Quiet Valley »
  (A2), mode Lire + Écouter restauré, audio 0:00 / 2:23 chargé, mots
  annotés (Sleepy Hollow, Mist, haunted, headless…) toujours tapables.
- **Progrès** : Jour 1 sur 28, série 1 j, 3 min lues, 8 mots en révision.

Captures : `build/validation-shots/05-today.png`, `06-library.png`,
`08-read-listen.png`, `09-karaoke.png`, `12-dictionary.png`,
`13-chapter-done.png`, `14-review.png`, `15-sleepy-regression.png`,
`16-today-after.png`, `17-progress.png`.

### Écarts assumés

- **Appareil physique absent** : le SM-A526B n'était pas connecté ; la
  validation release a été faite sur l'émulateur. Le même APK signé est
  prêt pour un dernier passage sur le téléphone.
- **Règle de sélection B2** : `requirements.md` §3 prévoyait initialement
  « A2 et B2 → Sleepy Hollow, B1 → Speckled Band ». La règle validée en
  phase 17 (niveau exact, sinon niveau inférieur le plus proche) donne
  B2 → Speckled Band ; la règle de sélection a été conservée et le
  requirements amendé, avec un test dédié (`embedded_catalogue_test`).
  Vérifié sur émulateur : un profil B2 (10/10 au test) reçoit bien
  Speckled Band.
- **Pack corrompu** : un pack embarqué illisible est ignoré et les autres
  livres restent affichés ; l'écran « Impossible de charger la
  bibliothèque » n'apparaît que si aucun pack ne se charge. Couvert par
  le test « a corrupt embedded pack does not hide the other books ».

### Conclusion

Toutes les commandes sont vertes et le parcours complet — onboarding B1 →
Speckled Band, bibliothèque à deux livres, lecture audio synchronisée,
dictionnaire, révision, régression Sleepy Hollow — a été vérifié sur le
build release. Seul le passage sur téléphone physique reste à faire quand
le SM-A526B sera branché.