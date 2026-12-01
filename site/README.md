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
# serveur API avec back-office actif (STORYLINGO_ADMIN_SESSION_SECRET défini)
SITE_API_URL=http://127.0.0.1:8765 npm run build
```

Astro appelle `GET /v1/site` une fois au build et fusionne :

- identité : nom, accroche, URL de l'app web, boutons stores, note, e-mail ;
- tarifs : montant mensuel, annuel, devise, note ;
- livre mis en avant : l'export fournit l'objet `featuredBook`, ajouté au
  catalogue s'il n'existe pas encore dans `site.json` ;
- page `home` (ou `accueil`) : bloc hero et titre ;
- page `tarifs` : bloc hero (CTA premium) et FAQ ;
- métadonnées des pages `home`, `methode`, `livres`, `tarifs` ;
- pages arbitraires publiées, rendues sous `/site/<slug>` avec leurs blocs
  `text`, `cards` et `image` (images réécrites en URL absolue
  `${SITE_API_URL}/media/...`).

Procédure de publication : éditer puis **publier** dans `/admin/site`, puis
relancer le build. En production le build est déclenché par le back-office
(fichier de déclenchement) et exécuté par systemd. Les brouillons et pages
archivées ne sont jamais servis par `/v1/site`.

Si `SITE_API_URL` est défini mais que l'export échoue ou est invalide, le build
s'arrête avec une erreur explicite. `SITE_API_CACHE_BUST=1` ajoute un paramètre
de cache et envoie `Cache-Control: no-cache` pour contourner le cache de 60 s
de `/v1/site` pendant une reconstruction.

## Production sur le VPS

Le VPS Hostinger héberge l'API, PostgreSQL et le build :

- racine statique servie par Nginx : `/var/www/storylingo` ;
- checkout : `/opt/storylingo` (site dans `/opt/storylingo/site`) ;
- documentation éditée hors checkout : `/var/lib/storylingo/docs`, liée depuis
  `/opt/storylingo/docs/guide` et `/opt/storylingo/docs/tech` ;
- `deploy/rebuild-site.sh` installe, vérifie, construit et publie la vitrine ;
- `deploy/storylingo-rebuild.path` surveille le fichier de déclenchement et
  lance `deploy/storylingo-rebuild.service` ;
- `deploy/nginx-storylingo.conf` sert le statique et relaie `/v1`, `/media` et
  `/admin` vers l'API.

Le détail des commandes est dans
`docs/production/deployer-vitrine.html`. Un échec de `check` ou `check:site`
arrête le script avant tout `rsync` : l'ancienne version reste en ligne et le
statut d'échec apparaît dans les réglages du back-office.

## Vérifications

```bash
npm run check      # types Astro
npm run check:api  # fusion /v1/site (sans réseau)
npm run check:site # liens et SEO du build
```

La CI (`.github/workflows/ci.yml`, job `site-checks`) exécute ces commandes
sans `SITE_API_URL`, donc sur le contenu de `site.json`. Le déploiement n'est
pas automatisé : le VPS reste la seule cible de publication.