# Vitrine Astro

Le contenu éditorial de base vit dans `content/site.json`. Le back-office peut
le surcharger au build via l'export public du serveur.

## Build local

```bash
cd site
npm ci
npm run build
```

Sans variable d'environnement, `site.json` est utilisé tel quel.

## Build branché sur le back-office

```bash
# serveur API avec back-office actif (STORYLINGO_ADMIN_TOKEN défini)
SITE_API_URL=http://127.0.0.1:8765 npm run build
```

Astro appelle `GET /v1/site` une fois au build et fusionne :

- identité : nom, accroche, URL de l'app web, boutons stores, note, e-mail ;
- tarifs : montant mensuel, annuel, devise, note ;
- livre mis en avant (`featuredBookId`, doit exister dans `site.json`) ;
- page `home` (ou `accueil`) : bloc hero et titre ;
- page `tarifs` : bloc hero (CTA premium) et FAQ ;
- métadonnées des pages `home`, `methode`, `livres`, `tarifs`.

Les blocs `text`, `cards` et `image` restent réservés aux usages ultérieurs :
la vitrine n'affiche que les zones qu'elle connaît.

Procédure de publication : éditer puis **publier** dans `/admin/site`, puis
relancer `npm run build` (et le déploiement Qoder Sites). Les brouillons et
pages archivées ne sont jamais servis par `/v1/site`.

Si `SITE_API_URL` est défini mais que l'export échoue ou est invalide, le build
s'arrête avec une erreur explicite.

## Vérifications

```bash
npm run check      # types Astro
npm run check:api  # fusion /v1/site (sans réseau)
npm run check:site # liens et SEO du build
```