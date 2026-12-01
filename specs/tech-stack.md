# Tech Stack

Storylingo est une application mobile **Flutter** adossée à une API **Python FastAPI** et à **PostgreSQL**. Le client est *offline-first* : contenu, progression et répétition espacée vivent dans une base locale et sont synchronisés avec le serveur quand le réseau le permet.

## Client mobile

| Couche | Choix | Justification |
|---|---|---|
| Langage & UI | **Flutter / Dart** | Un seul codebase iOS + Android ; contrôle total du rendu pour le lecteur immersif et le surlignage karaoké |
| Design system | Material 3 + thème custom | Cohérence des composants, thème clair/sombre via `ThemeMode` |
| État | **Riverpod** | Testable, découplé du `BuildContext`, adapté aux flux de lecture et de session |
| Navigation | `go_router` | Deep links (reprise de lecture, rappel quotidien) |
| Audio | `just_audio` (+ `just_audio_background`) | Vitesse 0.8x–1.5x, position précise au mot près pour la synchronisation |
| Base locale | **drift (SQLite)** | Schéma typé, migrations, requêtes réactives pour progression et SRS |
| SRS | **FSRS** exécuté en local | Planification de révision moderne, sans dépendance réseau |
| Notifications | `firebase_messaging` + `flutter_local_notifications` | Rappel quotidien doux, heure locale |
| Paiements | **RevenueCat** | Abonnements et restauration d'achats iOS/Android sans dupliquer la logique |

### Synchronisation texte ↔ audio

Les timings mot → offset audio sont calculés **hors ligne par le pipeline de contenu** et embarqués dans le pack du livre. L'application ne réalise aucun alignement forcé à la volée : elle lit un index de timings, ce qui rend le karaoké fluide même sur un appareil modeste.

## Backend

| Couche | Choix | Justification |
|---|---|---|
| Langage | **Python 3.12 + FastAPI + Pydantic v2** | Cœur métier lexical (annotation CEFR, détection de mots nouveaux) natif en Python ; API typée et OpenAPI gratuite |
| Base de données | **PostgreSQL** managé | Relationnel pour catalogue, utilisateurs, progression ; recherche plein texte si besoin |
| Hébergement DB/Auth/Storage | PostgreSQL managé + stockage S3-compatible ; Supabase optionnel en early stage | L'API métier reste FastAPI ; Supabase n'est requis ni pour les comptes ni pour le contenu |
| API | REST versionnée (`/v1`), OpenAPI généré | Simple, cacheable, contrat stable pour le client |
| Auth | JWT HS256 natifs (scrypt) ou JWT Supabase vérifiés par FastAPI | Comptes email + mot de passe sans dépendance ; Supabase optionnel ; le serveur reste la seule autorité sur les entitlements |
| Audio | Stockage S3-compatible (Supabase Storage ou Cloudflare R2) derrière **CDN** | Streaming par plage d'octets + téléchargement hors-ligne |
| Pipeline de contenu | Scripts Python + file légère (`arq` + Redis) | Ingestion EPUB, découpage en chapitres, annotation CEFR, génération des timings, publication de packs |
| Analytics | **Mixpanel** (événements client + serveur) | Funnels onboarding → J1 → J7 → J28 ; aucun contenu personnel dans les événements |
| Observabilité | Sentry (app + API), logs JSON structurés | Diagnostic rapide des erreurs de lecture et de sync |

### Authentification

Deux modes, un seul actif à la fois côté app :

- **Natif (par défaut)** : comptes email + mot de passe stockés dans
  l'API (`user_accounts`), mot de passe haché avec `hashlib.scrypt`
  (n=16384, r=8, p=1, sel aléatoire) et comparaison en temps constant ;
  jeton JWT HS256 (`aud`/`iss` = `storylingo`) de 30 jours signé avec
  `STORYLINGO_AUTH_SECRET`. Sans ce secret, un secret éphémère est généré
  au démarrage : les comptes persistent, les sessions non.
- **Supabase (optionnel)** : si `SUPABASE_URL` et `SUPABASE_ANON_KEY`
  sont fournis, l'app délègue inscription et connexion à Supabase ;
  l'API valide ensuite les JWT Supabase (secret HS256 ou JWKS).

Le mode `STORYLINGO_DEV_AUTH=1` (jeton email seul) est réservé aux
diagnostics et aux vérifications curl ; l'app ne l'utilise pas.

### Une API, deux clients

L'API publique `/v1` est le contrat unique de l'app mobile et de la build web
de consultation : mêmes routes catalogue, auth, sync et entitlements. L'admin
est isolé sous `/admin`, hors `/v1`, monté uniquement quand
`STORYLINGO_ADMIN_SESSION_SECRET` est défini. Il repose sur des comptes
(`admin_users`) : inscription unique du premier admin protégée par
`STORYLINGO_ADMIN_SETUP_TOKEN`, puis rôles **admin** (tout) et **éditeur**
(pages vitrine, médias et docs en écriture ; catalogue en lecture seule),
sessions JWT signées en cookie `HttpOnly`, CSRF par session et invalidation des
sessions par `session_version`. Le client mobile utilise un jeton Bearer ; le
déploiement web devra autoriser explicitement son origine (la configuration
CORS de développement ne couvre que `localhost` et `127.0.0.1`). Aucun endpoint
propre à un client n'est ajouté à `/v1` sans nécessité produit.

### Déploiement

L'API, PostgreSQL (conteneur) et le build Astro tiennent sur un seul **VPS**
(Ubuntu), derrière Nginx qui sert la vitrine statique et relaie `/v1`, `/media`
et `/admin`. Les changements de contenu écrivent un fichier de déclenchement
surveillé par une unité systemd `.path`, qui exécute `deploy/rebuild-site.sh`
(vérifications Astro puis `rsync` vers `/var/www`). Les docs éditées vivent
hors du checkout (`/var/lib/storylingo/docs`), liées dans `/opt/storylingo`.
Les secrets restent en variables d'environnement sur le VPS, jamais dans le
dépôt. La CI (`.github/workflows/ci.yml`) vérifie Flutter, l'API et la vitrine ;
elle ne déploie rien.

## Format de contenu

- Packs **versionnés et signés** : manifest, chapitres JSON (texte tokenisé, mots annotés, timings), audio, médias.
- Téléchargement et mise à jour **atomiques** ; vérification d'intégrité avant activation.
- L'accès premium est contrôlé par *entitlement*, pas par DRM propriétaire : URLs CDN signées pour le streaming, packs autorisés par le serveur pour le hors-ligne.

## Synchronisation

- La base locale est la **source de vérité pendant la session** ; le serveur converge ensuite.
- Synchronisation différentielle (push/pull) par entités : progression, positions de lecture, états SRS, préférences.
- Résolution de conflits **last-write-wins par horodatage serveur**, suffisante pour un usage mono-utilisateur multi-appareils.

## Tests & outillage

- **Client** : `flutter test`, `integration_test`, golden tests sur le lecteur et le karaoké.
- **API** : `pytest` + `httpx`, PostgreSQL via testcontainers.
- **Lint/format** : `flutter_lints` + `dart format` ; `ruff` + `mypy`.
- **CI** : GitHub Actions — build et tests Flutter, tests API, génération des packs de test.
- **Dev local** : `docker compose` (PostgreSQL, Redis), `uvicorn --reload`.

## Ce que nous ne faisons pas (et pourquoi)

- **Pas de React Native** : Flutter est choisi pour la cohérence du rendu et l'écosystème audio/offline.
- **Pas de microservices** : un seul service FastAPI ; le pipeline de contenu est un job, pas un service.
- **Pas de SRS maison** : FSRS plutôt qu'une heuristique improvisée.
- **Pas de ML lourd sur l'appareil** : la détection de mots nouveaux est un rapprochement lexical contre des listes CEFR annotées, pas un modèle embarqué.
- **Pas de site web produit** : pas de vitrine, SEO ni PWA. La build web sert de tableau de bord de consultation (mêmes écrans, disposition large) ; les cibles publiées restent iOS + Android et le paiement mobile money y est masqué.
- **Pas d'analytics maison** : Mixpanel couvre les besoins du MVP.
