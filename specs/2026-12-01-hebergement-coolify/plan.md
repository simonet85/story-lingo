# Plan — Hébergement Hetzner + Coolify

> Décisions et ordre d'exécution. La référence opérationnelle illustrée est
> `docs/hebergement-coolify-vps.html`. Aucune étape ne modifie le contrat `/v1`.

## Topologie cible

```text
Cloudflare (DNS, proxy, Access, cache)
├── api.storylingo.example      proxy  → Hetzner CX32 (Coolify / Traefik) → conteneur api:8000
│                                              └── volume storylingo_data → /data
│                                                  (packs, media, docs, state)
│                                              └── Supabase PostgreSQL (UE, pooler 6543)
├── admin.storylingo.example    DNS-only → même conteneur (import de packs ≤ 200 Mo)
└── storylingo.example          proxy  → Vercel Pro ou Cloudflare Pages (Astro, statique)
```

Flux de publication de la vitrine :

```text
admin publie page/doc/média
  → API écrit le statut "requested" puis POST SITE_DEPLOY_HOOK_URL
  → l'hébergeur statique reconstruit
  → prebuild : GET /v1/docs + GET /v1/site
  → dist publié ; la vitrine ne lit plus de fichier local du VPS
```

## Phases

| Phase | Durée | Contenu | Critère de sortie |
|---|---|---|---|
| P0 | 0,5 j | Comptes, régions, secrets, buckets | Décisions d'environnement figées |
| P1 | 2–3 j | API conteneurisée sur Coolify + Supabase + Cloudflare + sauvegardes | Parité `/v1` sur `api.` |
| P2 | 2 j | `/v1/docs`, deploy hook, vitrine statique, CI | Vitrine publiée depuis l'admin |
| P3 | 2–3 j | Sentry, sonde, PostHog (Resend/Supabase Auth différés) | Erreurs et analytics opérationnels |
| P4 | 1 j | Bascule DNS, double run, retrait de systemd après 30 j | Ancien stack éteint |

---

## P0 — Préparation

1. Choisir les domaines : `api.`, `admin.`, apex/`www` (vitrine).
2. Créer le projet Supabase en région UE (Francfort) et noter :
   - URL pooler `...pooler.supabase.com:6543` (runtime) ;
   - URL directe `...supabase.co:5432` (DDL, dumps) ;
   - secret de base, région, plan (Pro en production).
3. Créer le bucket R2 `storylingo-backups` et une clé S3 (endpoint
   `https://<account>.r2.cloudflarestorage.com`).
4. Générer les secrets : `openssl rand -hex 32` pour `STORYLINGO_AUTH_SECRET`,
   `STORYLINGO_ADMIN_SESSION_SECRET` ; jeton d'installation à usage unique.
5. Inventorier l'existant à migrer : base (SQLite ou Postgres), `packs/`, `media/`, `docs/`
   (hors checkout), et le dernier commit déployé (retour arrière).

## P1 — API sur Coolify

### P1.1 Image de l'API

Fichier `server/Dockerfile` (créé par cette tranche) :

- base `python:3.12-slim`, `PYTHONUNBUFFERED`, pas de cache pip ;
- `COPY server/requirements.txt` puis installation, puis `COPY server/ server/` ;
- utilisateur non-root `app` (UID 10001), `/data` possédé par `app` ;
- `EXPOSE 8000`, `HEALTHCHECK` Python sur `/v1/health` ;
- commande `uvicorn --factory server.app.main:create_app --host 0.0.0.0 --port 8000
  --proxy-headers --forwarded-allow-ips "*"`.

Le contexte de build est la racine du dépôt (le paquet `server` est copié tel quel ; `tools/`
n'est pas nécessaire au runtime HTTP).

### P1.2 Compose cible

Fichier `deploy/docker-compose.coolify.yml` (créé par cette tranche) :

- service `api` : `build.context: ..`, `build.dockerfile: server/Dockerfile` ;
- `restart: unless-stopped`, `expose: ["8000"]`, healthcheck identique à l'image ;
- volume nommé `storylingo_data` monté sur `/data` ;
- variables de chemins forcées :
  `STORYLINGO_CONTENT_DIR=/data/packs`, `STORYLINGO_MEDIA_DIR=/data/media`,
  `STORYLINGO_DOCS_DIR=/data/docs`,
  `STORYLINGO_SITE_REBUILD_STATUS=/data/state/site-rebuild-status.json` ;
- service `postgres` optionnel sous `profiles: ["self-hosted-db"]` (secours si Supabase n'est
  pas retenu) ; pas de `depends_on` entre profils, l'API redémarre jusqu'à disponibilité ;
- aucun secret dans le fichier ; Coolify injecte les variables, `api.env` reste local.

### P1.3 Création dans Coolify

1. Projet `storylingo`, ressource « Docker Compose » pointée sur
   `deploy/docker-compose.coolify.yml`, répertoire de base `/`.
2. Domaine `https://api.storylingo.example`, port `8000`, HTTPS Let's Encrypt ou certificat
   d'origine Cloudflare.
3. Variables d'environnement (voir matrice) ; aucune donnée sensible dans Git.
4. Volume persistant `storylingo_data` → `/data` ; vérifier `chown 10001` si bind mount.
5. Redéploiement automatique sur `main` ; notifications d'échec.
6. Protéger l'interface Coolify : `ufw allow from <IP> to any port 8000` ou Cloudflare Access,
   puis fermer 8000/6001 publiquement.

### P1.4 Schéma et données

1. Sauvegarder la base existante (`pg_dump` ou copie SQLite) et les répertoires.
2. Charger le schéma via la connexion directe (pas le pooler) :
   `docker compose run --rm api python -c "import server.app.main; ..."` ou un job Coolify
   équivalent ; `main.create_app` exécute `create_all` + `ensure_schema`.
3. Importer les données (livres, comptes, sync, abonnements, pages, médias) avec un script
   ponctuel (psql/SQLite export → Postgres).
4. Semer le volume `/data` : `packs/`, `media/`, `docs/` (les docs doivent refléter
   `STORYLINGO_DOCS_DIR` actuel).
5. Vérifier `GET /v1/catalogue`, `/v1/books/sleepy-hollow`, `/v1/chapters/...`, `/v1/site`.

### P1.5 Cloudflare

1. Proxy activé sur `api.` ; `admin.` en **DNS-only** (limite de corps 100 Mo).
2. TLS Full (strict) + certificat d'origine (15 ans) installé dans Coolify/Traefik, ou DNS-01.
3. Règles de cache : contourner `/v1/*` et `/admin/*` ; `Cache-Control` d'origine respecté pour
   les médias et l'audio ; HTML court.
4. Cloudflare Access sur `admin.storylingo.example/admin*` (OTP e-mail ou SSO).
5. Rate limit Traefik (le plan gratuit Cloudflare n'a pas de règle personnalisée) :
   `/admin` 10 req/min (burst 20), `/v1` 30 req/s (burst 60).
6. En-têtes : `X-Content-Type-Options`, `Referrer-Policy`, HSTS.

### P1.6 Sauvegardes

- Supabase Pro : sauvegarde quotidienne + restauration testée ; PITR en option.
- Volume : tâche Coolify nocturne (ou cron hôte) avec restic vers R2 :
  `restic backup /var/lib/docker/volumes/storylingo_storylingo_data/_data`,
  rétention `--keep-daily 14 --keep-weekly 8`.
- Procédure de restauration documentée : projet Supabase de test, restauration du dump, puis
  restauration du volume, puis smoke tests.

## P2 — Vitrine statique

### P2.1 Endpoint public des docs

`server/app/routes.py` :

- `GET /v1/docs` → lecture de `settings.docs_dir/{guide,tech}/*.md` ;
- réutilisation de l'analyse de front matter (extraire un helper partagé depuis
  `server/app/admin/docs_store.py`) ;
- réponse `{generatedAt, docs: [{section, slug, title, description, updatedAt, body}]}` ;
- validation : sections `guide|tech`, slug `^[a-z0-9][a-z0-9-]{0,79}$`, corps ≤ 1 Mo, pas de
  traversée ; 404 si le dossier est absent ;
- ETag SHA-256 + `Cache-Control: public, max-age=60` (même mécanisme que `/v1/catalogue`).

### P2.2 Préchargement au build

- `site/scripts/fetch-docs.mjs` : si `SITE_DOCS_SOURCE=api`, vide `.docs-cache/`, appelle
  `${SITE_API_URL}/v1/docs?bust=1`, écrit `.docs-cache/{section}/{slug}.md` avec front matter
  (`title`, `description`), échoue explicitement si status ≠ 200.
- `site/package.json` : `"prebuild": "node scripts/fetch-docs.mjs"`.
- `site/src/content.config.ts` : la base du glob devient
  `process.env.SITE_DOCS_DIR ?? '../docs'` ; en production `SITE_DOCS_DIR=.docs-cache`.
- `.gitignore` : ajouter `site/.docs-cache/`.
- CI (`site-checks`) : `SITE_DOCS_SOURCE=repo` (défaut), inchangé.

### P2.3 Deploy hook

- `server/app/config.py` : `site_deploy_hook_url` lu depuis
  `STORYLINGO_SITE_DEPLOY_HOOK_URL`.
- `server/app/admin/rebuild.py` : `trigger_rebuild` envoie un POST JSON (`reason`,
  `requestedAt`) avec timeout 10 s ; succès 2xx → statut `requested` écrit dans le fichier de
  statut (si configuré) ; en l'absence de hook ou en cas d'échec réseau, repli sur le fichier
  de déclenchement.
- L'écran Site → Réglages affiche « Déploiement demandé » puis reflète le dernier statut
  écrit ; côté hébergeur, l'historique de déploiement fait foi.

### P2.4 Hébergeur statique

- Vercel Pro (usage commercial) **ou** Cloudflare Pages (gratuit, commercial autorisé) ;
  projet racine `site/`, sortie statique, Node 22.
- Variables de build : `SITE_URL`, `SITE_API_URL=https://api.storylingo.example`,
  `SITE_DOCS_SOURCE=api`, `SITE_DOCS_DIR=.docs-cache`.
- `check:api` reste dans la CI (accès réseau contrôlé) plutôt qu'au build de production ;
  le build exécute `fetch-docs`, `astro build`, `check:site`.
- `VERCEL_DEPLOY_HOOK_URL` (ou équivalent Pages) configuré côté API uniquement.

### P2.5 CI

- Nouveau job `api-image` : `docker build -f server/Dockerfile .` (+ smoke `pytest` optionnel
  dans l'image).
- `site-checks` inchangé (`repo`).
- `flutter analyze` / `flutter test` / `pytest` inchangés.

## P3 — Observabilité et analytics

### P3.1 Sentry

- API : `sentry-sdk[fastapi]`, init au démarrage si `SENTRY_DSN` présent,
  `traces_sample_rate=0.1`, `send_default_pii=False`, `before_send` retirant
  `authorization`, `cookie`, `x-forwarded-for`.
- App : `sentry_flutter`, DSN fourni par `--dart-define=SENTRY_DSN`, `sendDefaultPii: false`,
  `tracesSampleRate: 0.1` ; release = version `pubspec` + commit.
- Astro : erreurs de build remontées par la CI, pas de SDK navigateur (pas de PII, poids).

### P3.2 Sonde

- UptimeRobot/BetterStack sur `GET /v1/health` (1 min), alerte e-mail + webhook.
- Alerte espace disque Hetzner à 80 %.

### P3.3 PostHog (remplacement de Mixpanel)

- Implémenter un `PostHogAnalyticsSink` derrière `AnalyticsSink` ; hôte UE
  (`https://eu.i.posthog.com`), `optOut` tant que le consentement est absent,
  géolocalisation et session replay désactivés.
- Conserver les 13 noms d'événements documentés (README) et les propriétés primitives.
- Retirer `MIXPANEL_TOKEN` du build, mettre à jour la carte de consentement et les textes de
  confidentialité ; adapter `test/analytics_test.dart`.
- PostHog Cloud gratuit (1 M événements/mois) suffit au MVP.

### P3.4 Resend et Supabase Auth (différés)

- Resend n'a de valeur qu'avec un flux e-mail : réinitialisation de mot de passe (nouveau
  endpoint + table de jetons) ou Supabase Auth comme fournisseur.
- Décision : ne pas migrer l'auth dans cette tranche ; si elle est décidée plus tard, brancher
  Resend en SMTP Supabase et accepter une réinitialisation unique des mots de passe scrypt.

## P4 — Bascule et retour arrière

1. Abaisser le TTL DNS à 300 s 24 h avant.
2. Double run : l'ancien stack reste actif sur son IP ; `api.` bascule vers Coolify.
3. Vérifier les critères d'acceptation (`validation.md`), puis basculer la vitrine.
4. Retour arrière : repointer `api.` vers l'ancienne IP (base restaurée si le schéma a évolué),
   repointer la vitrine vers l'ancien build.
5. Après 30 jours stables : désactiver `storylingo-api.service`, `storylingo-rebuild.*`,
   Nginx et certbot ; conserver les fichiers `deploy/` comme référence historique.

## Matrice des variables

| Où | Variable | Valeur |
|---|---|---|
| Coolify (API) | `STORYLINGO_DATABASE_URL` | `postgresql+psycopg://...@...pooler.supabase.com:6543/postgres?sslmode=require` |
| Coolify (API) | `STORYLINGO_CONTENT_DIR` / `MEDIA_DIR` / `DOCS_DIR` | `/data/packs`, `/data/media`, `/data/docs` |
| Coolify (API) | `STORYLINGO_PUBLIC_BASE_URL` | `https://api.storylingo.example` |
| Coolify (API) | `STORYLINGO_AUTH_SECRET` | 32 octets hex |
| Coolify (API) | `STORYLINGO_ADMIN_SETUP_TOKEN` | usage unique, retiré après inscription |
| Coolify (API) | `STORYLINGO_ADMIN_SESSION_SECRET` | 32 octets hex |
| Coolify (API) | `STORYLINGO_SITE_REBUILD_STATUS` | `/data/state/site-rebuild-status.json` |
| Coolify (API) | `STORYLINGO_SITE_DEPLOY_HOOK_URL` | hook Vercel/Pages |
| Coolify (API) | `STORYLINGO_MONEYFUSION_*` | URLs, prix FCFA |
| Coolify (API) | `SENTRY_DSN` | optionnel, phase 3 |
| Vercel/Pages | `SITE_URL`, `SITE_API_URL`, `SITE_DOCS_SOURCE`, `SITE_DOCS_DIR` | voir P2.4 |
| Build Flutter | `API_BASE_URL`, `REVENUECAT_API_KEY`, `SENTRY_DSN`, `POSTHOG_KEY`/`POSTHOG_HOST` | secrets build |
| Jamais en prod | `STORYLINGO_DEV_AUTH`, `MIXPANEL_TOKEN` (après P3) | absents |

## Fichiers

Ajoutés par cette tranche :

- `specs/2026-12-01-hebergement-coolify/{requirements,plan,validation}.md`
- `server/Dockerfile`
- `deploy/docker-compose.coolify.yml`
- `docs/hebergement-coolify-vps.html`

Modifiés par les phases P1–P3 (à implémenter) :

- `server/app/config.py` (hook), `server/app/admin/rebuild.py` (POST + repli),
  `server/app/routes.py` (`/v1/docs`), helper front matter partagé ;
- `site/scripts/fetch-docs.mjs`, `site/package.json`, `site/src/content.config.ts`,
  `site/.gitignore` ;
- `lib/features/analytics/*` (sink PostHog), `pubspec.yaml` (`sentry_flutter`,
  `posthog_flutter`), `test/analytics_test.dart` ;
- `.github/workflows/ci.yml` (job image).

## Coûts indicatifs (mensuel, HT)

| Poste | Mini | Cible |
|---|---|---|
| Hetzner CX22 + IPv4 + sauvegardes | ~6 € | — |
| Hetzner CX32 + IPv4 + sauvegardes | — | ~11 € |
| Supabase | 0 € (pause 7 j) | 25 $ (Pro) |
| Vercel | 0 € (hobby interdit au commercial) | 20 $ (Pro) |
| Cloudflare Pages | 0 € | 0 € |
| Cloudflare, Sentry, PostHog, Resend, Upstash | 0 € (quotas gratuits) | 0–20 € |
| **Total** | **~6–11 €** | **~11–56 €** |

## Hors périmètre

- Migration d'auth (Supabase Auth), e-mails transactionnels autonomes, Redis/Upstash, médias
  sur R2, streaming audio délégué à un CDN d'objet, self-hosting Supabase/PostHog/Sentry,
  migration Laravel/MySQL.
