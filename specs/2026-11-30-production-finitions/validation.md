# Phase 24 — validation : production et finitions

Date : 2026-11-29. Branche : `feature/phase-17-parcours-entree`.
Périmètre : guides HTML de production, comptes admin et RBAC, livre
vedette exporté, blocs et pages arbitraires de la vitrine, reconstruction
automatique sur VPS, édition des docs Markdown, documentation et CI.

## Definition of done

- [x] Trois guides autonomes dans `docs/production/` (API, vitrine,
      application) : CSS de la charte inline, sommaire, encadrés, blocs de
      code, tableau, `:focus-visible`, `@media print`, aucun JavaScript.
- [x] `AdminUser` créé par `create_all` ; premier compte via
      `STORYLINGO_ADMIN_SETUP_TOKEN`, inscription fermée ensuite.
- [x] Connexion email + mot de passe (scrypt, 12 caractères), erreur
      générique, cookie `HttpOnly`/`SameSite=Lax`/`Secure` derrière HTTPS,
      CSRF conservé.
- [x] RBAC : `admin` = tout ; `editor` = pages, médias, docs, catalogue en
      lecture. Import, éditions de livres, réglages, utilisateurs et
      reconstruction sont refusés aux éditeurs côté serveur (403).
- [x] Gestion des comptes : création, rôle, activation, réinitialisation.
      Le dernier admin actif ne peut pas être rétrogradé ni désactivé ;
      réinitialisation et désactivation incrémentent `session_version`.
- [x] `GET /v1/site` exporte `featuredBook` depuis `featuredBookId`, même
      si le livre est absent de `site.json` ; la vitrine l'ajoute au
      catalogue.
- [x] Pages arbitraires publiées rendues sous `/site/<slug>` avec les blocs
      `text`, `cards` et `image` ; images réécrites en URL absolue de l'API.
- [x] Déclencheur de reconstruction écrit atomiquement après chaque
      mutation ; statut JSON lu par les réglages ; cache-bust limité au
      build.
- [x] Modèles `deploy/` : script, unités `path`/`service`, service API,
      Nginx statique ; job CI `site-checks`.
- [x] Édition des docs `guide` et `tech` : stockage confiné, front matter
      déterministe, H1 réinjecté, garde de taille, brouillon, reconstruction.
- [x] `server/README.md`, `site/README.md`, roadmap, tech stack et la
      validation de la phase 23 mis à jour.

## Environnement

- Python 3.12.10, FastAPI/SQLAlchemy, SQLite temporaire dans
  `.tmp/phase24/`, `.venv-server/`.
- Node 24.18.0 (poste), Astro 5 ; la CI et la production ciblent Node 22.
- Edge headless 157.0.4341.60 piloté par CDP sur `127.0.0.1:9333`
  (jamais 8080 ni 9222).
- État de test isolé : base, packs, médias, docs et cœur du rebuild sous
  `.tmp/phase24/`, ignoré par Git.
- Captures dans `.tmp/visual/phase24/`, non versionnées.

## Résultats

| Vérification | Résultat |
|---|---|
| `python -m compileall -q server` | OK |
| `pytest server/tests` | **298 passed**, 1 avertissement (`httpx`/Starlette) |
| dont `test_admin_users.py` | 9 passed |
| dont `test_admin_docs.py` | 11 passed |
| dont `test_admin_rebuild.py` | 3 passed |
| `npm run check` (contenu `site.json`) | 0 erreur, 0 avertissement, 0 indication (26 fichiers) |
| `npm run check:api` | OK |
| `npm run build` sans API | 18 pages ; `npm run check:site` : 17 URL, aucun lien mort |
| Build avec `SITE_API_URL=http://127.0.0.1:8765` | 19 pages ; `check:site` : 18 URL, aucun lien mort |
| Page `/site/journal-test/` | 3 blocs rendus ; image sur `${SITE_API_URL}/media/…` ; titre et description uniques |
| Livre vedette hors `site.json` | `Visual CRUD` présent dans `/livres` et dans `featuredBook` |
| `deploy/rebuild-site.sh` | `bash -n` OK ; succès : statut `ok`, `rsync`, page publiée dans la racine web |
| Échec de build | statut `failed`, aucun `rsync`, ancienne racine intacte |
| YAML CI | parse OK ; jobs `analyze-test`, `api-content-tests`, `site-checks` |
| `check:site` cassé | code de sortie 1 (le job CI échoue) ; restauré, code 0 |
| Navigateur 1280/768/375 | 7 pages, 0 débordement horizontal du document, focus visible, 1 seul `<h1>` |
| Secrets | aucun secret dans les fichiers suivis ; `.env` et `.env.*` ajoutés à `.gitignore` |

## Parcours admin exécuté

Serveur `uvicorn` sur `127.0.0.1:8765`, base et dossiers temporaires :

1. inscription du premier admin avec le jeton d'installation → 303 vers
   `/admin/books` ;
2. création d'un compte `editor` ; connexion : `/admin/books`,
   `/admin/site/new` et `/admin/docs` répondent 200, `/admin/site/reglages`,
   `/admin/import` et `/admin/users` répondent 403 ;
3. upload d'une image PNG (vignette générée), liste des médias ;
4. création de la page `journal-test` (blocs `text`, `cards`, `image`) puis
   publication → fichier de déclenchement avec `reason = "page-published"` ;
5. import de la fixture `visual-crud.zip`, réglages avec
   `featured_book_id = visual-crud` et prix `4 200 FCFA` ;
6. `GET /v1/site` : page publiée complète, image `/media/…`, livre vedette,
   réglages ;
7. archivage du média utilisé par la page publiée → **409** ;
8. création d'un document `guide` → fichier avec front matter, H1, statut
   de déclenchement `docs` ; second envoi avec un `#` dans le corps → 400 ;
9. seconde inscription → 404 (inscription fermée).

## Rebuild simulé

Le script `deploy/rebuild-site.sh` a été exécuté sur une copie isolée de la
vitrine (`.tmp/phase24/site-copy`) avec un `rsync` de test qui journalise et
copie réellement :

- succès : `npm ci`, `check`, `check:api`, `build`, `check:site` verts,
  statut `ok` avec commit court, copie de l'ancienne racine, `rsync` et page
  publiée disponible dans la racine web ;
- échec : API injoignable → statut `failed` (« astro build a échoué »),
  `rsync` jamais appelé, fichier témoin de l'ancienne racine conservé.

La simulation a révélé un défaut : `SITE_API_CACHE_BUST=1` était exporté
pour toutes les étapes, ce qui faisait échouer l'assertion d'URL de
`check:api`. Le cache-bust est désormais posé uniquement sur `npm run build`.

## Captures (`.tmp/visual/phase24/`)

- `login-1280/768/375.png`
- `users-1280/768/375.png`
- `doc-editor-1280/768/375.png`
- `site-page-1280/768/375.png` — page arbitraire avec texte, cartes, image
- `guide-api-1280/768/375.png`
- `guide-vitrine-1280/768/375.png`
- `guide-app-1280/768/375.png`
- `guide-vitrine-print-1280.png` — aperçu impression
- `report.json` — titres, `h1`, débordements, focus, image détectée

À 375 px, les tableaux des guides défilent dans leur propre boîte
(`display: block; overflow-x: auto`) ; le document ne déborde pas.

## Limites assumées

1. **Pas de déploiement VPS réel** : les unités systemd et Nginx sont des
   modèles vérifiés par lecture et par simulation ; la mise en ligne reste
   manuelle et suit les guides.
2. **Pas de run GitHub Actions** : le YAML est parsé localement et les
   commandes du job `site-checks` rejouées ; le premier run réel aura lieu
   au push.
3. **Simulation Windows** : `npm ci` dans `site/` a échoué sur un verrou
   `EPERM` du binaire Rollup ; la reconstruction a donc tourné sur une copie
   isolée sans `node_modules`. Le même script s'exécute sous Linux en
   production.
4. **iOS** : bundle id et icônes prêts, mais signature, build et TestFlight
   exigent un Mac ; non exécutés.
5. **Pas d'e-mail** : la réinitialisation consiste pour un admin à définir
   un nouveau mot de passe dans `/admin/users` ; aucun lien « mot de passe
   oublié » n'est envoyé.
6. **Deux rôles seulement** (`admin`, `editor`) ; pas de permissions fines
   par page ni de journal d'audit au-delà de `updated_by`.
7. **Docs sans historique** : l'édition écrase le fichier (écriture
   atomique) ; la sauvegarde de `/var/lib/storylingo/docs` fait foi.
8. **Guides HTML non publiés** : ce sont des artefacts du dépôt, pas des
   pages du site vitrine ; ils s'ouvrent localement ou se servent à part.
9. **Titres** : l'unicité est contrôlée entre pages publiées ; une collision
   avec une route statique n'est détectée qu'au build par `check:site`.
10. **Captures non versionnées** : preuves locales uniquement.

## Reproduction

```bash
cd C:/Users/DELL/Projets/story-lingo

# Suites serveur
.venv-server/Scripts/python.exe -m compileall -q server
.venv-server/Scripts/python.exe -m pytest server/tests -q

# Vitrine sur le contenu de base, puis branchée sur l'API
cd site
npm run check && npm run check:api && npm run build && npm run check:site
SITE_API_URL=http://127.0.0.1:8765 SITE_API_CACHE_BUST=1 npm run build

# API de test (jetons éphémères, jamais en production)
STORYLINGO_DATABASE_URL="sqlite:///C:/Users/DELL/Projets/story-lingo/.tmp/phase24/api.db" \
STORYLINGO_CONTENT_DIR="…/.tmp/phase24/packs" \
STORYLINGO_MEDIA_DIR="…/.tmp/phase24/media" \
STORYLINGO_DOCS_DIR="…/.tmp/phase24/docs" \
STORYLINGO_ADMIN_SETUP_TOKEN=phase24-setup \
STORYLINGO_ADMIN_SESSION_SECRET=phase24-secret \
STORYLINGO_SITE_REBUILD_TRIGGER="…/.tmp/phase24/sitebuild/rebuild.trigger" \
STORYLINGO_SITE_REBUILD_STATUS="…/.tmp/phase24/sitebuild/rebuild-status.json" \
.venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app \
  --factory --host 127.0.0.1 --port 8765

# Reconstruction simulée
STORYLINGO_APP_DIR="…/story-lingo" \
STORYLINGO_SITE_DIR="…/.tmp/phase24/site-copy" \
STORYLINGO_WEB_ROOT="…/.tmp/phase24/webroot" \
STORYLINGO_SITE_REBUILD_STATUS="…/.tmp/phase24/sitebuild/script-status.json" \
SITE_API_URL=http://127.0.0.1:8765 bash deploy/rebuild-site.sh

# Navigateur
"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
  --headless=new --remote-debugging-port=9333 \
  --user-data-dir=…/.tmp/phase24/edge about:blank
python -m http.server 8766 --bind 127.0.0.1   # dans …/site-copy/dist
node .tmp/phase24/capture.mjs
```