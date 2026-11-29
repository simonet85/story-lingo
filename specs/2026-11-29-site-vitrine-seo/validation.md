# Phase 22 — validation : site vitrine, SEO et `/docs/*`

Date : 2026-11-29. Branche : `feature/phase-17-parcours-entree`.

## Definition of done

- [x] Build statique sans erreur ; les 18 routes existent.
- [x] `/docs/*` généré depuis `docs/guide` et `docs/tech` (10 pages).
- [x] `sitemap-index.xml`, `robots.txt`, JSON-LD et balises sociales validés.
- [x] Aucun lien mort, ancres de catalogue comprises (`check-site`).
- [x] Parcours clavier vérifié (Tab) sur l'accueil, les tarifs et un guide.
- [x] Rendu vérifié à 360, 768 et 1280 px, sans débordement horizontal.
- [x] Contenu éditorial dans `site/content/site.json`, aucun secret, aucun
      tracking, aucun avis inventé.

## Environnement

- Astro 5.18.2, `@astrojs/sitemap` 3.7.6, `sharp` 0.34.5, Node 24.18.0.
- Lighthouse 12.2.1 (émulation mobile par défaut), `astro check`,
  `html-validate` 9.7.1.
- Aperçu local : `npm run preview` sur `http://127.0.0.1:4321`.

## Résultats

| Vérification | Résultat |
|---|---|
| `npm run build` | 18 pages en ~1,8 s, sitemap généré |
| `npx astro check` | 0 erreur, 0 avertissement, 0 indication |
| `npm run check:site` | 18 pages, 17 URLs au sitemap, aucun lien mort, aucune ancre manquante |
| Statuts HTTP (aperçu) | 200 sur les 17 routes publiques, `/robots.txt`, `/sitemap-index.xml`, l'image OG ; 404 sur une URL inconnue |
| Lighthouse `/` | performance 100, accessibilité 100, bonnes pratiques 100, SEO 100 |
| Lighthouse `/livres`, `/tarifs`, `/docs/tech/catalogue-api`, `/docs/guide/prise-en-main` | 100 / 100 / 100 / 100 |
| LCP / CLS / TBT (mobile simulé) | 0,9 s / 0 / 0 ms ; 9–11 Ko, 3–4 requêtes |
| Titres, descriptions, `h1` | ≤ 60, ≤ 155, un `h1` par page sur les 18 pages |
| JSON-LD | `Organization`, `WebSite`, `SoftwareApplication` (accueil) ; `ItemList` + 6 `Book` (livres) ; `FAQPage` (tarifs) ; `TechArticle` ×10 et `BreadcrumbList` ×15 ; JSON valide partout |
| Open Graph / Twitter | `og:title`, `og:description`, `og:url`, `og:image` 1200×630, `twitter:card=summary_large_image` |
| `robots.txt` | `Allow: /`, `Disallow: /admin`, lien `sitemap-index.xml` |
| Sitemap | 17 URLs, `/404` exclu |
| Clavier | lien d'évitement premier, anneau de focus sur chaque élément, aucun piège ; ordre source = ordre visuel |
| Débordement | aucun à 360 et 390 px sur les 18 routes (script CDP) |
| Contenu | 6 livres recoupés avec `assets/content/*/manifest.json` : niveau, accès gratuit, durée conformes |
| Secrets | aucun (seule variable attendue : `SITE_URL`, sans valeur versionnée) |

## Écarts assumés

1. **Captures de `docs/` non republiées (FR-22.8, FR-22.11).** Les images à
   la racine de `docs/` (`01-mobile.png`, `web-mobile-dashboard.png`…) sont
   des références de design tierces (ReadStream, BookTok, BookScope) ; les
   republier violerait FR-22.16 (« aucune reprise de marque, logo ou image
   tierce »). La documentation est donc purement typographique, sans
   raster : OCR/AVIF sans objet. L'image OG est générée localement depuis un
   SVG original (`site/scripts/generate-og.mjs`).
2. **Pas de CTA « Ouvrir l'app web ».** `site.json` laisse
   `appWebUrl: null` : le build Flutter Web n'est pas hébergé, un lien
   serait mort (FR-22.17). Le champ permet de l'activer à l'hébergement.
3. **`README.md` et `specs/roadmap.md` non modifiés.** Le plan (Tranche 5)
   prévoit leur mise à jour une fois le site en ligne ; le déploiement
   Qoder Sites et le domaine restent à faire.
4. **`html-validate`.** Les règles par défaut signalent les styles inline du
   surlignage Shiki et les `>` bruts dans le texte des blocs de code ; les
   deux sont du HTML5 valide. Avec ces deux règles désactivées, 0 erreur
   structurelle.

## Limites

- Site non déployé : `SITE_URL` (canonical, sitemap, robots) vaut encore
  `https://storylingo.example` et doit être fixé au déploiement.
- Rich Results Test non exécuté (pas d'URL publique) ; JSON-LD validé
  syntaxiquement et par cohérence avec le contenu.
- Version anglaise, publication sur les stores et prix définitifs hors
  périmètre ; tarifs affichés comme indicatifs.
- Back-office `/admin` non promu ni refondu : phase 23.
- CI non configurée (`npm run check:site` est prêt à l'emploi).

## Commandes de reproduction

```bash
cd site
npm ci
npm run build
npx astro check
npm run check:site
npm run preview   # http://127.0.0.1:4321
```