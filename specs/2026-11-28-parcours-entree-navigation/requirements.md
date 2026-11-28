# Phase 17 — Parcours d'entrée et navigation

## Contexte

Les phases 1 à 16 livrent la boucle complète et une release distribuable.
L'audit du parcours du 2026-11-28 révèle une expérience d'entrée incohérente :

- écran de lancement blanc/noir sans logo (Android), blanc vide (iOS), bleu
  Flutter par défaut (web) alors que l'icône est verte ;
- onboarding : 4 écrans pour 3 étapes annoncées, numérotation « 2 sur 3 »
  puis « 3 sur 3 », test de niveau avant les intérêts, progression en mémoire
  seulement (quitter = tout perdre), bouton retour qui ferme l'app ;
- intérêts demandés puis jamais relus, niveau qui ne filtre ni ne trie rien ;
- consentement analytics demandé en carte sur « Aujourd'hui », après
  l'onboarding, au milieu du contenu ;
- compte proposé nulle part pendant l'entrée, puis écran de connexion
  inutilisable hors API ;
- paywall qui empile un second lecteur après achat, AppBars hétérogènes,
  retour de révision dépendant de la porte d'entrée, tap notification qui
  détruit la pile de lecture sans sauver l'ancre.

Cette phase reconstruit le parcours d'entrée (lancement → onboarding →
Aujourd'hui) et formalise un contrat de navigation. Elle n'ajoute aucune
mécanique d'apprentissage ni contenu.

## Décisions de cadrage

- **Tutoiement** : la voix produit est le « tu » sur tous les écrans du
  parcours d'entrée et sur les copies touchées par cette phase. Le balayage
  des autres écrans est une dette listée, hors périmètre.
- **Consentement en étape** : le choix analytics devient une étape dédiée de
  l'onboarding, avec choix explicite obligatoire (« Partager » / « Non
  merci »), jamais précoché. Aucun envoi avant le choix.
- **Compte dès l'onboarding** : une étape propose la création de compte, sans
  jamais bloquer : « Continuer sans compte » reste toujours disponible
  (contrainte hors-ligne : la release n'a ni `API_BASE_URL` ni Supabase).
- **Achat → bibliothèque** : le paywall ne navigue jamais dans le lecteur. Il
  rend la main à sa provenance. Depuis une carte de bibliothèque, l'achat
  ramène à la bibliothèque avec le livre déverrouillé ; depuis un écran
  livre verrouillé, il ramène à cet écran, désormais accessible.
- **Un seul parcours d'entrée**, pas de carrousel marketing : splash de
  marque → page de bienvenue → 5 étapes → « Aujourd'hui ».
- **Onboarding reprenable** : chaque étape est persistée ; une fermeture en
  cours se reprend à l'étape quittée ; le retour système remonte d'une étape.
- **Niveau et intérêts réellement utilisés** : ils choisissent le premier
  livre proposé et ordonnent la bibliothèque, avec repli pour ne jamais
  masquer le seul livre disponible.
- Aucun changement serveur ; CI toujours différée ; pas de nouveau secret.

## Périmètre

### 1. Écran de lancement de marque

- Android : `launch_background` (drawable et drawable-v21) avec fond vert
  `#2F5D50` et logo centré ; thème `values-v31` (splash Android 12) avec
  `windowSplashScreenBackground` vert et `windowSplashScreenAnimatedIcon` =
  foreground de l'icône ; `NormalTheme` sur la surface crème
  (`#F7F1E6`) en clair et encre en sombre pour supprimer le flash ;
  `android:label="Storylingo"`.
- iOS : `LaunchScreen.storyboard` avec fond vert et logo centré
  (`LaunchImage` fournie en 1×/2×/3×) ; nom déjà correct.
- Web : loader de marque dans `index.html` (logo sur crème), `theme-color`
  vert ; `manifest.json` : nom « Storylingo », description réelle,
  `background_color` crème, `theme_color` vert (plus de bleu `#0175C2` ni
  « A new Flutter project. »).
- Bootstrap Flutter : échec d'initialisation des préférences → écran
  d'erreur minimal (message + « Réessayer »), jamais un écran figé.
- Critère visuel : icône → splash → première frame sans rupture de couleur
  ni logo manquant, en clair et en sombre.

### 2. Onboarding en 5 étapes

Écran 0, non numéroté : **Bienvenue** (image, promesse « 7 à 10 minutes par
jour », ton « tu », bouton « Commencer »).

| Étape | Contenu | Sortie |
| --- | --- | --- |
| 1/5 | Intérêts : au moins 2 genres, compteur « encore N à choisir » | « Suivant » |
| 2/5 | Test de niveau : 10 QCM, « Question X sur 10 », retour question précédente | « Voir mon niveau » |
| 3/5 | Programme : niveau estimé + aperçu du premier livre choisi | « Suivant » |
| 4/5 | Confidentialité : statistiques anonymes, « Partager » / « Non merci » | choix obligatoire |
| 5/5 | Compte : création si configurée, sinon explication | « Créer mon compte » ou « Continuer sans compte » |

- Numérotation exacte et identique sur les 5 étapes ; aucun écran sans
  compteur au milieu du parcours.
- Persistance à chaque transition : étape courante, réponses du test,
  intérêts, niveau estimé. Fermeture puis relance → reprise à l'étape
  quittée (jamais au début). Migration de schéma sans perte : un
  utilisateur déjà `onboardingCompleted` n'est jamais renvoyé vers
  l'onboarding.
- Retour système : étape précédente (question précédente dans le test),
  réponses conservées ; à l'écran de bienvenue, le retour quitte l'app.
- Échec de chargement du test : état d'erreur avec « Réessayer »
  effectivement atteint (le doublon `loadError`/branche morte est supprimé).
- Fin du parcours : `completeOnboarding` (niveau, intérêts, terminé) puis
  `onboarding_completed` émis (`level`, `interestsCount`) et navigation
  vers `/today`.
- Le niveau et les intérêts sont enregistrés même si l'étape compte est
  abandonnée en cours de route.

### 3. Étape confidentialité

- Reprend le contenu de la carte existante, en « tu » : « Aide-nous à
  améliorer Storylingo », statistiques anonymes (écrans, sessions,
  conversions), jamais le contenu lu ni de données personnelles.
- « Partager » → `analytics_consent_granted` émis, consentement persisté ;
  « Non merci » → consentement refusé persisté, aucun envoi.
- Aucun contournement : « Suivant » inactif tant que le choix n'est pas
  fait ; retour en arrière possible sans effacer un choix déjà fait.
- La carte de consentement sur « Aujourd'hui » disparaît pour les nouveaux
  parcours ; elle reste affichée uniquement pour les installations mises à
  jour dont le consentement est encore vide (chemin de migration).
  L'interrupteur des réglages est conservé tel quel.

### 4. Étape compte

- Supabase configuré : formulaire email/mot de passe (création), branché sur
  `AuthController` ; succès → la synchronisation et le lien d'entitlement
  existants s'appliquent, puis on continue le parcours.
- Sans API/Supabase (cas de la release actuelle) : aucun formulaire mort.
  Message : « La création de compte arrive bientôt ; tu pourras la retrouver
  dans les réglages », bouton « Continuer sans compte ».
- « Continuer sans compte » toujours présent, hors ligne compris ; un échec
  réseau n'invalide jamais la progression de l'onboarding.
- Écran Compte (hors parcours) : si une session est active, il affiche
  l'état du compte et la déconnexion, plus le formulaire de connexion.

### 5. Niveau et intérêts utilisés

- Sélecteur unique du **premier livre** : priorité au niveau exact, sinon
  niveau inférieur le plus proche, puis nombre de genres en commun, puis
  ordre du programme. L'étape 3/5 l'affiche ; « Aujourd'hui » utilise le
  même sélecteur (repli : livre pilote).
- Bibliothèque : tri « pour toi » (même règle), sans jamais masquer un
  livre faute de correspondance : repli sur l'ordre du catalogue.
- Aucune nouvelle donnée factice : avec le pilote unique, les deux règles
  retombent sur lui.

### 6. Contrat de navigation

- **AppBar unique** : `StorylingoAppBar` partout, titre issu d'une table
  centralisée ; retour automatique si la pile le permet ; mêmes actions
  (liste de mots, réglages sur mobile étroit). Plus d'AppBar nue ni de
  titre « Lecture » divergent (gate, entrée livre, lecteur).
- **Retours** :
  - lecteur ouvert depuis « Aujourd'hui » ou « Bibliothèque » → retour à
    l'origine ;
  - récapitulatif de chapitre et fin de révision → « Terminer » ramène à
    l'origine (récapitulatif de révision s'il en existe un, sinon
    l'onglet d'origine), jamais « Aujourd'hui » par défaut ;
  - réglages → compte → retour aux réglages.
- **Notification** : avant `go('/today')`, l'ancre de lecture en cours est
  sauvegardée (la position se persiste aussi à la mise en pause de l'app,
  pas seulement au pop). `reminder_opened` n'est émis que si
  l'onboarding est terminé.
- **Paywall** : ouvert avec une `source` ; `paywall_viewed` émis avec
  `source` (`settings`, `locked_book`, `library`) et `entitlementActive`,
  conformément au contrat de la phase 16 (gate du lecteur →
  `locked_book`, sidebar/abonnement → `settings`). Après achat ou
  restauration : entitlement rafraîchi **puis** fermeture du paywall par
  `pop` ; jamais de `pushReplacement` vers le lecteur, jamais deux lecteurs
  empilés. Depuis une carte : retour bibliothèque, carte déverrouillée.
- **Mobile money** : retour au paywall qui applique la règle ci-dessus ;
  `purchase_*` inchangés.
- **Deep links** : aucune nouvelle entrée externe ; la notification reste
  le seul point d'entrée hors app (décision consignée, réouverture possible
  en phase ultérieure).

### 7. Cohérence produit et états

- Ton unique « tu » sur tous les textes du parcours (bienvenue, test,
  résultat, intérêts, confidentialité, compte, chargements, erreurs).
- Composant d'état unifié (chargement, erreur avec réaction, vide) pour
  « Aujourd'hui » et « Bibliothèque » : plus de dégradé silencieux dans un
  écran et de spinner nu dans l'autre.
- « Aujourd'hui » conserve sa structure ; seule l'insertion de la carte de
  consentement devient conditionnelle (migration).
- `onboarding_completed` et `paywall_viewed` sont désormais réellement
  émis (écart constaté en phase 16), propriétés inchangées, sans PII.

### 8. Tests et vérifications

- Widget/unit : ordre et numérotation des 5 étapes ; reprise après
  fermeture ; retour système étape par étape ; choix de consentement
  obligatoire ; compte hors-ligne non bloquant ; `onboarding_completed`
  émis une fois ; matrice de retour du paywall (4 origines) ; ancre de
  lecture sauvegardée à la pause et au tap notification ; `reminder_opened`
  conditionné à l'onboarding ; table de titres/AppBar ; tri du premier
  livre et repli bibliothèque ; migration de schéma sans réenrôlement.
- Accessibilité des nouveaux écrans : `textScaler` 1,3 / 1,6 / 2,0 sans
  débordement ni perte d'action, cibles ≥ 48 dp, libellés sémantiques,
  contrastes AA conservés.
- Appareil réel : démarrage à froid sans flash ni logo manquant (clair et
  sombre) ; premier lancement complet ; fermeture au milieu du test puis
  reprise ; tap notification pendant une lecture ; achat démo depuis une
  carte → retour bibliothèque déverrouillée ; mise à jour depuis la
  release 1.0.0 (consentement vide → carte toujours affichée).
- Commandes : `flutter analyze`, `dart format` (fichiers de la phase),
  `flutter test` ; aucun changement serveur (`pytest` reste vert sans
  modification).

## Hors périmètre

- Contenu supplémentaire, quiz de compréhension, nouveaux types de cartes,
  dictionnaire libre (phase suivante).
- Deep links universels, App Links/Universal Links.
- Carrousel marketing multi-pages ou site vitrine.
- Internationalisation : l'app reste en français.
- Balayage du tutoiement sur les écrans hors parcours d'entrée.
- OAuth, comptes sociaux, réinitialisation de mot de passe.
- Refonte des écrans Bibliothèque/Progrès au-delà des états unifiés et du
  tri.
- CI, publication store, politique de confidentialité.
- Formatage des 46 fichiers antérieurs non alignés sur Dart 3.14.
- Modification du serveur, du package `money_fusion` ou du paiement mobile
  money.

## Risques et parades

- **Perte de progression d'onboarding** : clés dédiées et testées,
  migration de schéma sans toucher `onboardingCompleted` existant.
- **Utilisateurs existants renvoyés dans l'onboarding** : le garde-fou du
  routeur reste fondé sur `onboardingCompleted` ; test de migration dédié.
- **Consentement déplacé = régression RGPD** : choix explicite, aucun envoi
  avant ; les installations mises à jour gardent la carte ; événement
  `analytics_consent_granted` inchangé.
- **Compte mort hors API** : l'étape se dégrade explicitement en
  explication + sortie locale, testée en mode démo.
- **Régression de navigation** : matrice de retours testée en widget ;
  validation manuelle sur appareil des 4 origines du paywall et du tap
  notification.
- **Splash multi-constructeurs Android** : thème v31 + drawable classique +
  test sur appareil réel (One UI) ; repli visuel neutre si un OEM ignore le
  logo.
- **Dérive du contrat analytics** : réutilisation stricte de la table de la
  phase 16, sources existantes uniquement, tests de propriétés.
- **Tutoiement partiel** : liste des surfaces traitées ; le reste est
  consigné comme dette, pas promis.

## Références

- Audit du parcours 2026-11-28 (constats et traces code du routeur, de
  l'onboarding, du paywall et de la notification).
- `specs/2026-11-26-analytics-notifications-release/requirements.md`
  (contrat d'événements, consentement, release).
- `lib/core/router/app_router.dart`, `lib/features/onboarding/`,
  `lib/features/analytics/presentation/consent_card.dart`,
  `lib/features/billing/presentation/paywall_screen.dart`,
  `lib/features/shell/presentation/storylingo_app_bar.dart`,
  `lib/app.dart`.
- `specs/mission.md` (voix produit, promesse 7–10 min/jour),
  `DESIGN.md` (tokens, splash).