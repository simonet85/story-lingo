# Storylingo

> Améliore ton anglais en 28 jours avec des livres adaptés.

Application Flutter d'apprentissage de l'anglais par lecture et écoute de classiques adaptés, pour francophones A2–B2, en sessions de 7 à 10 minutes par jour. Cibles publiées : iOS + Android ; une build web sert de tableau de bord de consultation.

## Inputs stakeholders

- **Produit** : immersion par *graded readers*, lecture + audio synchronisés, vocabulaire contextualisé, parcours guidé de 28 jours, sessions ultra-courtes.
- **Technique** : iOS + Android, hors-ligne robuste, streaming audio optimisé, analytics produit.
- **Business** : freemium, abonnement premium (bibliothèque illimitée, SRS complet, téléchargements, statistiques détaillées).

## Décisions de la constitution

| Décision | Choix |
|---|---|
| Nom | Storylingo |
| Client mobile | Flutter |
| Backend | Python FastAPI + PostgreSQL (Supabase optionnel ; comptes email + mot de passe natifs) |
| Stratégie de livraison | MVP offline-first : pack pilote embarqué, puis API, comptes et sync |

## Specs

- [Mission](specs/mission.md)
- [Tech stack](specs/tech-stack.md)
- [Roadmap](specs/roadmap.md)
- Feature spec — Fondations & Onboarding (phases 1–2) : [plan](specs/2026-11-21-fondations-onboarding/plan.md) · [requirements](specs/2026-11-21-fondations-onboarding/requirements.md) · [validation](specs/2026-11-21-fondations-onboarding/validation.md)
- Feature spec — Modèle de contenu & pack pilote (phase 3) : [plan](specs/2026-11-21-modele-contenu-pack-pilote/plan.md) · [requirements](specs/2026-11-21-modele-contenu-pack-pilote/requirements.md) · [validation](specs/2026-11-21-modele-contenu-pack-pilote/validation.md)
- Feature spec — Lecteur (phase 4) : [plan](specs/2026-11-21-lecteur/plan.md) · [requirements](specs/2026-11-21-lecteur/requirements.md) · [validation](specs/2026-11-21-lecteur/validation.md)
- Feature spec — Audio & synchronisation karaoké (phase 5) : [plan](specs/2026-11-21-audio-karaoke/plan.md) · [requirements](specs/2026-11-21-audio-karaoke/requirements.md) · [validation](specs/2026-11-21-audio-karaoke/validation.md)
- Feature spec — Dictionnaire au tap (phase 6) : [plan](specs/2026-11-21-dictionnaire-tap/plan.md) · [requirements](specs/2026-11-21-dictionnaire-tap/requirements.md) · [validation](specs/2026-11-21-dictionnaire-tap/validation.md)
- Feature spec — Vocabulaire & répétition espacée (phase 7) : [plan](specs/2026-11-22-vocabulaire-repetition-espacee/plan.md) · [requirements](specs/2026-11-22-vocabulaire-repetition-espacee/requirements.md) · [validation](specs/2026-11-22-vocabulaire-repetition-espacee/validation.md)
- Feature spec — Programme 28 jours (phase 8) : [plan](specs/2026-11-22-programme-28-jours/plan.md) · [requirements](specs/2026-11-22-programme-28-jours/requirements.md) · [validation](specs/2026-11-22-programme-28-jours/validation.md)
- Feature spec — Boucle pilote complète (phase 9) : [plan](specs/2026-11-22-boucle-pilote-complete/plan.md) · [requirements](specs/2026-11-22-boucle-pilote-complete/requirements.md) · [validation](specs/2026-11-22-boucle-pilote-complete/validation.md)
- Feature spec — API contenu & catalogue (phase 10) : [plan](specs/2026-11-22-catalogue-import-epub/plan.md) · [requirements](specs/2026-11-22-catalogue-import-epub/requirements.md) · [validation](specs/2026-11-22-catalogue-import-epub/validation.md)
- Feature spec — Comptes & synchronisation (phase 11) : [plan](specs/2026-11-22-comptes-synchronisation/plan.md) · [requirements](specs/2026-11-22-comptes-synchronisation/requirements.md) · [validation](specs/2026-11-22-comptes-synchronisation/validation.md)
- Feature spec — Hors-ligne complet (phase 12) : [plan](specs/2026-11-22-hors-ligne-complet/plan.md) · [requirements](specs/2026-11-22-hors-ligne-complet/requirements.md) · [validation](specs/2026-11-22-hors-ligne-complet/validation.md)
- Feature spec — Freemium & paywall (phase 13) : [plan](specs/2026-11-22-freemium-paywall/plan.md) · [requirements](specs/2026-11-22-freemium-paywall/requirements.md) · [validation](specs/2026-11-22-freemium-paywall/validation.md)
- Feature spec — Paiement mobile money backend (phase 14) : [plan](specs/2026-11-25-paiement-mobile-money/plan.md) · [requirements](specs/2026-11-25-paiement-mobile-money/requirements.md) · [validation](specs/2026-11-25-paiement-mobile-money/validation.md)
- Feature spec — Paiement mobile money dans l'app (phase 15) : [plan](specs/2026-11-25-paiement-mobile-money-app/plan.md) · [requirements](specs/2026-11-25-paiement-mobile-money-app/requirements.md) · [validation](specs/2026-11-25-paiement-mobile-money-app/validation.md)
- Feature spec — Back-office contenu (phase 14a) : [plan](specs/2026-11-23-backoffice-contenu/plan.md) · [requirements](specs/2026-11-23-backoffice-contenu/requirements.md) · [validation](specs/2026-11-23-backoffice-contenu/validation.md)
- Feature spec — CRUD complet du back-office (phase 14b) : [plan](specs/2026-11-23-backoffice-crud/plan.md) · [requirements](specs/2026-11-23-backoffice-crud/requirements.md) · [validation](specs/2026-11-23-backoffice-crud/validation.md)
- Feature spec — Refonte visuelle mobile & web (phase 16a) : [plan](specs/2026-11-26-refonte-visuelle-mobile-web/plan.md) · [requirements](specs/2026-11-26-refonte-visuelle-mobile-web/requirements.md) · [validation](specs/2026-11-26-refonte-visuelle-mobile-web/validation.md)
- Feature spec — Analytics, notifications & release (phase 16) : [plan](specs/2026-11-26-analytics-notifications-release/plan.md) · [requirements](specs/2026-11-26-analytics-notifications-release/requirements.md) · [validation](specs/2026-11-26-analytics-notifications-release/validation.md)
- Feature spec — Comptes natifs email + mot de passe (phase 21) : [plan](specs/2026-11-30-auth-native/plan.md) · [requirements](specs/2026-11-30-auth-native/requirements.md) · [validation](specs/2026-11-30-auth-native/validation.md)

## Interface

Le monde visuel est « papier crème et encre » : primary vert Storylingo
(`#2F5D50`), surfaces crème `#F7F1E6` (sombre `#101614`), accent ambre,
cartes `#FFFCF5` / `#161D1A`, rayons 20–24 px. Typographie Material 3, titres
en gras, lecteur plafonné à 680 px de largeur de ligne. Tokens dans
`lib/core/theme/app_tokens.dart`, `ColorScheme` clair/sombre explicites dans
`lib/core/theme/app_theme.dart`. Les contrastes AA des paires clés sont
vérifiés par `test/theme_contrast_test.dart`.

La coquille s'adapte en trois temps : barre de navigation basse (< 720 px),
rail avec libellés (720–960 px), barre latérale (≥ 960 px). En large, les
onglets passent en tableau de bord (Aujourd'hui : indicateurs, session,
mots du jour et activité récente ; Bibliothèque en grille ; lecteur à deux
volets). `DESIGN.md` décrit le système.

## Analytics & confidentialité

Les statistiques d'usage sont **désactivées par défaut**. Une carte de
consentement s'affiche sur « Aujourd'hui » après l'onboarding ; le choix est
mémorisé et modifiable à tout moment dans Réglages > Confidentialité (effet
immédiat).

- Sans `MIXPANEL_TOKEN` (`--dart-define`), aucun client analytics n'est
  initialisé : aucune requête réseau, même avec consentement.
- Identité pseudonyme : UUID v4 généré localement, Mixpanel en résidence UE
  (`api-eu.mixpanel.com`), géolocalisation par IP et événements automatiques
  désactivés.
- Événements émis : `app_opened`, `onboarding_completed`, `chapter_started`,
  `chapter_completed`, `review_started`, `review_completed`, `paywall_viewed`,
  `purchase_started`, `purchase_completed`, `purchase_failed`,
  `reminder_enabled`, `reminder_opened`, `analytics_consent_granted`.
- Propriétés primitives uniquement ; jamais de nom, e-mail, téléphone, texte
  lu, définition ni identifiant en propriété. Toute erreur analytics est
  avalée et ne bloque jamais le produit.
- La télémétrie locale (Réglages > Données de test) reste sur l'appareil,
  indépendamment du consentement.

```bash
flutter build appbundle --release --dart-define=MIXPANEL_TOKEN=<jeton>
```

Le jeton n'est jamais versionné : il est fourni au build.

## Rappel quotidien

Réglages > « Rappel quotidien » : interrupteur, heure (défaut 18:00) et
bouton « Envoyer un exemple ».

- La permission est demandée à l'activation (Android 13+ `POST_NOTIFICATIONS`,
  iOS `requestAuthorization`). Refus → aucun rappel planifié, message explicite.
- Une seule occurrence planifiée (minuterie inexacte *allow while idle*),
  reprogrammée au démarrage, au changement d'heure et après la complétion du
  jour ; objectif atteint → prochaine occurrence le lendemain.
- Trois messages doux en rotation quotidienne ; le tap ouvre l'onglet
  « Aujourd'hui » (`reminder_opened`).
- Rendu dépendant du système : sur One UI (Android 14), une notification
  d'importance 3 peut ne pas apparaître comme carte dans le volet, tout en
  restant postée.

## Paiement mobile money (démo Android)

Le paiement mobile money est désactivé par défaut (`MOBILE_MONEY_ENABLED`). Il
cible Android uniquement : vendre un abonnement numérique hors des stores ne
peut pas être publié sur les stores, et iOS n’est pas vérifié. Le package
`money_fusion` est consommé depuis Git, épinglé au tag `v0.3.0`.

Prérequis : serveur local, faux MoneyFusion et émulateur Android. Le venv
`.venv-server` et l’installation des dépendances sont décrits dans
« Catalogue serveur ». L’alias `10.0.2.2` désigne la machine hôte vue depuis
l’émulateur ; le cleartext HTTP n’est autorisé qu’en debug
(`android/app/src/debug/AndroidManifest.xml`).

```bash
# 1. Serveur (écoute sur toutes les interfaces pour l’émulateur)
export STORYLINGO_DEV_AUTH=1
export STORYLINGO_PUBLIC_BASE_URL=http://10.0.2.2:8000
export STORYLINGO_MONEYFUSION_API_URL=http://127.0.0.1:8091/payments
export STORYLINGO_MONEYFUSION_STATUS_BASE_URL=http://127.0.0.1:8091
.venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app \
  --factory --host 0.0.0.0 --port 8000

# 2. Faux MoneyFusion (page de paiement, statut, webhook)
dart run tool/fake_moneyfusion/server.dart

# 3. App
flutter run \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000 \
  --dart-define=MOBILE_MONEY_ENABLED=true \
  --dart-define=MONEYFUSION_STATUS_BASE_URL=http://10.0.2.2:8091
```

Se connecter, ouvrir l’abonnement puis « Payer par mobile money ». La page
factice propose « Payer » et « Annuler ». L’activation vient du webhook serveur
(`source = "moneyfusion"`), pas du statut affiché par le checkout. Le faux
serveur n’appelle jamais MoneyFusion et ne journalise ni téléphone ni nom.

iOS, le web et les builds release restent hors périmètre de cette démo.

## Catalogue serveur

Les trois starters A2/B1/B2 (`sleepy-hollow-a2`, `speckled-band-b1`,
`frankenstein-b2`) sont embarqués dans l'app. Les trois autres livres
(`wizard-oz-a2`, `jekyll-hyde-b1`, `rue-morgue-b2`) sont publiés côté serveur
comme packs payants et téléchargés à la demande.

### Prérequis serveur local

```bash
python -m venv .venv-server
.venv-server/Scripts/python.exe -m pip install -r server/requirements.txt

export STORYLINGO_DEV_AUTH=1
export STORYLINGO_CONTENT_DIR=server/data/packs
export STORYLINGO_PUBLIC_BASE_URL=http://10.0.2.2:8000
.venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app \
  --factory --host 0.0.0.0 --port 8000
```

`STORYLINGO_CONTENT_DIR` est le dossier où les packs publiés sont copiés et
servis. `STORYLINGO_PUBLIC_BASE_URL` doit être l'URL vue par le client (alias
`10.0.2.2` depuis un émulateur Android) pour que les manifestes pointent vers
des fichiers joignables. `STORYLINGO_DEV_AUTH=1` active les routes `dev-*` ;
sans lui, elles répondent 404.

Lancer le serveur dans un terminal et garder un autre terminal pour la
publication : les packs sont lus depuis `STORYLINGO_CONTENT_DIR`.

### Publier les packs payants

```bash
export STORYLINGO_CONTENT_DIR=server/data/packs
export STORYLINGO_PUBLIC_BASE_URL=http://10.0.2.2:8000

for pack in wizard-oz-a2 jekyll-hyde-b1 rue-morgue-b2; do
  .venv-server/Scripts/python.exe server/scripts/publish_pack.py \
    "assets/content/$pack" --paid
done
```

`--free` publie un livre accessible sans abonnement. Pour reproduire la
matrice API à six livres, publier aussi les trois starters en `--free`
(l'app les affiche de toute façon depuis l'embarqué) :

```bash
for pack in sleepy-hollow-a2 speckled-band-b1 frankenstein-b2; do
  .venv-server/Scripts/python.exe server/scripts/publish_pack.py \
    "assets/content/$pack" --free
done
```

### Build visant l'API

Le cleartext HTTP n'est autorisé qu'en debug
(`android/app/src/debug/AndroidManifest.xml`) : la validation locale contre
une API en `http://` se fait avec une build debug.

```bash
flutter run --debug \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Une build release doit viser une API **HTTPS** ; un AAB release pointant sur
`http://…` ne peut pas joindre le serveur (Android et Flutter refusent le
cleartext hors debug).

```bash
flutter build appbundle --release \
  --dart-define=API_BASE_URL=https://api.example.com
```

Sans `API_BASE_URL`, l'app reste en mode hors-ligne complet : les trois
starters embarqués et les packs déjà téléchargés restent disponibles, aucun
nouveau téléchargement n'est possible. Aucun secret n'est requis pour cette
build ; `MOBILE_MONEY_ENABLED` reste absent. Voir « Build release Android »
pour la signature.

### Vérifier le 403 puis l'accès après `dev-grant`

`STORYLINGO_DEV_AUTH=1` expose aussi `POST /v1/auth/dev/login`, réservé aux
vérifications curl ci-dessous. L'app se connecte avec l'authentification
email + mot de passe décrite dans « Comptes ».

```bash
TOKEN=$(curl -s -X POST http://127.0.0.1:8000/v1/auth/dev/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"demo@storylingo.local"}' \
  | .venv-server/Scripts/python.exe -c \
    "import json,sys; print(json.load(sys.stdin)['accessToken'])")

# Livre payant sans abonnement actif : 403
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/books/rue-morgue-b2/download

# Abonnement de démonstration (30 jours par défaut)
curl -s -X POST -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{}' \
  http://127.0.0.1:8000/v1/entitlements/dev-grant

# Le même téléchargement passe à 200
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/books/rue-morgue-b2/download

# Révocation : de nouveau 403
curl -s -X POST -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/entitlements/dev-revoke

curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/books/rue-morgue-b2/download
```

Sans `STORYLINGO_DEV_AUTH=1`, les routes `dev-*` répondent 404.

## Comptes (email + mot de passe)

Quand Supabase n'est pas configuré, l'app crée les comptes dans l'API
Storylingo : email + mot de passe (8 caractères minimum), mot de passe
haché avec scrypt, jeton Bearer de 30 jours. Aucun email de confirmation
n'est envoyé. Si `SUPABASE_URL` et `SUPABASE_ANON_KEY` sont fournis, l'app
utilise Supabase à la place ; l'API vérifie alors ses JWT comme avant.

Pour que les sessions survivent à un redémarrage du serveur, définir un
secret stable avant de lancer l'API (sinon un secret éphémère est généré
et les jetons natifs tombent au redémarrage) :

```bash
export STORYLINGO_AUTH_SECRET="$(.venv-server/Scripts/python.exe -c \
  'import secrets; print(secrets.token_urlsafe(32))')"
```

Inscription puis vérification du jeton :

```bash
TOKEN=$(curl -s -X POST http://127.0.0.1:8000/v1/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"email":"reader@example.com","password":"correct horse"}' \
  | .venv-server/Scripts/python.exe -c \
    "import json,sys; print(json.load(sys.stdin)['accessToken'])")

curl -s -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/auth/me
```

Reconnexion (autre session ou après redémarrage) :

```bash
curl -s -X POST http://127.0.0.1:8000/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"reader@example.com","password":"correct horse"}'
```

Un email déjà inscrit renvoie 409 ; un mot de passe faux ou un email
inconnu renvoie le même 401. `STORYLINGO_DEV_AUTH=1` reste utile pour les
vérifications curl de `dev-grant`, mais l'app ne l'utilise plus.

## Build release Android

Version de travail : `version: 1.0.0+1` dans `pubspec.yaml` (nom `1.0.0`,
`versionCode` `1` à incrémenter à chaque envoi).

1. **Keystore d'upload** (une fois, hors du dépôt) :

   ```bash
   keytool -genkeypair -v \
     -keystore "$HOME/.storylingo-signing/upload-keystore.jks" \
     -storetype PKCS12 -alias upload -keyalg RSA -keysize 2048 -validity 10000
   ```

   Conserver le fichier et les mots de passe hors du dépôt, avec une
   sauvegarde externe (perte = impossibilité de mettre à jour l'app publiée
   sans réinitialisation chez Google).

2. **`android/key.properties`** (git-ignoré), avec un chemin absolu :

   ```properties
   storePassword=<mot de passe du keystore>
   keyPassword=<mot de passe du keystore>  # PKCS12 : identique au storePassword
   keyAlias=upload
   storeFile=C:/Users/<vous>/.storylingo-signing/upload-keystore.jks
   ```

3. **Builds** :

   ```bash
   flutter build appbundle --release   # AAB pour Play Console
   flutter build apk --release         # APK pour test sur appareil (adb)
   ```

   Sans `key.properties`, les builds Release échouent explicitement ; pour
   une démo locale non publiable, ajouter `-Pstorylingo.demoSigning` (retour
   à la signature debug). Vérifier la signature d'un APK avec
   `apksigner verify --print-certs`.

4. **Défines** : sans `API_BASE_URL`, la build release fonctionne en mode
   hors-ligne complet (pack embarqué). En release, `API_BASE_URL` doit être
   en HTTPS : le cleartext HTTP n'est autorisé qu'en debug, donc la
   validation locale en `http://` se fait avec `flutter run --debug`.
   `MOBILE_MONEY_ENABLED` n'est jamais défini en release.

5. **Installation directe** : une build release étant signée avec la clé
   d'upload, elle ne peut pas remplacer une build debug/profile signée
   (signature différente) ; désinstaller l'ancienne version avant
   `adb install -r app-release.apk`.

## Play Console — piste interne

1. Créer l'application (nom « Storylingo », langue française, gratuite).
2. Renseigner « Contenu de l'application » : classification du contenu,
   sécurité des données (identité pseudonyme + analytics si Mixpanel activé,
   sinon aucune collecte), politique de confidentialité.
3. Production > Tests > **Test interne** : créer la piste, envoyer l'AAB,
   ajouter la liste de testeurs (adresses e-mail) et partager le lien
   d'opt-in.
4. Mise à jour : incrémenter `+N` dans `pubspec.yaml`, reconstruire l'AAB et
   l'envoyer sur la piste.

Prérequis restants avant une soumission publique : compte développeur,
URL de politique de confidentialité publiée, au moins deux captures
d'écran téléphone, bannière de fiche 1024 × 500 (icône 512 × 512 :
`web/icons/Icon-512.png`), descriptions courte et longue.

## iOS (préparation seulement)

Bundle id `com.storylingo.storylingo`, icônes `AppIcon` à jour. La signature
Apple (compte, certificats, provisioning) et une build TestFlight nécessitent
un Mac : non exécutées ici.

## Développement

Flutter 3.50.1 (stable). Les dépendances directes sont épinglées dans `pubspec.yaml` et `pubspec.lock` est commité.

```bash
flutter pub get
flutter analyze
flutter test
flutter run              # Android / iOS
flutter run -d chrome    # aperçu rapide de l'UI via la plateforme web
```

La build web (`flutter build web --release`) reprend les mêmes écrans en
tableau de bord large, sans fonctionnalité propre : ni paiement mobile money
(masqué via `kIsWeb`), ni téléchargements, ni analytics web, ni SEO.

La CI (`.github/workflows/ci.yml`) exécute `flutter analyze` et `flutter test` sur chaque push et pull request.
