# Validation — Hébergement Hetzner + Coolify

> Chaque point est vérifiable en production ou sur staging. Les commandes supposent
> `API=https://api.storylingo.example` et `ADMIN=https://admin.storylingo.example`.
>
> Ce document liste les vérifications unitaires ; `tests.md` les organise en campagnes et en
> cas de test identifiés (`TC-xx-yy`), avec jeu de données, preuves et journal d'exécution.

## 1. Parité du contrat API

| # | Vérification | Commande / attente |
|---|---|---|
| 1.1 | Santé | `curl -sI $API/v1/health` → `200` |
| 1.2 | Catalogue | `curl -s $API/v1/catalogue` → JSON identique à la référence (diff vide hors `updatedAt`) |
| 1.3 | ETag | `ETAG=$(curl -sI $API/v1/catalogue \| grep -i etag)` puis requête avec `If-None-Match` → `304` |
| 1.4 | Manifeste | `curl -s $API/v1/books/sleepy-hollow` → 3 chapitres, `manifestUrl` absolu si `STORYLINGO_PUBLIC_BASE_URL` |
| 1.5 | Descripteur | `curl -s $API/v1/books/sleepy-hollow/download` → liste de fichiers + hash |
| 1.6 | Fichier de pack | `curl -s $API/v1/books/sleepy-hollow/files/chapters/chapter-01.json` → JSON valide |
| 1.7 | Chapitre | `curl -s $API/v1/books/sleepy-hollow/chapters/chapter-01` → `paragraphs` + `vocabulary` |
| 1.8 | Audio Range | `curl -sI -H 'Range: bytes=0-99' $API/v1/books/sleepy-hollow/audio/chapter-01.mp3` → `206`, `Content-Range: bytes 0-99/<taille>`, `Accept-Ranges: bytes` |
| 1.9 | Audio hors plage | `Range: bytes=<taille>-` → `416` |
| 1.10 | Média | `curl -sI $API/media/<fichier>` → `200`, `image/*`, `Cache-Control: public, max-age=86400` |
| 1.11 | Export vitrine | `curl -s $API/v1/site` → pages publiées uniquement |
| 1.12 | Docs | `curl -s $API/v1/docs` → sections `guide`/`tech`, corps Markdown, `ETag` |
| 1.13 | CORS | `curl -sI -H 'Origin: http://localhost:3000' $API/v1/health` → `access-control-allow-origin` |
| 1.14 | Erreurs | `curl -s $API/v1/books/inconnu` → `404` + `{"detail":"Unknown book ..."}` |

## 2. Authentification et synchronisation

| # | Vérification | Attente |
|---|---|---|
| 2.1 | `POST /v1/auth/register` | `201`, JWT `aud/iss=storylingo`, `expiresIn=2592000` |
| 2.2 | `POST /v1/auth/login` (compte migré) | `200` — vérifier un compte réel migré (scrypt conservé) |
| 2.3 | Échec login | `401` + message français |
| 2.4 | `GET /v1/auth/me` | `200` avec `userId`, `mode=native` |
| 2.5 | Tokens existants | Un JWT émis avant migration est accepté (même secret HS256) |
| 2.6 | Sync push | Deux pushes concurrents : le plus grand `updatedAt` gagne, `serverRevision` avance |
| 2.7 | Sync pull | `?since=<revision>` ne renvoie que les enregistrements plus récents |
| 2.8 | Dev auth | `POST /v1/auth/dev/login` → `404` en production |
| 2.9 | Entitlements | `GET /v1/entitlements` sans abonnement → `{active:false}` ; après webhook → actif |

## 3. Paiements

| # | Vérification | Attente |
|---|---|---|
| 3.1 | Produits | `GET /v1/payments/moneyfusion/products` → mensuel 3500, annuel 30000 FCFA |
| 3.2 | Création | `POST /v1/payments/moneyfusion` (JWT) → `201` + `url` MoneyFusion |
| 3.3 | Webhook | Rejouer le webhook deux fois → entitlement appliqué une seule fois (idempotence) |
| 3.4 | Statut non payé | Webhook avec statut refusé → aucun entitlement |
| 3.5 | RevenueCat | Webhook signé → abonnement `source=revenuecat`, expiration correcte |
| 3.6 | Retour checkout | `GET /v1/payments/moneyfusion/return` → page HTML, statut d'attente |

## 4. Back-office

| # | Vérification | Attente |
|---|---|---|
| 4.1 | Access | `curl -sI $ADMIN/admin` sans session Cloudflare → `302/403` |
| 4.2 | Setup token | `/admin/register` avec jeton → premier compte créé ; seconde inscription fermée |
| 4.3 | Rate limit | 11 requêtes `/admin/login` en 1 min → `429` |
| 4.4 | Session/CSRF | Formulaire sans jeton CSRF → `400` ; session signée valide après login |
| 4.5 | Import | ZIP de 150 Mo via `admin.` → succès (corps 200 Mo) ; via `api.` → refus Cloudflare documenté |
| 4.6 | Édition livre | Métadonnées modifiées, `updated_at` mis à jour, catalogue reflète le changement |
| 4.7 | Média | Upload JPEG/PNG/WebP → miniature + entrée `media_assets`, Wayback archivé non servi |
| 4.8 | Docs | Édition d'un Markdown → `GET /v1/docs` reflète le contenu |
| 4.9 | Pages vitrine | Publication → `/v1/site` inclut la page ; dépublication → exclue |
| 4.10 | Rebuild | Bouton → POST du hook, statut `requested`, déploiement visible chez l'hébergeur |

## 5. Vitrine statique

| # | Vérification | Attente |
|---|---|---|
| 5.1 | Build API | `SITE_DOCS_SOURCE=api SITE_API_URL=$API npm run build` → docs présentes dans `dist/docs/...` |
| 5.2 | Build CI | `SITE_DOCS_SOURCE=repo npm run build` → succès sans réseau |
| 5.3 | Docs éditées | Publier une doc dans l'admin, reconstruire → texte à jour sur le site |
| 5.4 | Docs archivées | Retirer une doc → disparaît du build et du sitemap |
| 5.5 | check:site | `npm run check:site` → 0 lien cassé, sitemap sans brouillon |
| 5.6 | Cache | Pages HTML `Cache-Control` court ; `/_astro/*` immuable |

## 6. Infrastructure

| # | Vérification | Attente |
|---|---|---|
| 6.1 | TLS | `curl -sI https://api...` → `200`, TLS valide, redirection 80→443 |
| 6.2 | Full strict | Certificat d'origine accepté ; pas de `526` |
| 6.3 | Cache règles | `curl -sI $API/v1/catalogue` → `cf-cache-status: DYNAMIC/BYPASS` ; média → `HIT` après 2 appels |
| 6.4 | Proxy | `cf-ray` présent sur `api.` ; absent sur `admin.` (DNS-only) |
| 6.5 | Redémarrage | `docker kill` du conteneur → relance automatique < 60 s, healthcheck vert |
| 6.6 | Volume | Redéploiement → packs/médias/docs intacts |
| 6.7 | Logs | Coolify affiche les logs ; aucune PII (e-mail, téléphone, texte) |
| 6.8 | Secrets | `git grep -i "STORYLINGO_AUTH_SECRET\|api.env\|keystore"` → aucun secret versionné |

## 7. Sauvegardes et restauration

| # | Vérification | Attente |
|---|---|---|
| 7.1 | Dump base | Sauvegarde nightly présente (Supabase ou `pg_dump`) |
| 7.2 | Volume | Archive restic sur R2 datée de la veille |
| 7.3 | Restauration base | Restauration sur projet de test → `/v1/catalogue` répond |
| 7.4 | Restauration volume | `restic restore` sur staging → audio 206, médias 200 |
| 7.5 | Durée | Durée réelle notée (< 30 min) |
| 7.6 | Rétention | 14 sauvegardes quotidiennes, 8 hebdomadaires |

## 8. Observabilité et analytics

| # | Vérification | Attente |
|---|---|---|
| 8.1 | Sentry API | Exception forcée sur staging → événement reçu, sans en-têtes sensibles |
| 8.2 | Sentry app | Crash de test → événement avec release/commit |
| 8.3 | Sonde | Arrêt du conteneur → alerte reçue < 3 min |
| 8.4 | PostHog opt-in | Consentement refusé → aucun événement réseau |
| 8.5 | PostHog events | Consentement donné → `app_opened` reçu, propriétés primitives seulement |
| 8.6 | Pas de PII | Aucun e-mail, téléphone, texte de lecture dans PostHog/Sentry |
| 8.7 | Replay/geo | Session replay et géolocalisation désactivés côté projet |

## 9. Non-régression applicative

- `flutter analyze` : 0 issue.
- `flutter test` : 42 fichiers, tous verts.
- `python -m pytest server/tests tools/content/tests` : tous verts.
- `site-checks` (CI) : `npm ci`, `check`, `check:api`, `build`, `check:site` verts.
- Un parcours réel sur appareil : onboarding → lecture → audio (206) → dictionnaire →
  révision → synchronisation → paywall → mobile money (Android, flag activé).

## 10. Retour arrière

| # | Vérification | Attente |
|---|---|---|
| 10.1 | DNS | TTL 300 avant bascule ; retour à l'ancienne IP < 5 min |
| 10.2 | Base | Dump restauré si le schéma a changé ; catalogue identique |
| 10.3 | Vitrine | Ancien build resservi par l'ancien hébergement |
| 10.4 | Client | `API_BASE_URL` inchangé ; aucune mise à jour d'app requise |

## 11. Sign-off

- [ ] Toutes les lignes des sections 1 à 9 passent sur staging puis production.
- [ ] Les secrets de production sont absents du dépôt et des logs.
- [ ] La restauration complète a été exécutée et datée.
- [ ] Le propriétaire de l'ancien stack valide l'extinction après 30 jours.
