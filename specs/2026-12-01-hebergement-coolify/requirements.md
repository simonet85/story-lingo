# Exigences — Hébergement Hetzner + Coolify

> Tranche d'infrastructure : remplacer le déploiement systemd/Nginx par Coolify sur un VPS
> Hetzner, déplacer la base vers Supabase PostgreSQL, servir la vitrine depuis un hébergeur
> statique et ajouter l'observabilité (Sentry, PostHog). Le contrat `/v1` et le client Flutter
> ne changent pas.

## Contexte

L'application est livrée et documentée pour un VPS Hostinger piloté par systemd
(`docs/production/heberger-api.html`, `docs/production/deployer-vitrine.html`). La stack cible
proposée apporte un PaaS (Coolify), une base managée (Supabase), Cloudflare en amont, un
hébergeur statique pour la vitrine, Sentry et PostHog.

Le code impose des contraintes concrètes qui doivent être traitées par cette tranche :

- `server/app/main.py` exécute `Base.metadata.create_all` (et `ensure_schema`) au démarrage,
  sans migrations versionnées.
- `server/app/admin/rebuild.py` déclenche la reconstruction de la vitrine en écrivant un
  **fichier** (`site-rebuild.trigger`) surveillé par systemd ; il n'existe aucun appel HTTP.
- Le build Astro lit les Markdown via un glob `../docs/{guide,tech}` et les télécharge depuis
  `/v1/site` ; ces docs sont éditées par le back-office **hors du checkout**
  (`STORYLINGO_DOCS_DIR`, lié en symlink en production).
- Les mots de passe natifs utilisent un format scrypt maison (`server/app/passwords.py`),
  incompatible avec l'import Supabase Auth.
- L'import de packs accepte 200 Mo (`STORYLINGO_ADMIN_MAX_UPLOAD_MB=200`).
- L'audio est servi par plages HTTP 206 (`server/app/routes.py`) ; le client en dépend.
- Aucun code n'utilise Redis ni Sentry aujourd'hui ; Mixpanel est le seul analytics.

## Objectifs

1. Déployer l'API FastAPI en conteneur sur un VPS Hetzner via Coolify, avec TLS automatique,
   redéploiement depuis Git et redémarrage supervisé.
2. Déplacer la base de production vers Supabase PostgreSQL (région UE) sans changer le schéma
   logique ni le contrat API.
3. Servir la vitrine Astro depuis un hébergeur statique (Vercel ou Cloudflare Pages) et
   remplacer le déclencheur fichier par un **deploy hook** HTTP.
4. Rendre la documentation éditable par le back-office utilisable au build de la vitrine via
   un endpoint public, sans symlink ni dépendance au checkout.
5. Ajouter Sentry (API + application), une sonde de disponibilité, et préparer PostHog en
   remplacement de Mixpanel.
6. Conserver MoneyFusion et RevenueCat inchangés, ainsi que le mode hors-ligne du client.
7. Fournir des sauvegardes hors site testées (base, packs, médias, docs).

## Non-objectifs

- Pas de migration vers Laravel/PHP ou MySQL (tranche distincte, non retenue).
- Pas de migration de l'authentification native vers Supabase Auth dans cette tranche
  (les hash scrypt l'interdisent sans réinitialisation des mots de passe).
- Pas d'adoption de Redis/Upstash tant qu'un besoin mesuré (file, rate limit partagé, cache)
  n'existe pas.
- Pas de réécriture de l'API, du pipeline de contenu Python, ni du client Flutter.
- Pas de self-hosting de Supabase, PostHog ou Sentry sur le VPS.
- Pas de changement du modèle de paiement : MoneyFusion reste désactivé par défaut, RevenueCat
  reste la voie des stores.

## Décisions

| # | Décision | Justification | Alternatives rejetées |
|---|---|---|---|
| D1 | API conteneurisée, déployée par Coolify sur Hetzner CX32 | PaaS sans réécriture, TLS et redéploiement Git ; CX22 trop juste avec builds | Rester sur systemd (conservé en secours une release) |
| D2 | Base : Supabase PostgreSQL, région UE, offre Pro en production | Managé, sauvegardes, latence faible depuis Hetzner ; le gratuit met en pause après 7 j | Postgres dans Coolify (accepté en secours) ; MySQL (non retenu) |
| D3 | Auth : conserver le JWT natif HS256 en phase 1 | Aucune réinitialisation imposée aux utilisateurs ; la vérification Supabase reste supportée | Supabase Auth immédiat (impose un reset des hash scrypt) |
| D4 | Vitrine : hébergeur statique, implémentation agnostique via `SITE_DEPLOY_HOOK_URL` | Un seul mécanisme pour Vercel et Cloudflare Pages ; hook testable | Trigger fichier + systemd (impossible hors VPS) |
| D5 | Docs exposées par `GET /v1/docs` (Markdown + métadonnées) | Une source unique : les docs éditées par l'admin, lues par le build | Commiter les docs (périmées) ; symlinks (impossibles) |
| D6 | Sauvegardes : Supabase (base) + restic du volume vers Cloudflare R2 | Couvre base et fichiers hors site | Sauvegarde locale seule (insuffisante) |
| D7 | Sentry en phase 1 ; PostHog en phase 3 ; Resend uniquement via SMTP Supabase Auth | Sentry comble un manque réel ; PostHog remplace Mixpanel sans urgence ; Resend n'a aucun flux aujourd'hui | Resend autonome (nécessite un flux de réinitialisation) |
| D8 | Upstash Redis différé | Aucun usage dans le code ; ETag + cache 60 s suffisent | Adopter Redis sans besoin (coût, complexité) |
| D9 | Cloudflare en proxy sauf `admin.` en DNS-only | Contourne la limite de corps 100 Mo pour l'import de packs | Passer l'admin derrière le proxy et réduire la limite |
| D10 | MoneyFusion et RevenueCat inchangés | Le webhook serveur reste la source de vérité ; stores | Paiement externe dans les stores (interdit) |

## Exigences fonctionnelles

- **E1** — L'API tourne dans un conteneur non-root, exposée uniquement à Coolify/Traefik, avec
  healthcheck sur `/v1/health` et redémarrage `unless-stopped`.
- **E2** — Les répertoires `packs`, `media`, `docs` et le fichier de statut vivent dans un volume
  persistant unique monté sur `/data`.
- **E3** — Le démarrage applique le schéma (`create_all` + `ensure_schema`) ; en production, un
  passage explicite de schéma est exécuté avant le redéploiement (connexion directe, pas le
  pooler).
- **E4** — Le bouton « Reconstruire la vitrine » appelle `STORYLINGO_SITE_DEPLOY_HOOK_URL` en
  POST ; en l'absence de hook, il retombe sur le fichier de déclenchement. Le statut
  (`requested`/`ok`/`failed`) reste lisible depuis Site → Réglages.
- **E5** — `GET /v1/docs` renvoie `{generatedAt, docs: [{section, slug, title, description,
  updatedAt, body}]}`, avec ETag et `Cache-Control: public, max-age=60`, sans traversée de
  chemin (sections `guide|tech`, slug `^[a-z0-9][a-z0-9-]{0,79}$`, corps ≤ 1 Mo).
- **E6** — Le build de la vitrine utilise `SITE_DOCS_SOURCE=api` pour précharger les docs via
  l'API dans `.docs-cache/`, et `repo` (défaut) pour la CI.
- **E7** — Cloudflare termine le TLS en Full (strict) avec certificat d'origine ; `api.` et la
  vitrine sont proxifiés, `admin.` reste DNS-only ; `/admin` est protégé par Cloudflare Access.
- **E8** — Les règles de cache contournent `/v1/*` et `/admin/*`, mettent en cache `/media/*`
  et les assets hachés de la vitrine.
- **E9** — Le rate limit du back-office (10 req/min) et de l'API (30 req/s) est reproduit en
  middleware Traefik, le plan Cloudflare gratuit n'offrant pas de règle personnalisée.
- **E10** — L'application envoie ses erreurs à Sentry (DSN fourni au build), sans PII ; une
  sonde externe surveille `/v1/health`.
- **E11** — PostHog remplace Mixpanel derrière le sink existant : mêmes noms d'événements,
  consentement opt-in, hôte UE, géolocalisation et replay désactivés.
- **E12** — Les sauvegardes couvrent base + `packs/media/docs` ; une restauration complète est
  testée sur un environnement de test.
- **E13** — `STORYLINGO_DEV_AUTH` est absent en production ; les routes `dev-*` répondent 404.
- **E14** — Le contrat `/v1` reste identique : JSON, codes, ETag/304, Range/206, CORS et
  messages d'erreur français.

## Exigences non fonctionnelles

- **Sécurité** — Secrets uniquement dans Coolify/GitHub/Vercel ; Coolify protégé (Access ou
  liste d'IP) ; images épinglées ; en-têtes `X-Content-Type-Options`, `Referrer-Policy`, HSTS.
- **Disponibilité** — Redémarrage automatique, healthcheck, sauvegardes hors site, procédure de
  retour arrière documentée (DNS + dump).
- **Performance** — `/v1/catalogue` reste cacheable 60 s ; l'audio conserve 206 ; latence
  API ↔ Supabase UE < 30 ms.
- **RGPD** — PostHog/Sentry/Resend déclarés comme sous-traitants ; aucun e-mail, téléphone ou
  texte de lecture dans les événements ou les erreurs.

## Critères d'acceptation

1. `GET https://api.<domaine>/v1/health` répond 200 derrière Cloudflare (Full strict).
2. `GET /v1/catalogue` renvoie le même JSON qu'avant migration ; un `If-None-Match` renvoie 304.
3. `GET /v1/books/sleepy-hollow/audio/chapter-01.mp3` avec `Range: bytes=0-99` renvoie 206 et
   `Content-Range` correct.
4. `GET /v1/docs` renvoie les docs éditées par l'admin ; le build `SITE_DOCS_SOURCE=api` les
   publie ; une doc archivée disparaît au build suivant.
5. Le bouton de reconstruction écrit un statut `requested`, appelle le hook, et la vitrine est
   redéployée sans accès SSH.
6. `/admin` répond 403/302 hors session Cloudflare Access ; le rate limit Traefik renvoie 429
   au-delà de 10 req/min.
7. Un import de pack de 150 Mo aboutit (admin DNS-only) ; le même envoi via `api.` est refusé
   par Cloudflare (comportement documenté).
8. Une sauvegarde nightly produit un dump et une archive de volume sur R2 ; la restauration
   sur staging est vérifiée.
9. `flutter test`, `flutter analyze`, `pytest` et le job `site-checks` restent verts.
10. Aucun secret, keystore ou `api.env` n'est versionné ; `STORYLINGO_DEV_AUTH` absent.

## Risques

| Risque | Impact | Mitigation |
|---|---|---|
| Coolify est un point unique avec accès root Docker | Compromission totale | Access/IP allowlist, mises à jour, snapshots Hetzner |
| Supabase gratuit met le projet en pause | Indisponibilité | Offre Pro en production |
| Docs dupliquées (repo vs prod) | Vitrine périmée | `/v1/docs` comme source unique, CI sur `repo` uniquement |
| Pooler + `create_all` | Échec de schéma | DDL via connexion directe, étape de release |
| Limite 100 Mo Cloudflare | Import de packs bloqué | Admin DNS-only, limite 200 Mo conservée |
| Sentry/PostHog très verbeux | Quotas et PII | Filtrage, `send_default_pii=false`, replay désactivé |
| Bascule DNS | Coupure | TTL 300, double run, retour arrière documenté |
