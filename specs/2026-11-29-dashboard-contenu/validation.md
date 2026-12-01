# Phase 23 — validation : back-office contenu et médias

Date : 2026-11-29. Branche : `feature/phase-17-parcours-entree`.
Périmètre : éditeur de pages typées, réglages du site, médiathèque,
export public `/v1/site`, refonte Operate du back-office et adaptateur
vitrine `SITE_API_URL`.

## Definition of done

- [x] `SitePage`, `SiteSetting`, `MediaAsset` créés par `ensure_schema`
      (idempotent, aucune migration destructive).
- [x] Blocs `hero`/`text`/`cards`/`faq`/`image` validés côté serveur
      (types, longueurs, liens, slugs réservés, unicité du slug).
- [x] Routes admin protégées par session + CSRF, redirections 303,
      notices, 404 propres.
- [x] `GET /v1/site` public : seules les pages publiées, ETag/304,
      `Cache-Control: public, max-age=60`, aucun champ interne.
- [x] Médiathèque : upload validé (JPEG/PNG/WebP, 8 Mo), vignette 480 px,
      servage `/media/{uuid}`, archivage qui coupe l'URL publique.
- [x] Design Operate : jetons papier/forêt, navigation responsive
      (1280/768/360), focus visible, `prefers-reduced-motion` respecté.
- [x] Adaptateur vitrine `SITE_API_URL` : fusion pure au build, repli sur
      `site/content/site.json` sans variable.
- [x] Scénario navigateur complet exécuté (captures 1280/768/360).
- [x] `pytest server/tests`, `compileall`, `astro check` et checks vitrine
      verts.

## Environnement

- Python 3.12.10, FastAPI 0.165.0, SQLAlchemy 2.1.9, uvicorn 0.54.0,
  Pillow 12.3.0, SQLite temporaire.
- Node 24.18.0, Astro 5.18.2, `@astrojs/sitemap` 3.x.
- Edge headless piloté par CDP sur `127.0.0.1:9333` (le port 9222 n'est
  pas utilisé).
- État de test isolé dans `.tmp/phase23/` (base, packs, médias), ignoré
  par Git ; aucun secret versionné (`STORYLINGO_ADMIN_TOKEN` fourni à
  l'exécution).
- Captures dans `.tmp/visual/site-admin/`, non versionnées.

## Résultats

| Vérification | Résultat |
|---|---|
| `pytest server/tests` | **268 passed**, 1 avertissement (deprecation `httpx` de Starlette) |
| dont `test_site_content.py` | 35 passed |
| dont `test_admin_site.py` | 24 passed |
| dont `test_site_api.py` | 6 passed |
| `python -m compileall server` | OK |
| `npm run check` (Astro) | 0 erreur, 0 avertissement, 0 indication |
| `npm run check:api` | OK — adaptateur `/v1/site` |
| `npm run check:site` (build API) | 18 pages, 17 URLs au sitemap, aucun lien mort |
| `SITE_API_URL=… npm run build` | 18 pages ; hero « Accueil édité », CTA « Choisir mon offre », FAQ « Question 1 ? », prix `4 200 FCFA`, méta « Tarifs édités » présents dans `dist/` |
| Scénario CDP `site_admin.mjs` | OK — captures générées, export ETag `86a5aca87f8f39bc5e86437834f5da6644f04cd2d5eeae57eb64352d280233a0` |
| Débordement horizontal | 0 px à 1280, 768 et 360 (document et tableau) |
| Accessibilité de base | lien d'évitement présent, champs libellés, anneau de focus, `prefers-reduced-motion` vérifié |
| Secrets / PII | aucun (pas de téléphone, nom ou jeton dans les pages, logs ou exports) |

## Scénario navigateur

Exécuté par `tools/visual/site_admin.mjs` sur une base vierge :

1. connexion formulaire + import de la fixture `visual-crud.zip` ;
2. captures et audits des écrans livres, détail, édition, import, pages,
   réglages et médiathèque à 1280/768/360 ;
3. création d'une page `accueil-test` avec bloc texte + bloc cartes via
   l'interface, sans erreur de console ;
4. vérification que `/v1/site` renvoie 2 blocs alignés (titres et cartes) ;
5. publication, réglages (prix 4 200, livre mis en avant), export vérifié ;
6. upload d'un PNG dans la médiathèque, vignette chargée, URL publique 200,
   archivage → 404, restauration → 200 ;
7. création de `home` (hero) et `tarifs` (hero + FAQ), publication, export
   des héros, de la FAQ et des métas.

Les tests serveur couvrent en plus : CSRF absent/incorrect, slug réservé ou
dupliqué (y compris archivé), type de bloc inconnu, lien hero invalide,
cartes mal formées, cycle publier/dépublier/archiver/restaurer, duplication
`-copie`/`-copie-2`, réglages invalides, uploads non-image, alt manquant et
fuite de champs internes dans l'export.

## Captures (`.tmp/visual/site-admin/`)

- `00-login-1280.png`
- `01-books-1280/768/360.png` — catalogue
- `02-book-detail-1280.png`, `03-book-edit-1280/768/360.png`
- `04-import-1280/768/360.png`
- `05-site-pages-1280/768/360.png` — liste vide puis avec 3 pages
  (`05c-site-pages-three.png` : trois pages publiées, actions en grille 2×2)
- `05b-site-pages-after-publish.png`
- `06-page-edit-1280/360.png` — éditeur de blocs typés
- `07-settings-1280/768/360.png`
- `09-media-1280/768/360.png`, `10-media-after-upload-1280/360.png`

## Limites assumées

1. **Pas de rôles ni de permissions.** Un seul jeton admin ; pas de
   séparation éditeur/administrateur.
2. **Pas d'édition des docs Markdown** (`docs/guide`, `docs/tech`) depuis
   le back-office ; seuls les blocs de pages et les réglages sont éditables.
3. **Rebuild manuel de la vitrine.** Publier dans l'admin ne déclenche pas
   de redéploiement : il faut relancer `SITE_API_URL=… npm run build`
   puis republier Qoder Sites (procédure dans `site/README.md`).
4. **Livre mis en avant.** `featuredBookId` n'est appliqué par la vitrine
   que si le livre existe déjà dans `site/content/site.json` ; sinon la
   valeur de base est conservée.
5. **Blocs partiellement consommés.** La vitrine lit hero, FAQ, réglages,
   prix et métas ; les blocs `text`, `cards` et `image` sont stockés et
   exportés mais pas encore rendus par Astro.
6. **CGU/confidentialité** restent définies dans `site/content/site.json`,
   hors administration.
7. **Formulaire borné** à 40 blocs par page (`MAX_FORM_BLOCKS`).
8. **Pas de CI à la livraison** de cette phase ; les vérifications étaient
   manuelles. La phase 24 ajoute les jobs Flutter, API et vitrine dans
   `.github/workflows/ci.yml` (le déploiement reste manuel).
9. **Captures non versionnées** : elles servent de preuve locale et ne
   doivent pas être committées.

## Reproduction

```bash
# Base et serveur isolés
cd C:/Users/DELL/Projets/story-lingo
STORYLINGO_DATABASE_URL="sqlite:///C:/Users/DELL/Projets/story-lingo/.tmp/phase23/api.db" \
STORYLINGO_CONTENT_DIR="C:/Users/DELL/Projets/story-lingo/.tmp/phase23/packs" \
STORYLINGO_MEDIA_DIR="C:/Users/DELL/Projets/story-lingo/.tmp/phase23/media" \
STORYLINGO_ADMIN_TOKEN=phase23-token \
STORYLINGO_ADMIN_SESSION_SECRET=phase23-secret \
.venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app \
  --factory --host 127.0.0.1 --port 8765

# Navigateur headless
"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
  --headless=new --remote-debugging-port=9333 \
  --user-data-dir=C:/Users/DELL/Projets/story-lingo/.tmp/edge-phase23 about:blank

# Scénario complet
ADMIN_TOKEN=phase23-token CDP_URL=http://127.0.0.1:9333 \
  node tools/visual/site_admin.mjs

# Suites et vitrine
.venv-server/Scripts/python.exe -m pytest server/tests -q
.venv-server/Scripts/python.exe -m compileall -q server
cd site && npm run check && npm run check:api
SITE_API_URL=http://127.0.0.1:8765 npm run build && npm run check:site
```