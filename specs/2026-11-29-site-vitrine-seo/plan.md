# Plan — Phase 22

## Tranche 1 — Socle `site/` et design

- `site/` : projet Astro statique, `npm` avec lockfile commité, dépendances
  minimales (Astro, `@astrojs/sitemap`, `sharp`).
- Charger `impeccable context` sur `site/` avant toute édition ; `PRODUCT.md`
  et `DESIGN.md` font foi. Reprendre la structure des captures de `docs/`
  (navigation latérale sur les pages profondes, cartes de section, tableaux
  de livres) avec les tokens Storylingo, sans marque tierce.
- `site/src/styles/tokens.css` : reprise des tokens de `DESIGN.md`
  (vert `#2F5D50`, crème `#F7F1E6`, encre `#1B1F1D`, ambre `#E4A23C`).
- `site/src/content/` : adaptateur unique `loadSiteContent()` lisant
  `site/content/site.json` (contrat de la phase 23) — pages, tarifs, FAQ,
  état des CTA, livre mis en avant.
- Layouts : `BaseLayout` (head SEO, header, footer), `DocLayout`,
  composants `BookCard`, `PriceCard`, `SectionHeader`.

## Tranche 2 — Pages vitrine

- `/` : promesse, trois gestes, aperçu des six livres, aperçu 28 jours,
  CTA « bientôt sur les stores », lien documentation.
- `/methode` : 28 jours, session 7–10 min, karaoké, dictionnaire au tap, SRS,
  hors-ligne, streak protégé.
- `/livres` : `sleepy-hollow-a2` (A2, gratuit), `wizard-oz-a2` (A2, premium),
  `speckled-band-b1` (B1, gratuit), `jekyll-hyde-b1` (B1, premium),
  `frankenstein-b2` (B2, gratuit), `rue-morgue-b2` (B2, premium).
- `/tarifs` : gratuit vs Premium, prix avec mention « tarifs indicatifs, à
  confirmer » ; pas de faux avis.
- `/legal/confidentialite`, `/legal/cgu`, `/404`.
- Captures : réutiliser `docs/01-mobile.png` … `docs/web-mobile-dashboard.png`
  pour illustrer l'app et la surface web existante ; lien « Ouvrir l'app web »
  vers le build Flutter Web, sans l'héberger ni le modifier.

## Tranche 3 — `/docs/*` depuis `docs/`

- Conserver les captures à la racine de `docs/` (README inchangé) ; ajouter
  `docs/guide/*.md` et `docs/tech/*.md`.
- Guide : prise en main, niveaux A2–B2, lecture/écoute/karaoké, vocabulaire
  et révision, hors-ligne et téléchargements, compte et synchronisation.
- Tech : format des packs, catalogue et API (`/v1/catalogue`, téléchargements
  protégés), installation serveur (`python -m venv .venv-server`,
  `pip install -r server/requirements.txt`, `uvicorn`, `API_BASE_URL`),
  build de l'app et du Flutter Web existant.
- Collecte Astro de `docs/**/*.md` (front matter `title`, `section`, `order`,
  `draft`) → `/docs/<section>/<slug>` ; sommaire, précédent/suivant.
- Images optimisées (AVIF/WebP, largeur max, dimensions explicites).

## Tranche 4 — SEO et technique

- Head par page : title, description, canonical, OG/Twitter, image 1200×630,
  `lang="fr"`.
- `@astrojs/sitemap` + `robots.txt` ; JSON-LD (`Organization`, `WebSite`,
  `SoftwareApplication`, `Book`/`ItemList`, `FAQPage`, `BreadcrumbList`).
- Vérifications : crawl local des liens, HTML valide, Rich Results Test,
  axe + clavier, budgets LCP/CLS.

## Tranche 5 — Déploiement et validation

- Déploiement via Qoder Sites (build statique), domaine à confirmer ; le site
  ne dépend ni de l'API ni de la base.
- Remplir `validation.md` (build, routes, SEO, a11y, perf, captures finales,
  limites : pas de version EN, stores non publiés, prix à confirmer, dashboard
  hors sujet).
- Mettre à jour `README.md` (lien vitrine) et `specs/roadmap.md` (bloc phase
  22) une fois le site en ligne.