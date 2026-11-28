# Plan — Phase 17

Branche : `feature/phase-17-parcours-entree` (créée après validation de la
spec).

## 1. Splash et marque

- `tools/brand/generate_app_icons.py` : produire en plus le logo de
  lancement — `android/app/src/main/res/drawable-nodpi/splash_logo.png`
  (512 px, art resserré), les trois tailles iOS
  (`ios/Runner/Assets.xcassets/LaunchImage.imageset/` 1×/2×/3×) et
  `web/icons/splash-logo.png`.
- Android : `values/styles.xml` et `values-night/styles.xml` —
  `NormalTheme` sur `?attr/colorSurface` crème/encre ; nouveau
  `values-v31/styles.xml` (splash Android 12 : fond `#2F5D50`, icône
  animée = foreground) ; `drawable/launch_background.xml` et
  `drawable-v21/launch_background.xml` — fond vert + bitmap
  `@drawable-nodpi/splash_logo` centré ; `AndroidManifest.xml` —
  `android:label="Storylingo"`.
- `res/values/colors.xml` + `colors.xml` nuit : surface crème `#F7F1E6`,
  encre sombre.
- iOS : `LaunchScreen.storyboard` — fond vert, image `LaunchImage` centrée.
- Web : `manifest.json` (nom, description, couleurs) ; `index.html` —
  `theme-color`, loader de marque (logo + fond crème) masqué à la première
  frame.
- `lib/main.dart` : initialisation des préférences en `try/catch` ;
  `lib/core/bootstrap/startup_error_app.dart` — écran minimal
  « Storylingo n'a pas pu démarrer » + « Réessayer » (relance init).

## 2. Onboarding reprenable en 5 étapes

- `lib/core/prefs/prefs_keys.dart` : `onboarding.step`,
  `onboarding.answers`, `onboarding.interests` (brouillon).
- `lib/core/prefs/prefs_repository.dart` : `saveOnboardingDraft` /
  `loadOnboardingDraft` (étape + réponses JSON + intérêts) ;
  `currentSchemaVersion = 2` avec migration : si
  `onboardingCompleted`, brouillon effacé (aucun réenrôlement).
- `lib/features/onboarding/application/onboarding_controller.dart` :
  `OnboardingStep { welcome, interests, levelTest, result, consent,
  account }` ; chargement du brouillon au `build` ; `back()` par étape
  (question précédente dans le test) ; `selectAnswer` persiste chaque
  réponse ; `complete()` → `completeOnboarding` puis
  `onboarding_completed` (`level`, `interestsCount`) ; suppression du
  doublon `loadError` (source unique dans le provider du test).
- Écrans sous `lib/features/onboarding/presentation/` :
  - `interests_screen.dart` passe en étape 1/5 (intérêts d'abord) ;
  - `level_test_screen.dart` en étape 2/5, retour intégré ;
  - `level_result_screen.dart` en étape 3/5, affiche le premier livre
    choisi ;
  - `consent_step.dart` (nouveau) — étape 4/5, extraction du contenu de
    `consent_card.dart`, choix obligatoire ;
  - `account_step.dart` (nouveau) — étape 5/5 ;
  - `onboarding_flow_screen.dart` : `PopScope` (retour étape précédente,
    sortie seulement à la bienvenue), états chargement/erreur unifiés.
- Copies du parcours réécrites au « tu » (bienvenue, test, résultat,
  intérêts, confidentialité, compte, erreurs).

## 3. Consentement et migration

- `lib/features/analytics/presentation/consent_step.dart` : réutilise
  `analyticsConsentProvider` (`grantConsent` / `declineConsent`) ;
  « Suivant » inactif sans choix.
- `lib/features/today/presentation/today_screen.dart` : carte conservée
  uniquement si `onboardingCompleted && consentement == null`
  (installations mises à jour).
- Réglages : aucun changement (interrupteur existant).

## 4. Étape compte et écran Compte

- `account_step.dart` : `authModeProvider` → Supabase : formulaire
  création/connexion réutilisant `AuthController` ; mode dev/sans API :
  texte d'explication + « Continuer sans compte », jamais de formulaire
  inactif. Échec réseau → message, poursuite possible.
- `lib/features/account/presentation/account_screen.dart` : session
  active → carte d'état du compte (email masqué, déconnexion) au lieu du
  formulaire.

## 5. Niveau et intérêts réellement utilisés

- `lib/features/library/application/start_book_provider.dart` (nouveau) :
  sélection du premier livre — niveau exact, sinon inférieur le plus
  proche, puis genres communs, puis ordre du programme ; repli livre
  pilote.
- `lib/features/library/presentation/library_screen.dart` : tri
  « pour toi » avec repli stable sur l'ordre du catalogue ; badge discret
  sur le livre retenu.
- `today_screen.dart` et étape résultat : lecture du même provider.

## 6. Contrat de navigation

- `lib/core/router/route_titles.dart` (nouveau) : table
  route → titre (`Aujourd'hui`, `Bibliothèque`, `Progrès`, `Réglages`,
  `Compte`, `Ma liste de mots`, `Révision`, `Abonnement`, `Paiement
  mobile money`, `Lecture`).
- `lib/features/shell/presentation/storylingo_app_bar.dart` : paramètre
  `showBack` automatique (`canPop`), actions constantes ; remplacement de
  toutes les `AppBar` nues (réglages, compte, mots, révision, paywall,
  mobile money, entrée livre, gate, lecteur).
- `lib/app.dart` : tap notification — sauvegarde de l'ancre de lecture
  avant `go('/today')`, `reminder_opened` émis seulement si onboarding
  terminé.
- `lib/features/reading/presentation/reading_screen.dart` : persistance de
  la position sur `AppLifecycleState.paused` (observer existant) en plus
  du pop.
- `lib/features/billing/presentation/paywall_screen.dart` :
  `PaywallSource { settings, lockedBook, library, readerGate }` →
  propriété `source` du contrat (`readerGate` et `lockedBook` →
  `locked_book`, sidebar abonnement → `settings`) ;
  `paywall_viewed` à l'ouverture ; succès/restauration → rafraîchir
  l'entitlement puis `pop`, suppression du `pushReplacement('/read/...')`.
- `lib/features/reading/presentation/reading_screen.dart` et
  `review_screen.dart` : fin de session — `pop` si un parent existe,
  sinon retour à l'onglet d'origine ; le récap livre ne renvoie plus
  systématiquement à `/today`.

## 7. États unifiés

- `lib/core/ui/async_state_view.dart` (nouveau) : chargement, erreur avec
  action, vide — appliqué à « Aujourd'hui » (manifest/catalogue) et
  « Bibliothèque ».
- « Aujourd'hui » : plus de libellés provisoires trompeurs pendant le
  chargement.

## 8. Tests et validation

- Nouveaux fichiers :
  - `test/onboarding_flow_test.dart` — ordre/numérotation, reprise après
    fermeture, retour système, consentement obligatoire, compte hors
    ligne, `onboarding_completed` unique, migration v1→v2 ;
  - `test/entry_navigation_test.dart` — AppBar/titres, matrice de retour
    paywall (4 origines), retour bibliothèque après achat, ancre de
    lecture à la pause et au tap notification, `reminder_opened` gaté,
    tri du premier livre et repli bibliothèque ;
  - accessibilité : parcours d'entrée à `textScaler` 1,3 / 1,6 / 2,0.
- `test/paywall_test.dart`, `test/reminders_test.dart`,
  `test/program_flow_test.dart` : mise à jour des attentes de navigation.
- Validation appareil (SM-A526B, builds profile puis release) : démarrage
  sans flash (clair/sombre), premier parcours complet, reprise après
  fermeture au test, tap notification en lecture, achat démo depuis une
  carte, mise à jour depuis 1.0.0 (carte de consentement conservée).
- `flutter analyze` 0 issue ; `dart format` sur les fichiers de la phase ;
  `flutter test` vert ; `pytest` inchangé (aucun fichier serveur).

## Ordre d'exécution

1 → 2 → 3 → 4 → 5 → 6 → 7 → 8. Les tranches 2 à 4 partagent la machine à
états de l'onboarding et se livrent ensemble ; la tranche 6 peut avancer
en parallèle de la 5 après la table de titres.