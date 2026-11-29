# Phase 22 — Exigences : site vitrine, SEO et `/docs/*`

## Contexte

Storylingo possède déjà trois surfaces web distinctes :

- `web/` : shell **Flutter Web** de l'app (tableau de bord de consultation et
  lecture), servi sur le même domaine que l'app ; il n'est **pas remplacé**
  par cette phase.
- `/admin` (FastAPI, Jinja) : back-office CRUD interne (livres, import de
  packs, édition, accès gratuit/payant, suppression), aux couleurs crème/vert.
- `docs/` : captures d'écran de l'app et références de design utilisées par le
  README.

Il manque une **vitrine publique** : promesse, méthode, catalogue, tarifs,
documentation. Les artefacts de design existent (`PRODUCT.md`,
`DESIGN.md` : monde « papier crème et encre », vert `#2F5D50`, accent ambre) et
la skill `impeccable` guide le travail visuel. Les captures de `docs/`
inspirent la structure (barre latérale, cartes d'indicateurs, tableaux) sans
reprendre aucune marque ni image tierce.

Objectif : un site statique, rapide et indexable dans `site/`, plus une
section `/docs/*` alimentée par le dossier `docs/`.

## Décisions de cadrage

- **Site statique séparé**, dans `site/`, généré avec **Astro**, déployé via
  Qoder Sites. Aucun serveur applicatif, aucun accès direct à la base.
- **Le Flutter Web de `web/` reste en place** : la vitrine le traite comme
  une surface existante (lien « Ouvrir l'app web » optionnel), ne le réécrit
  pas et n'héberge pas son build.
- **Le back-office `/admin` reste l'outil interne** : il n'est pas promu par
  la vitrine, reste `noindex`, et son refonte est cadrée par la phase 23.
- **Source de contenu en deux temps** : cette phase lit le contenu vitrine
  depuis `site/content/` (JSON + Markdown versionnés). La phase 23 ajoute
  l'édition via `/admin` et une exportation consommée au build ; le contrat
  JSON est défini ici pour ne pas réécrire les pages.
- **`/docs/*` alimenté par `docs/`** : le dossier devient la source unique de
  la documentation publique (Markdown + captures existantes).
- **Pas de contenu inventé** : six livres, niveaux, tarifs et méthode viennent
  de `PRODUCT.md`, `specs/` et du catalogue réel. Prix affichés `3 500` /
  `30 000` FCFA avec mention « tarifs indicatifs, à confirmer ».
- **Français uniquement** ; anglais reporté.
- **Design par `impeccable`** : `context` chargé avant toute édition UI,
  `DESIGN.md` comme autorité visuelle, mode Persuade pour la vitrine et Read
  pour la documentation. Aucune image de marque tierce.
- **Pas de tracking par défaut** : aucun cookie, aucun analytics, aucune
  donnée personnelle.

## Arborescence et contenus

| Route | Contenu |
|---|---|
| `/` | Promesse, trois gestes (lire / écouter / réviser), aperçu des 6 livres, CTA « bientôt sur les stores », lien docs |
| `/methode` | Parcours 28 jours, 7–10 min/jour, karaoké, dictionnaire, SRS, hors-ligne, streak protégé |
| `/livres` | Six fiches (titre, auteur, niveau, durée, accès gratuit/premium) |
| `/tarifs` | Gratuit (3 starters) vs Premium (mensuel/annuel, bibliothèque complète, téléchargements, SRS complet) |
| `/docs` | Index public généré depuis `docs/` |
| `/docs/guide/*` | Guides utilisateur (prise en main, niveaux, lecture/écoute, vocabulaire, hors-ligne, compte) |
| `/docs/tech/*` | Format des packs, API catalogue, installation du serveur, build de l'app |
| `/legal/confidentialite` | Confidentialité minimale (données locales, analytics opt-in pseudonyme, comptes) |
| `/legal/cgu` | Conditions d'utilisation minimales |
| `/404` | Erreur avec retour accueil |

## Functional Requirements

### SEO et découverte

- **FR-22.1** — Chaque page a un `title` (≤ 60), une `meta description`
  (≤ 155), une URL canonique absolue et `lang="fr"`.
- **FR-22.2** — Open Graph et Twitter Card par page, image OG 1200×630 issue
  de la direction visuelle de `DESIGN.md`.
- **FR-22.3** — `sitemap.xml` et `robots.txt` générés au build ; `/docs/*`
  indexé sauf `draft: true` (exclu du build et du sitemap).
- **FR-22.4** — JSON-LD : `Organization`, `WebSite`, `SoftwareApplication`,
  `Book`/`ItemList`, `FAQPage`, `BreadcrumbList`, cohérents avec le contenu
  visible.
- **FR-22.5** — HTML sémantique (un `h1` par page), URLs stables, liens
  internes explicites, redirections pour les anciennes routes si besoin.
- **FR-22.6** — Aucun contenu essentiel rendu uniquement en JavaScript.

### Performance et accessibilité

- **FR-22.7** — Build statique sans JS requis pour lire une page ; budget
  LCP < 2,5 s en mobile 4G simulé, CLS < 0,1.
- **FR-22.8** — Captures de `docs/` en AVIF/WebP, dimensions explicites,
  `loading="lazy"` hors premier écran.
- **FR-22.9** — WCAG AA : contrastes, focus visible, clavier,
  `prefers-reduced-motion`, alternatives textuelles ; rendu vérifié à 360,
  768 et 1280 px.
- **FR-22.10** — Polices auto-hébergées ou système ; aucune ressource tierce
  bloquante.

### `/docs/*`

- **FR-22.11** — Pages générées depuis `docs/**/*.md` ; les captures
  existantes (`01-mobile.png` … `web-mobile-dashboard.png`) sont réutilisées
  et optimisées, jamais dupliquées.
- **FR-22.12** — Navigation docs : index, sections `guide` et `tech`, fil
  d'Ariane, sommaire, précédent/suivant.
- **FR-22.13** — Note interne = `draft: true` ; exclue du build et du sitemap.
- **FR-22.14** — Contenu factuel : commandes copiables, chemins réels
  (`pip install -r server/requirements.txt`, `API_BASE_URL`), aucun secret,
  aucune promesse non livrée.

### Contenu, design et conformité

- **FR-22.15** — Contenu vitrine lu depuis `site/content/` via un adaptateur
  unique (même contrat JSON que la phase 23) ; aucun texte codé en dur dans
  les composants de page.
- **FR-22.16** — Design guidé par `DESIGN.md` et la structure des captures de
  `docs/` (barre latérale, cartes d'indicateurs, tableaux, pastilles d'état)
  appliquée avec les tokens Storylingo ; aucune reprise de marque, logo ou
  image tierce.
- **FR-22.17** — Mentions légales et confidentialité présentes avant mise en
  ligne ; aucun CTA actif vers un store non publié (état « bientôt
  disponible ») ; aucun avis, note ou chiffre d'utilisateurs inventé.
- **FR-22.18** — Aucun lien public vers `/admin` ; la vitrine ne référence que
  `web/` (app web existante) comme surface publique.
- **FR-22.19** — Ton positif, jamais punitif, aligné avec la mission ;
  relecture FR.

## Hors périmètre

- Refonte ou remplacement du Flutter Web `web/` ; édition du back-office
  (phase 23).
- Blog/CMS, compte utilisateur, paiement sur le site, tableau de bord public.
- Version anglaise, analytics/tracking, A/B testing, cookies.
- Publication réelle sur les stores, nom de domaine définitif (à confirmer),
  e-mails transactionnels.

## Critères d'acceptation

- Build statique sans erreur ; toutes les routes ci-dessus existent.
- `sitemap.xml`, `robots.txt`, JSON-LD et balises sociales validés sur `/`,
  `/livres`, `/tarifs`.
- Parcours clavier complet, axe sans violation bloquante, contrastes AA.
- `/docs/*` généré depuis `docs/`, captures optimisées, aucun lien mort.
- Aucun secret, aucune donnée personnelle, aucune affirmation non livrée.