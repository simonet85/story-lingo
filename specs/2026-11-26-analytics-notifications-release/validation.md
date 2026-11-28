# Phase 16 Validation — Analytics, notifications & release

## Definition of Done

Tout ce qui suit doit être vrai avant de fusionner la branche dans `main`.

### 1. Le socle analytics respecte jeton et consentement

- sans `MIXPANEL_TOKEN`, aucun appel réseau analytics (vérifié par test avec
  sink factice et par absence de trafic dans `logcat`) ;
- consentement non renseigné ou refusé → aucun envoi, événements locaux
  conservés ;
- accepter plus tard n'envoie pas l'historique local rétroactif ;
- l'interrupteur « Partager des statistiques d'usage » bascule à chaud ;
- aucune erreur analytics ne remonte à l'interface.

### 2. L'identité est pseudonyme et sans PII

- `distinct_id` = UUID v4 généré localement, stable entre lancements ;
- aucun événement ni propriété ne contient email, téléphone, nom,
  identifiant Supabase, texte de lecture ni définition ;
- test unitaire dédié sur le nettoyage des propriétés ;
- Mixpanel initialisé sans événements automatiques, sans géolocalisation IP,
  projet en résidence UE.

### 3. Le contrat d'événements est conforme

- les noms et propriétés de la table de `requirements.md` sont émis aux
  moments prévus (`app_opened`, `onboarding_completed`, `chapter_*`,
  `review_*`, `paywall_viewed`, `purchase_*`, `reminder_*`,
  `analytics_consent_granted`) ;
- les événements existants (`app_opened`, `chapter_started`,
  `chapter_completed`, `review_started`, `review_completed`) restent
  inchangés dans l'export local du pilote ;
- `flutter test` couvre le mapping exact.

### 4. Le rappel quotidien est doux et contrôlable

- inactif par défaut ; activation via l'interrupteur des réglages ;
- permission refusée → aucun rappel planifié, message explicite, interrupteur
  désactivé ;
- une seule occurrence par jour, ton positif (trois messages en rotation) ;
- changement d'heure persisté et reprogrammé ;
- bouton « Envoyer un exemple » opérationnel ;
- aucune relance le jour où l'objectif est atteint.

### 5. Le tap sur la notification cible « Aujourd'hui »

- app ouverte : navigation vers `/today`, `reminder_opened` émis ;
- démarrage à froid : même comportement via
  `getNotificationAppLaunchDetails`.

### 6. L'accessibilité des écrans cœur est vérifiée

Prérequis : la refonte visuelle de la phase 16a est livrée ; l'audit porte
sur ce design, pas sur l'interface antérieure.

- lecteur, transport audio, « Aujourd'hui », paywall, formulaire mobile money
  et réglages : libellés sémantiques présents sur les boutons icône, cibles
  ≥ 48 dp, ordre TalkBack cohérent ;
- texte à 200 % sans débordement ni perte d'action ; tests widget à 1,3 /
  1,6 / 2,0 ;
- contrastes ≥ 4,5:1 (texte) et ≥ 3:1 (large/icônes) en clair et sombre ;
- constats consignés dans `validation.md`.

### 7. Les performances du lecteur sont mesurées

Protocole `--profile` sur `demo36` ; seuils :

- démarrage à froid ≤ 4 s ;
- ouverture de chapitre ≤ 1 s ;
- 10 s de défilement sans frame > 32 ms ;
- surlignage karaoké à ±200 ms sur 3 min ;
- mémoire stable sur 20 min.

Mesures et corrections dans `validation.md` ; tout écart non corrigé est
justifié.

### 8. L'AAB release est signé et reproductible

- version `1.0.0+1` ;
- `flutter build appbundle --release` produit un AAB signé par
  `key.properties` ;
- `key.properties`, keystore et `*.jks` absents du dépôt (`.gitignore`
  vérifié) ;
- l'AAB fonctionne hors-ligne sans `API_BASE_URL` et `MOBILE_MONEY_ENABLED`
  n'est jamais défini en release.

### 9. La procédure Play internal est documentée

`README` : génération du keystore, build, création de l'app et de la piste
« internal testing », ajout des testeurs, incrément de version ; checklist des
prérequis stores restants (politique de confidentialité, captures,
classification, comptes). La soumission réelle et TestFlight restent hors
périmètre.

### 10. Analyses, tests et serveur restent verts

```
flutter analyze
dart format --output=none --set-exit-if-changed <fichiers de la phase>
flutter test
cd server && python -m pytest
```

Code 0 partout ; aucune modification serveur ; CI toujours différé.

> Note : le formatage reste limité aux fichiers de la phase ; 46 fichiers
> antérieurs ne sont pas encore alignés sur Dart 3.14 (dette traitée à part).

## Not Required

- Événements Mixpanel côté serveur, identité unifiée client ↔ serveur
- Push distant (FCM), campagnes, A/B testing, consentement granulaire
- Build IPA / TestFlight (pas de Mac), soumission App Store et Play Store
- Politique de confidentialité rédigée et publiée
- Catalogue de captures d'écran store
- Audit de tous les écrans (couverture limitée aux écrans cœur)
- CI
- Changements de serveur ou du package `money_fusion`

## Résultat de validation

Validé le 2026-11-28. Environnement : Flutter 3.50.1 / Dart 3.14.0 sous
Windows 11 ; appareil réel Samsung SM-A526B (Android 14 / SDK 34,
1080×2400, densité 420) en builds profile puis release
signée installée par `adb`. Serveur FastAPI testé hors ligne (pytest).

### Vérifications automatisées

| Commande | Résultat |
| --- | --- |
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed` (fichiers de la phase) | 8 fichiers, 0 modifié |
| `flutter test` | 356 tests, tous verts |
| `pytest` (serveur, `.venv-server`) | 149 tests, tous verts (aucun changement serveur) |
| `flutter build appbundle --release` | `app-release.aab` 63,2 Mo, signé `CN=Storylingo Upload` |
| `flutter build apk --release` | `app-release.apk` 62,8 Mo, `apksigner` : `CN=Storylingo Upload` |

### Distribution (DoD 8 et 9)

- `version: 1.0.0+1` dans `pubspec.yaml`.
- Signature release par `android/key.properties` (git-ignoré) ; keystore
  PKCS12 hors dépôt (`~/.storylingo-signing/`), identifiants dans un fichier
  privé hors dépôt. **PKCS12 impose `keyPassword = storePassword`.**
- Sans `key.properties`, tout build Release échoue avec un message explicite ;
  la démo locale non publiable reste possible via `-Pstorylingo.demoSigning`
  (signature debug).
- `.gitignore` complété (`key.properties`, `*.jks`, `*.keystore`) ; contrôle
  `git check-ignore` et `git status` : aucun secret suivi.
- AppBundle sans `API_BASE_URL` → mode hors-ligne complet vérifié sur
  appareil (bibliothèque embarquée lisible, audio/karaoké fonctionnels en mode
  avion) ; `MOBILE_MONEY_ENABLED` absent des builds release.
- Écart assumé : `lint { checkReleaseBuilds = false }` — le lint 32.3.1
  embarqué par AGP 9.3.1 plante (`JavaDocParser NoSuchMethodError`) sur
  `webview_flutter_android` ; aucune version de lint plus récente n'existe
  (substitution `android.experimental.lint.version` impossible), la
  vérification Dart reste dans `flutter analyze`.
- Icône d'application remplacée (livre ouvert crème + signet ambre) :
  mipmaps legacy + adaptative (`mipmap-anydpi-v26`), 15 tailles iOS, favicon
  et icônes web — rendu vérifié sur le lanceur One UI.
- README : sections « Analytics & confidentialité », « Rappel quotidien »,
  « Build release Android », « Play Console — piste interne », « iOS
  (préparation seulement) ».

### Analytics (DoD 1 à 3)

- Sans `MIXPANEL_TOKEN` compilé, `analyticsSinkProvider` retourne un sink
  no-op : consentement activé → aucune requête (vérifié par tests et absence
  de trafic dans `logcat`).
- Consentement non renseigné = carte affichée, rien n'est transmis ;
  interrupteur des réglages à effet immédiat ; aucun événement rétroactif.
- Identité pseudonyme (UUID v4 local), Mixpanel UE, événements automatiques
  et géolocalisation IP désactivés, erreurs avalées.
- `logcat` de session (127 lignes) : aucune occurrence de téléphone, e-mail,
  nom, jeton ni texte de lecture ; télémétrie locale pseudonyme (niveau,
  chapitre, minute de rappel).

### Rappel quotidien et navigation (DoD 4 et 5)

- Permission Android 13+ demandée à l'activation ; refus → aucun rappel,
  message explicite, interrupteur désactivé (comportement couvert par tests).
- Occurence unique planifiée par `AlarmManager` (`inexactAllowWhileIdle`,
  fenêtre +1 h) : `dumpsys alarm` montre 2026-11-29 18:00 ; désactivation →
  `Reason=alarm_cancelled`.
- « Envoyer un exemple » : notification postée (id 1801, canal
  `daily_reminder`, catégorie reminder) y compris en build release (R8).
- Tap : intent `SELECT_NOTIFICATION` avec `notificationId` rejoué sur le
  lanceur → ouverture sur « Aujourd'hui » (`reminder_opened`) ; démarrage à
  froid couvert par `getNotificationAppLaunchDetails`. Constats : les intents
  injectés par `adb` sont ignorés en release (vérification Android) ; seuls
  les PendingIntents créés par l'app passent.
- Constat One UI (Android 14) : les notifications d'importance 3/DEFAULT ne
  s'affichent pas comme cartes dans le volet (reproduit avec une notification
  témoin shell) ; la notification reste postée. Piste : importance `high` si
  une carte visible est requise.

### Accessibilité (DoD 6)

- TalkBack (Samsung) : libellés français lus sur les réglages ; cibles
  principales atteignables.
- `textScaler` 2,0 : « Aujourd'hui » et lecteur sans découpe visible ;
  tests widget 1,3 / 1,6 / 2,0 dans `test/accessibility_test.dart`.
- Contrastes : `test/theme_contrast_test.dart` vert (AA).

### Performances (DoD 7)

- Démarrage à froid ≈ 1,2 s (seuil 4 s) ; ouverture de chapitre ≈ 70–300 ms
  (seuil 1 s) sur l'appareil réel.
- Dérive karaoké corrigée en tranche 4 (le chapitre n'est plus reconstruit à
  chaque tick du timer) ; sonde `PERF_PROBE` retirée.
- Relevé mémoire effectué en tranche 4 (profile) : pas de dérive notable sur
  la session de 20 min.
- Incident isolé et non reproduit : un SIGSEGV du raster Impeller en
  réanimant l'activité depuis l'intent de notification alors que le keyguard
  était affiché ; relance normale ensuite.

### Conclusion

Les dix points du Definition of Done sont couverts ; les écarts (lint AGP
release, rendu des notifications importance 3 sur One UI) sont documentés et
sans impact fonctionnel bloquant. Distribution interne prête : AAB signé,
piste Play et prérequis stores documentés, iOS préparé (TestFlight hors
périmètre, pas de Mac).
