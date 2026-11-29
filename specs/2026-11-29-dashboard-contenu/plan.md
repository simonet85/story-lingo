# Plan — Phase 23

## Tranche 1 — Modèle de contenu et migration

- `server/app/models.py` : `SitePage` (slug unique, title, meta_description,
  blocks JSON texte, status, updated_at, updated_by, archived_at,
  version), `SiteSetting` (clé/valeur JSON), `MediaAsset` (kind, filename,
  alt, width, height, bytes, created_at, archived_at).
- `server/app/site_content.py` (nouveau) : schéma des blocs (`hero`, `text`,
  `cards`, `faq`, `image`), validation (longueurs, types, slugs réservés),
  sérialisation et export `{pages, settings}`.
- Migration `ensure_schema` : création idempotente des tables, aucune
  modification destructive des tables existantes.
- Tests `server/tests/test_site_content.py` : validation des blocs, slugs
  uniques, export brouillon exclu.

## Tranche 2 — Routes admin et API publique

- `server/app/admin/site_routes.py` (nouveau, inclus dans le routeur admin) :
  - `GET /admin/site` (liste + recherche/filtre), `GET/POST /admin/site/new`,
    `GET/POST /admin/site/{slug}` (édition), `POST /admin/site/{slug}/publish`,
    `POST /admin/site/{slug}/archive`, duplication ;
  - `GET/POST /admin/site/reglages` ;
  - `GET/POST /admin/media`, upload et archivage.
  - Réutilisation de `require_admin`, `_check_csrf`, `_render`, des helpers
    de notice et des limites d'upload existantes.
- `server/app/routes.py` : `GET /v1/site` (public, ETag/304, cache court),
  servage des médias publiés sous `/media/` via `StaticFiles` (dossier
  `server/media/`, hors Git).
- Tests `server/tests/test_admin_site.py` : auth (401/redirection), CSRF
  absent/incorrect, CRUD, publish/archive, unicité du slug, upload refusé
  (type/taille), ETag, média non publié invisible.
- `server/tests/test_site_api.py` : contenu publié seul, 304, pas de fuite.

## Tranche 3 — Design system et refonte du back-office

- Extraire le CSS de `base.html` vers `server/app/admin/static/admin.css`
  (servi par `StaticFiles`) ; tokens `DESIGN.md` déjà présents, à compléter
  (typographie, densité, pastilles, tableaux).
- Charger `impeccable context` sur le back-office avant édition (mode
  Operate) ; structure reprise de `docs/web-mobile-dashboard.png` :
  - barre latérale : sections **Catalogue**, **Site**, **Médias**, pied de
    session ;
  - en-tête de page : titre, sous-titre, action primaire ;
  - rangée de KPI (livres, chapitres, pages publiées, médias) ;
  - tableaux avec recherche, filtre de statut, pastilles et actions.
- Nouveaux écrans : `site_pages.html`, `site_page_edit.html` (formulaire
  blocs typés), `site_settings.html`, `media.html`.
- Refonte des écrans existants (livres, détail, édition, import, connexion)
  sans changer les parcours ; les tests fonctionnels restent la référence.
- Vérifier 360/768/1280 px, clavier, axe, `prefers-reduced-motion`.

## Tranche 4 — Intégration vitrine

- Adapter de la phase 22 : `SITE_API_URL` optionnel →
  `GET /v1/site` au build ; sinon `site/content/site.json`.
- Documenter la procédure : éditer dans `/admin/site`, publier, relancer le
  build de `site/` (Qoder Sites) pour propager.
- Vérifier que l'export contient exactement ce que la vitrine affiche
  (tarifs, CTA, livre mis en avant, FAQ).

## Tranche 5 — Validation

- `pytest server/tests` (dont nouveaux tests) ; `flutter analyze` et
  `flutter test` inchangés (aucun fichier app modifié).
- Scénario Chrome/CDP : connexion, création de page, édition, publication,
  export `/v1/site`, upload média, archivage ; captures 1280/360.
- `dart format` non applicable ; vérifier `python -m compileall` ou
  équivalent.
- Remplir `validation.md` : résultats, captures, limites (pas de rôles, pas
  d'édition des docs, rebuild manuel du site).