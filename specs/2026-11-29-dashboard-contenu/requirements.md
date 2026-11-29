# Phase 23 — Exigences : tableau de bord contenu (web)

## Contexte

Le back-office existe déjà : `/admin` (FastAPI + Jinja, `server/app/admin/`)
avec authentification par jeton, session signée, CSRF, et CRUD des livres —
liste, détail, édition des métadonnées, import ZIP, bascule gratuit/payant,
suppression réversible. Il utilise déjà les couleurs Storylingo (crème, vert,
ambre) et une structure type tableau de bord : barre latérale, cartes
d'indicateurs, tableau paginé.

Il manque deux choses :

1. **Le contenu du site** (pages vitrine, tarifs, FAQ, état des CTA, médias)
   n'a pas de modèle ni d'écran d'édition ; il vit aujourd'hui en fichiers
   versionnés (phase 22).
2. La **qualité visuelle et ergonomique** du back-office doit suivre la
   direction de `DESIGN.md` et la structure des captures de `docs/`
   (`web-mobile-dashboard.png` : barre latérale, KPI, recherche/filtres,
   tableau avec pastilles d'état, actions de page), sans reprendre aucune
   marque ni image tierce.

La page web Flutter (`web/`) est la surface publique de consultation ; elle
n'est pas concernée : le tableau de bord est l'outil **interne** `noindex`.

## Décisions de cadrage

- **Étendre `/admin` existant**, pas de second back-office : on réutilise
  l'authentification, la session, le CSRF et les garde-fous d'upload déjà
  testés.
- **Rendu serveur Jinja + un design system CSS partagé** (tokens
  `DESIGN.md`), pas de framework JS. Les rares interactions (confirmations,
  recherche locale) restent du HTML/JS minimal.
- **Contrat de contenu unique** `site.json`/`GET /v1/site` consommé par la
  vitrine (phase 22) : l'admin est la source d'édition, le site la lecture.
- **La documentation technique reste dans `docs/`** (Markdown versionné,
  revu en PR) : elle n'est pas éditée depuis l'admin dans cette phase. Seul
  le contenu vitrine (pages marketing, tarifs, FAQ, médias) est éditable.
- **Design par `impeccable`** en mode Operate : densité, scanabilité,
  cohérence, états vides et erreurs ; `DESIGN.md` fait foi ; captures de
  `docs/` = référence de structure uniquement.
- **Sécurité inchangée** : jeton admin + session + CSRF, `noindex`, aucune
  donnée personnelle, aucun secret affiché.

## Modèle de contenu

- `site_pages` : `slug` unique, `title`, `meta_description`, `blocks` (JSON
  typé : `hero`, `text`, `cards`, `faq`, `image`), `status`
  (`draft`/`published`), `updated_at`, `updated_by` (libellé de session,
  pas d'identité personnelle), `version`.
- `site_settings` : libellés de prix et montants affichés, état des CTA
  (`soon`/`live`), liens stores, livre mis en avant, image OG par défaut.
- `media_assets` : type (`cover`, `og`, `screenshot`), fichier, `alt`,
  dimensions, taille, `created_at`.
- L'export public `GET /v1/site` ne contient que les pages `published` et les
  réglages publics, avec `ETag` et cache court.

## Functional Requirements

### CRUD contenu du site

- **FR-23.1** — `/admin/site` liste les pages : slug, titre, statut,
  dernière modification, auteur de session ; recherche et filtre par statut.
- **FR-23.2** — Création, édition, duplication et suppression réversible
  (archivage) d'une page ; slug unique, validation longueurs et HTML autorisé
  (sous-ensemble de blocs, aucun script).
- **FR-23.3** — Bascule brouillon/publié explicite ; une page publiée est
  immédiatement servie par `GET /v1/site` avec un nouvel `ETag`.
- **FR-23.4** — Édition des réglages publics (`/admin/site/reglages`) :
  prix affichés, état des CTA, liens stores, livre mis en avant, image OG.
- **FR-23.5** — Médiathèque (`/admin/media`) : upload JPEG/PNG/WebP borné en
  taille, redimensionnement des vignettes, texte alternatif obligatoire,
  suppression réversible, fichiers servis sous `/media/` avec cache.
- **FR-23.6** — Le CRUD livres existant est conservé à l'identique
  fonctionnellement ; les `genres` deviennent éditables (liste validée
  contre les ids d'intérêts) et un attribut « mis en avant » est exposé aux
  réglages du site.

### API publique

- **FR-23.7** — `GET /v1/site` (public) renvoie `{pages, settings}` des
  contenus publiés uniquement ; `ETag`/`If-None-Match` supportés ; aucune
  donnée interne (brouillons, session, médias non publiés).
- **FR-23.8** — `GET /v1/site` ne dépend d'aucun jeton et ne fait aucune
  écriture ; le build de la vitrine peut le consommer, avec repli sur
  `site/content/site.json` quand l'API n'est pas configurée.

### Design et ergonomie

- **FR-23.9** — Design system CSS unique pour le back-office : tokens de
  `DESIGN.md`, composants `btn`, `panel`, `stat`, `table`, `pill`, `field`,
  `empty-state` ; aucune couleur ni police hors tokens.
- **FR-23.10** — Structure inspirée de `docs/web-mobile-dashboard.png` :
  barre latérale avec sections (Catalogue, Site, Médias), en-tête de page
  avec action primaire, rangée de KPI, tableau avec pastilles de statut et
  actions par ligne. Aucune marque, logo ou image tierce reprise.
- **FR-23.11** — Refonte visuelle des écrans existants (livres, détail,
  édition, import, connexion) sur le même design system, sans changer leurs
  parcours ni leurs tests fonctionnels.
- **FR-23.12** — Responsive 360/768/1280 px, clavier complet, focus visible,
  contrastes AA, `prefers-reduced-motion`, libellés de formulaire explicites.
- **FR-23.13** — États vides, chargement et erreurs explicites ; aucune
  action destructive sans confirmation ; messages de succès en `role=status`.
- **FR-23.14** — `noindex, nofollow` sur tout `/admin` ; aucun lien depuis la
  vitrine publique.

### Sécurité et robustesse

- **FR-23.15** — Toutes les routes d'écriture exigent session + CSRF ; les
  routes de lecture restent protégées par session admin.
- **FR-23.16** — Contenu riche limité à des blocs typés ; tout HTML injecté
  est échappé côté Jinja ; aucun `|safe` sur une entrée utilisateur.
- **FR-23.17** — Uploads : types et tailles validés, noms de fichiers
  générés, stockage hors du dépôt Git (`server/media/` ignoré), échec propre
  au-delà de la limite.
- **FR-23.18** — Aucun journal ni écran n'expose le jeton admin, la session
  ou des données personnelles.

## Hors périmètre

- Rôles multi-utilisateurs, SSO, journal d'audit détaillé, restauration de
  version.
- Édition de la documentation `docs/` depuis l'admin.
- Planification de publication, A/B testing, analytics dans l'admin.
- CDN médias, transformations d'images côté serveur au-delà des vignettes.
- Refonte du Flutter Web `web/` et de la vitrine (phases distinctes).

## Critères d'acceptation

- CRUD complet des pages, réglages et médias, tests pytest (auth, CSRF,
  validation, brouillon/publié, ETag, upload).
- `GET /v1/site` ne renvoie que le publié ; repli fichier documenté.
- Refonte visuelle cohérente : captures 1280/768/360, parcours clavier, axe
  sans violation bloquante ; tests de non-régression des parcours livres.
- Scénario visuel Chrome/CDP rejouant création → édition → publication →
  export, puis suppression réversible.
- Aucun secret, aucune donnée personnelle, `noindex` partout.