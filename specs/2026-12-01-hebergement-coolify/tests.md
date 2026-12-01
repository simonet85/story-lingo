# Cahier de tests — Hébergement Hetzner + Coolify

> Document d'exécution de la tranche `2026-12-01-hebergement-coolify`. Il complète
> `validation.md`, qui liste des vérifications, par des **cas de test identifiés, rejouables et
> traçables** : prérequis, jeu de données, étapes, résultat attendu, preuve et statut.
> Il sert de preuve de recette avant la bascule DNS, de support au retour arrière et de
> référence pour la personne qui exécutera la recette sans connaître le contexte.

## 1. Objet et périmètre

Couvert :

- la parité du contrat `/v1` après conteneurisation et changement de base ;
- l'authentification native (JWT HS256), la synchronisation et les entitlements ;
- les paiements MoneyFusion et RevenueCat, inchangés mais désormais derrière Cloudflare ;
- le back-office, l'import de packs et le déclenchement de la vitrine ;
- l'endpoint `/v1/docs` et le build de la vitrine depuis l'API ;
- l'infrastructure (TLS, cache, redémarrage, volume, journaux) ;
- les sauvegardes et une restauration complète ;
- l'observabilité (Sentry, sonde, PostHog) ;
- la sécurité (secrets, dev auth, limitation de débit) ;
- le retour arrière et la non-régression de la CI.

Hors périmètre :

- tests unitaires et d'intégration : ils restent des prérequis bloquants via la CI (C12) ;
- charge au-delà de 50 utilisateurs simultanés, plan d'échelle et autoscaling ;
- builds iOS et publication sur les stores ;
- migration vers Laravel/PHP ou MySQL (tranche rejetée).

## 2. Références

| Document | Usage |
|---|---|
| `requirements.md` | Décisions D1–D10, exigences E1–E14, critères d'acceptation AC1–AC10 |
| `plan.md` | Phases P0–P4, variables d'environnement, chemins exacts |
| `validation.md` | Liste de vérifications unitaires, source des commandes de base |
| `server/README.md` | Variables `STORYLINGO_*`, contrat des endpoints, pièges connus |
| `docs/hebergement-coolify-vps.html` | Procédure d'installation Hetzner, Coolify, Cloudflare, Supabase, R2 |

## 3. Environnements

| Env | API | Admin | Vitrine | Base | Usage |
|---|---|---|---|---|---|
| `staging` | `https://api.staging.<domaine>` | `https://admin.staging.<domaine>` | `https://staging.<domaine>` | projet Supabase de test | tous les cas destructifs |
| `production` | `https://api.<domaine>` | `https://admin.<domaine>` | `https://<domaine>` | projet Supabase Pro | uniquement les cas non destructifs |

Variables utilisées dans toutes les commandes :

```bash
export API=https://api.staging.<domaine>
export ADMIN=https://admin.staging.<domaine>
export SITE=https://staging.<domaine>
export BOOK=sleepy-hollow-a2
export TOKEN=<jwt d'un compte QA>
```

Outils requis sur le poste d'exécution : `bash`, `curl`, `jq`, `psql` (connexion directe
Supabase), `restic`, `docker`, `flutter` 3.50.1, `.venv-server` pour les scripts serveur.

Accès requis : un compte lecteur QA, un compte admin du back-office, un utilisateur Cloudflare
Access de test, un accès lecture au projet Supabase de test et au bucket R2.

## 4. Jeu de données

| Donnée | Valeur | Création |
|---|---|---|
| Livre public | `sleepy-hollow-a2` (3 chapitres, audio `chapter-01.mp3`) | `server/scripts/publish_pack.py assets/content/sleepy-hollow-a2 --free` |
| Livres starters | `speckled-band-b1`, `frankenstein-b2` | même commande, `--free` |
| Compte lecteur | `qa.reader@storylingo.test` | `POST /v1/auth/register` |
| Compte admin | premier compte back-office | `/admin/register` avec `STORYLINGO_ADMIN_SETUP_TOKEN` |
| Paiement mobile money | Wave, `0767647896`, 3500 XOF | `server/scripts/check_moneyfusion.py` |
| Pack lourd (import) | ZIP de 150 Mo | voir commande ci-dessous |
| Doc Markdown | `guide/doc-qa.md` | édition depuis `/admin/docs` |

```bash
# Pack de 150 Mo pour TC-04-05 et TC-04-06
mkdir -p /tmp/pack-150 && head -c 157286400 /dev/urandom > /tmp/pack-150/blob.bin
(cd /tmp/pack-150 && zip -q -r /tmp/pack-150.zip .)
```

> L'identifiant réel du livre est `sleepy-hollow-a2`. Les documents de spec emploient
> `sleepy-hollow` par raccourci ; toutes les commandes de ce cahier utilisent l'identifiant réel.

## 5. Conventions

- **Identifiant** : `TC-<campagne>-<numéro>`, par exemple `TC-01-05`.
- **Priorité** : `P0` bloque la mise en service, `P1` dégrade un parcours, `P2` cosmétique ou
  documentation.
- **Statut** : `OK`, `KO`, `BLOQUÉ` (dépendance indisponible), `NON EXÉCUTÉ`.
- **Preuve** : fichier nommé `<id>-<objet>.<ext>` (capture, sortie de commande, export JSON),
  rangé dans un dossier par campagne et daté.
- **Marqueur `P2` en fin de titre** : le cas ne peut pas être exécuté avant l'implémentation P2
  de `plan.md` (`GET /v1/docs`, hook de déploiement). Tant que le code n'est pas livré, le
  statut attendu est `BLOQUÉ`.

## 6. Traçabilité

### Exigences vers cas de test

| Exigence | Cas |
|---|---|
| E1 conteneur non-root, healthcheck, redémarrage | TC-06-01, TC-06-05, TC-09-05 |
| E2 volume `/data` persistant | TC-06-06, TC-07-02, TC-07-04 |
| E3 schéma appliqué, DDL hors pooler | TC-06-09 |
| E4 deploy hook et statut de reconstruction | TC-04-09, TC-05-06 `P2` |
| E5 `GET /v1/docs` | TC-05-01, TC-05-02, TC-05-03 `P2` |
| E6 `SITE_DOCS_SOURCE` api/repo | TC-05-04, TC-05-05, TC-05-06 `P2` |
| E7 TLS Full strict, `admin.` DNS-only, Access | TC-06-02, TC-04-01, TC-06-04 |
| E8 règles de cache | TC-06-03, TC-01-09 |
| E9 rate limit Traefik | TC-04-03, TC-09-04 |
| E10 Sentry et sonde | TC-08-01, TC-08-02, TC-08-03 |
| E11 PostHog derrière le sink | TC-08-04, TC-08-05, TC-08-06 |
| E12 sauvegardes et restauration | TC-07-01 à TC-07-05 |
| E13 `STORYLINGO_DEV_AUTH` absent | TC-02-06, TC-09-01 |
| E14 contrat `/v1` identique | TC-01-01 à TC-01-08, TC-03-01 à TC-03-06 |

### Critères d'acceptation vers cas de test

| Critère | Cas |
|---|---|
| AC1 santé derrière Cloudflare | TC-00-01, TC-06-01 |
| AC2 catalogue identique et 304 | TC-01-07, TC-01-08 |
| AC3 audio 206 et `Content-Range` | TC-01-05, TC-01-06 |
| AC4 docs éditées publiées | TC-05-01, TC-05-03, TC-05-04 `P2` |
| AC5 reconstruction sans SSH | TC-04-09, TC-05-06 `P2` |
| AC6 admin inaccessible et 429 | TC-04-01, TC-04-03 |
| AC7 import 150 Mo et refus via `api.` | TC-04-05, TC-04-06 |
| AC8 sauvegarde et restauration vérifiées | TC-07-01, TC-07-03, TC-07-04 |
| AC9 CI verte | TC-12-01 à TC-12-04 |
| AC10 aucun secret versionné | TC-09-02, TC-09-03 |

## 7. Campagnes

### C0 — Fumée (à passer en premier, 20 min)

**TC-00-01 · Santé de l'API** · `P0` · E1 / AC1
- Étapes : `curl -sI $API/v1/health` ; répéter deux fois à 30 s d'intervalle.
- Attendu : `200` sur les deux appels, en-tête `cf-ray` présent.
- Preuve : `00-01-health.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-00-02 · Catalogue servi** · `P0` · E14
- Étapes : `curl -s $API/v1/catalogue | jq '.books | length'`.
- Attendu : nombre de livres attendu, JSON parsable, aucun champ `null` inattendu.
- Preuve : `00-02-catalogue.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-00-03 · Téléchargement audio** · `P0` · AC3
- Étapes : `curl -sI -H 'Range: bytes=0-99' $API/v1/books/$BOOK/audio/chapter-01.mp3`.
- Attendu : `206`, `Content-Range: bytes 0-99/<taille>`, `Accept-Ranges: bytes`.
- Preuve : `00-03-audio.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-00-04 · Back-office joignable** · `P0` · E7
- Étapes : ouvrir `$ADMIN/admin` dans un navigateur avec une session Cloudflare Access valide.
- Attendu : écran de connexion du back-office (pas de `502`, pas de boucle de redirection).
- Preuve : capture `00-04-admin.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C1 — Contrat API (E14, AC2, AC3)

**TC-01-01 · Manifeste d'un livre** · `P0` · E14
- Étapes : `curl -s $API/v1/books/$BOOK | jq '{id, chapters: (.chapters|length), manifestUrl}'`.
- Attendu : `id` égal à `$BOOK`, 3 chapitres, `manifestUrl` absolu si `STORYLINGO_PUBLIC_BASE_URL` est défini.
- Preuve : `01-01-manifest.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-02 · Descripteur de téléchargement** · `P0` · E14
- Étapes : `curl -s $API/v1/books/$BOOK/download` puis comparer les hash avec le volume `/data/packs`.
- Attendu : liste exhaustive des fichiers, hash identiques, `totalBytes` cohérent.
- Preuve : `01-02-download.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-03 · Fichier de pack et traversée de chemin** · `P1` · sécurité
- Étapes : `curl -s $API/v1/books/$BOOK/files/chapters/chapter-01.json`, puis
  `curl -s -o /dev/null -w '%{http_code}' "$API/v1/books/$BOOK/files/../../etc/passwd"`.
- Attendu : premier appel `200` et JSON valide ; second appel `400` ou `404`, jamais de contenu hors du pack.
- Preuve : `01-03-files.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-04 · Chapitre et vocabulaire** · `P0` · E14
- Étapes : `curl -s $API/v1/books/$BOOK/chapters/chapter-01 | jq 'keys'`.
- Attendu : `paragraphs` et `vocabulary` présents, `segments[].vocabId` cohérent avec le vocabulaire.
- Preuve : `01-04-chapter.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-05 · Audio par plages** · `P0` · AC3
- Étapes : deux requêtes `Range: bytes=0-99` puis `bytes=1000-1999`.
- Attendu : `206` sur les deux, `Content-Range` correct, octets reçus conformes à la plage.
- Preuve : `01-05-range.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-06 · Audio hors plage** · `P1` · E14
- Étapes : `curl -sI -H "Range: bytes=<taille>-" $API/v1/books/$BOOK/audio/chapter-01.mp3`.
- Attendu : `416` avec `Content-Range: bytes */<taille>`.
- Preuve : `01-06-range-416.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-07 · ETag et 304 sur le catalogue** · `P0` · AC2
- Étapes : `curl -sI $API/v1/catalogue`, relever l'ETag, rejouer avec `If-None-Match`.
- Attendu : `304` sans corps, ETag stable entre deux appels sans modification.
- Preuve : `01-07-etag.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-08 · Erreurs et CORS** · `P1` · E14
- Étapes : `curl -s $API/v1/books/inconnu` ; `curl -sI -H 'Origin: http://localhost:3000' $API/v1/health` ;
  `curl -sI -H 'Origin: https://evil.example' $API/v1/health`.
- Attendu : `404` avec `detail` en français ; origine `localhost` autorisée ; origine tierce sans
  `access-control-allow-origin`.
- Preuve : `01-08-errors-cors.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-01-09 · Média et cache** · `P1` · E8
- Étapes : `curl -sI $API/media/<fichier>` ; deux appels espacés de 5 s.
- Attendu : `200`, `image/*`, `Cache-Control: public, max-age=86400` ; `cf-cache-status: HIT` au second appel.
- Preuve : `01-09-media.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C2 — Comptes et synchronisation (E13)

**TC-02-01 · Inscription** · `P0` · D3
- Étapes : `POST /v1/auth/register` avec `{"email","password"}`.
- Attendu : `201`, JWT avec `aud`/`iss` = `storylingo`, `expiresIn` de 30 jours.
- Preuve : `02-01-register.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-02 · Connexion d'un compte migré** · `P0` · D3
- Étapes : `POST /v1/auth/login` avec un compte réellement migré depuis l'ancienne base.
- Attendu : `200` ; le mot de passe scrypt d'origine reste valide (aucune réinitialisation).
- Preuve : `02-02-login.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-03 · Échec de connexion** · `P1` · E14
- Étapes : `POST /v1/auth/login` avec un mot de passe faux.
- Attendu : `401` et message en français, sans révéler si l'e-mail existe.
- Preuve : `02-03-login-fail.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-04 · Identité courante** · `P1` · E14
- Étapes : `curl -s -H "Authorization: Bearer $TOKEN" $API/v1/auth/me`.
- Attendu : `userId` et `mode` attendus, aucune donnée sensible supplémentaire.
- Preuve : `02-04-me.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-05 · Jetons émis avant migration** · `P0` · D3
- Étapes : rejouer un JWT généré sur l'ancien serveur (même `STORYLINGO_AUTH_SECRET`) sur `/v1/auth/me`.
- Attendu : `200` ; aucun utilisateur n'est forcé de se reconnecter.
- Preuve : `02-05-legacy-token.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-06 · Dev auth désactivée** · `P0` · E13
- Étapes : `curl -s -o /dev/null -w '%{http_code}' -X POST $API/v1/auth/dev/login -H 'Content-Type: application/json' -d '{"email":"x@y.z"}'`.
- Attendu : `404`, quel que soit le corps envoyé.
- Preuve : `02-06-dev-auth.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-02-07 · Synchronisation LWW et reprise** · `P0` · E14
- Étapes : deux `POST /v1/sync/push` concurrents sur le même enregistrement, puis
  `GET /v1/sync/pull?since=<revision>`.
- Attendu : le plus grand `updatedAt` gagne, `serverRevision` avance, le pull ne renvoie que les
  enregistrements plus récents.
- Preuve : `02-07-sync.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C3 — Paiements (D10)

**TC-03-01 · Produits publics** · `P0` · E14
- Étapes : `curl -s $API/v1/payments/moneyfusion/products`.
- Attendu : mensuel 3500 et annuel 30000 XOF, aucun lien MoneyFusion exposé.
- Preuve : `03-01-products.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-03-02 · Création d'un paiement** · `P0` · D10
- Étapes : `.venv-server/Scripts/python.exe server/scripts/check_moneyfusion.py --base-url $API --phone 0767647896`.
- Attendu : `200`, `token` et `url` de checkout ; paiement enregistré en `pending`.
- Preuve : `03-02-create.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-03-03 · Paiement confirmé** · `P0` · D10
- Étapes : payer 3500 FCFA via Wave sur l'URL de TC-03-02, puis rejouer le script avec `--token <token>`.
- Attendu : statut distant `paid`, webhook `applied: true`, entitlement actif 30 jours.
- Preuve : `03-03-paid.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-03-04 · Idempotence du webhook** · `P0` · D10
- Étapes : rejouer `POST /v1/webhooks/moneyfusion` avec le même token deux fois.
- Attendu : le second appel renvoie `applied: false` et la date d'expiration ne bouge pas.
- Preuve : `03-04-idempotent.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-03-05 · Paiement refusé et retour checkout** · `P2` · D10
- Étapes : webhook avec un statut refusé ; puis `GET /v1/payments/moneyfusion/return`.
- Attendu : aucun entitlement accordé ; page HTML statique en français.
- Preuve : `03-05-refused.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-03-06 · RevenueCat** · `P1` · D10
- Étapes : `POST /v1/webhooks/revenuecat` signé, puis `GET /v1/entitlements`.
- Attendu : `source: revenuecat`, expiration cohérente ; signature invalide rejetée.
- Preuve : `03-06-revenuecat.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C4 — Back-office (E4, E7, E9, AC6, AC7)

**TC-04-01 · Accès Cloudflare Access** · `P0` · E7 / AC6
- Étapes : `curl -sI $ADMIN/admin` sans cookie Access, puis avec une session valide.
- Attendu : `302`/`403` sans session ; page de connexion avec session.
- Preuve : `04-01-access.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-02 · Inscription du premier administrateur** · `P0` · E7
- Étapes : `/admin/register` avec le jeton de setup, puis seconde tentative sans jeton.
- Attendu : premier compte créé, inscription ensuite fermée.
- Preuve : `04-02-setup.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-03 · Limitation de débit** · `P0` · E9 / AC6
- Étapes : 11 requêtes `POST /admin/login` en moins de 60 s.
- Attendu : `429` à partir de la 11e, message lisible, aucun verrouillage permanent du compte.
- Preuve : `04-03-ratelimit.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-04 · CSRF** · `P1` · sécurité
- Étapes : soumettre un formulaire d'édition sans jeton CSRF, puis avec.
- Attendu : `400` sans jeton, succès avec.
- Preuve : `04-04-csrf.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-05 · Import d'un pack de 150 Mo via `admin.`** · `P0` · AC7
- Étapes : uploader `/tmp/pack-150.zip` depuis `/admin/import` sur `$ADMIN`.
- Attendu : succès, livre visible dans le catalogue après import.
- Preuve : `04-05-import-admin.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-06 · Import via `api.` refusé par Cloudflare** · `P1` · AC7
- Étapes : même envoi vers `$API/admin/import` avec une session valide.
- Attendu : refus `413` émis par Cloudflare (limite 100 Mo), documenté comme comportement connu.
- Preuve : `04-06-import-api.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-07 · Édition d'un livre** · `P1` · E14
- Étapes : modifier les métadonnées depuis `/admin/books/{id}/edit`, puis relire le catalogue.
- Attendu : valeur enregistrée, `updated_at` mis à jour, catalogue cohérent après cache.
- Preuve : `04-07-edit.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-08 · Médiathèque** · `P1` · E2
- Étapes : uploader un JPEG, un PNG et un WebP depuis `/admin/media`.
- Attendu : miniature générée, entrée persistée dans le volume, fichier servi par `/media/...`,
  type non supporté rejeté.
- Preuve : `04-08-media.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-04-09 · Reconstruction de la vitrine** · `P0` · E4 / AC5 `P2`
- Étapes : cliquer « Reconstruire la vitrine » depuis Site → Réglages ; consulter le statut.
- Attendu : statut `requested` puis `ok`, déploiement visible chez l'hébergeur, aucune erreur
  `502` ; sans hook configuré, le fichier de déclenchement est écrit en repli.
- Preuve : `04-09-rebuild.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C5 — Docs et vitrine (E5, E6, AC4, AC5)

**TC-05-01 · Endpoint docs** · `P0` · E5 / AC4 `P2`
- Étapes : `curl -s $API/v1/docs | jq '{sections: [.docs[].section] | unique, count: (.docs|length)}'`.
- Attendu : uniquement `guide` et `tech`, corps Markdown, `generatedAt` ISO, `ETag` présent.
- Preuve : `05-01-docs.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-02 · Validation d'entrée sur les docs** · `P1` · E5 `P2`
- Étapes : vérifier qu'aucun document n'a de slug hors `^[a-z0-9][a-z0-9-]{0,79}$`, ni de corps > 1 Mo.
- Attendu : les documents invalides sont absents ou rejetés, jamais servis avec un chemin hors `docs/`.
- Preuve : `05-02-docs-validate.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-03 · Doc éditée puis publiée** · `P0` · AC4 `P2`
- Étapes : éditer `guide/doc-qa.md` dans `/admin/docs`, attendre l'invalidation (60 s max),
  reconstruire la vitrine, ouvrir `$SITE/docs/guide/doc-qa`.
- Attendu : texte édité visible, `updatedAt` cohérent.
- Preuve : `05-03-doc-edit.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-04 · Build depuis l'API** · `P0` · E6 `P2`
- Étapes : `SITE_DOCS_SOURCE=api SITE_API_URL=$API npm run build` dans `site/`.
- Attendu : `.docs-cache/` peuplé, docs présentes dans `dist/docs/`, build sans avertissement bloquant.
- Preuve : `05-04-build-api.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-05 · Build depuis le dépôt (CI)** · `P1` · E6
- Étapes : `SITE_DOCS_SOURCE=repo npm run build` sans accès réseau à l'API.
- Attendu : build vert, docs du checkout utilisées.
- Preuve : `05-05-build-repo.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-06 · Doc archivée** · `P1` · AC4 `P2`
- Étapes : retirer `guide/doc-qa.md` du back-office, reconstruire.
- Attendu : page absente du site et du sitemap, aucun lien mort.
- Preuve : `05-06-doc-removed.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-07 · Export de la vitrine** · `P1` · E14
- Étapes : `curl -s $API/v1/site`, publier puis dépublier une page depuis `/admin/site`.
- Attendu : seules les pages publiées sont présentes, le bloc vedette suit le réglage.
- Preuve : `05-07-site.json` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-05-08 · Contrôles du site** · `P1` · CI
- Étapes : `npm run check:api` puis `npm run check:site` après build.
- Attendu : zéro lien cassé, sitemap sans brouillon, pages légales présentes.
- Preuve : `05-08-check-site.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C6 — Infrastructure et réseau (E1, E2, E3, E7, E8)

**TC-06-01 · TLS et redirection** · `P0` · E7 / AC1
- Étapes : `curl -sI http://api.<domaine>/v1/health` puis `https://`.
- Attendu : redirection `301/308` vers HTTPS, puis `200` avec certificat valide.
- Preuve : `06-01-tls.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-02 · Full (strict)** · `P0` · E7
- Étapes : vérifier le mode SSL/TLS Cloudflare et l'absence d'erreur `526` dans les deux sens.
- Attendu : certificat d'origine accepté, aucune erreur de poignée de main.
- Preuve : `06-02-full-strict.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-03 · Règles de cache** · `P1` · E8
- Étapes : `curl -sI $API/v1/catalogue` et `$API/admin` ; comparer `cf-cache-status`.
- Attendu : `DYNAMIC`/`BYPASS` sur `/v1/*` et `/admin/*` ; `HIT` sur un média après deux appels.
- Preuve : `06-03-cache.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-04 · Proxy et DNS-only** · `P0` · E7
- Étapes : comparer les en-têtes de `$API` et `$ADMIN` (présence de `cf-ray`).
- Attendu : `cf-ray` sur `api.`, absent sur `admin.` (DNS-only).
- Preuve : `06-04-proxy.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-05 · Redémarrage automatique** · `P0` · E1
- Étapes : arrêter le conteneur depuis le VPS, chronométrer la reprise.
- Attendu : relance automatique en moins de 60 s, healthcheck vert, aucune intervention manuelle.
- Preuve : `06-05-restart.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-06 · Persistance du volume** · `P0` · E2
- Étapes : noter trois empreintes (pack, média, doc), redéployer, comparer.
- Attendu : fichiers identiques, aucun 500 à l'écriture après redéploiement.
- Preuve : `06-06-volume.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-07 · Journaux sans donnée personnelle** · `P1` · RGPD
- Étapes : provoquer une connexion et un téléchargement, relire les journaux Coolify.
- Attendu : aucune adresse e-mail, aucun numéro de téléphone, aucun texte de lecture.
- Preuve : `06-07-logs.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-08 · En-têtes de sécurité** · `P2` · NFR
- Étapes : `curl -sI` sur l'API et la vitrine.
- Attendu : `X-Content-Type-Options: nosniff`, `Referrer-Policy`, HSTS sur le domaine public.
- Preuve : `06-08-headers.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-06-09 · Schéma appliqué hors pooler** · `P0` · E3
- Étapes : exécuter le passage de schéma par la connexion directe, puis démarrer l'API sur le pooler.
- Attendu : schéma à jour avant redéploiement, aucune erreur de DDL sur le pooler au démarrage.
- Preuve : `06-09-schema.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C7 — Sauvegardes et restauration (E12, AC8)

**TC-07-01 · Dump de base** · `P0` · AC8
- Étapes : vérifier la sauvegarde nightly du projet Supabase (date et taille).
- Attendu : sauvegarde de la veille présente et exploitable.
- Preuve : `07-01-backup-db.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-07-02 · Archive du volume** · `P0` · E12
- Étapes : `restic snapshots --tag volume` sur le dépôt R2.
- Attendu : snapshot daté de la veille, taille cohérente avec packs, médias et docs.
- Preuve : `07-02-restic.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-07-03 · Restauration de la base** · `P0` · AC8
- Étapes : restaurer le dump dans le projet Supabase de test, démarrer une API de staging.
- Attendu : `/v1/catalogue` répond, un compte existant peut se connecter.
- Preuve : `07-03-restore-db.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-07-04 · Restauration du volume** · `P0` · AC8
- Étapes : `restic restore` vers un volume de staging, démarrer l'API.
- Attendu : audio en `206`, médias en `200`, docs présentes.
- Preuve : `07-04-restore-volume.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-07-05 · Cohérence et rétention** · `P1` · E12
- Étapes : comparer les dates du dump et du snapshot ; vérifier `restic forget --keep-daily 14 --keep-weekly 8`.
- Attendu : paire base + volume du même jour, rétention effective, durée de restauration < 30 min.
- Preuve : `07-05-retention.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C8 — Observabilité et analytics (E10, E11)

**TC-08-01 · Sentry côté API** · `P1` · E10
- Étapes : forcer une exception sur staging, consulter l'événement.
- Attendu : événement reçu avec release ; en-têtes `authorization`, `cookie` et `x-forwarded-for` absents.
- Preuve : `08-01-sentry-api.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-08-02 · Sentry côté application** · `P1` · E10
- Étapes : provoquer un crash de test sur une build instrumentée.
- Attendu : événement avec version et commit, aucune donnée personnelle.
- Preuve : `08-02-sentry-app.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-08-03 · Sonde de disponibilité** · `P0` · E10
- Étapes : arrêter le conteneur, attendre l'alerte, redémarrer.
- Attendu : alerte reçue en moins de 3 min, puis retour à la normale signalé.
- Preuve : `08-03-uptime.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-08-04 · PostHog opt-out** · `P1` · E11
- Étapes : refuser le consentement dans l'app, naviguer 5 min, inspecter le trafic réseau.
- Attendu : aucun appel vers PostHog.
- Preuve : `08-04-posthog-off.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-08-05 · PostHog opt-in** · `P1` · E11
- Étapes : accepter le consentement, ouvrir un chapitre, terminer une session.
- Attendu : `app_opened` et `chapter_started` reçus, noms d'événements inchangés, propriétés primitives.
- Preuve : `08-05-posthog-on.png` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-08-06 · Absence de données personnelles** · `P0` · RGPD
- Étapes : rechercher un e-mail, un numéro et un extrait de texte dans PostHog et Sentry.
- Attendu : aucune occurrence.
- Preuve : `08-06-no-pii.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C9 — Sécurité (E13, AC10)

**TC-09-01 · Variables sensibles absentes** · `P0` · E13
- Étapes : inspecter l'environnement du conteneur en production.
- Attendu : `STORYLINGO_DEV_AUTH` absent ; `MIXPANEL_TOKEN` absent si PostHog est actif.
- Preuve : `09-01-env.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-09-02 · Aucun secret versionné** · `P0` · AC10
- Étapes : `git grep -n -i -E "STORYLINGO_AUTH_SECRET=|api\.env|\.jks|moneyfusion_v1_"`.
- Attendu : aucune correspondance hors exemples et documentation.
- Preuve : `09-02-git-secrets.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-09-03 · Secrets hors des logs et des builds** · `P0` · AC10
- Étapes : consulter les logs Coolify et les variables de build de la vitrine.
- Attendu : seuls des noms de variables apparaissent, jamais leur valeur.
- Preuve : `09-03-logs-secrets.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-09-04 · Limitation de débit de l'API** · `P1` · E9
- Étapes : rafale de 100 requêtes sur `/v1/health` en 10 s.
- Attendu : `429` au-delà du seuil Traefik (30 req/s, burst 60), service rétabli ensuite.
- Preuve : `09-04-api-ratelimit.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-09-05 · Port du conteneur non exposé** · `P1` · E1
- Étapes : depuis le VPS, tenter `curl http://<ip-vps>:8000/v1/health` ; vérifier `docker ps`.
- Attendu : connexion refusée sur le port 8000 ; seul Traefik joint le conteneur.
- Preuve : `09-05-ports.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-09-06 · Accès direct au back-office contourné** · `P1` · E7
- Étapes : appeler `/admin` par l'IP du VPS en HTTP et en HTTPS avec `Host: admin.<domaine>`.
- Attendu : pas d'accès sans session Cloudflare ni session applicative.
- Preuve : `09-06-bypass.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C10 — Performance

**TC-10-01 · Latence vers Supabase** · `P2` · NFR
- Étapes : exécuter trois `SELECT 1` depuis le conteneur vers le pooler, relever la médiane.
- Attendu : médiane < 30 ms.
- Preuve : `10-01-latency.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-10-02 · Temps de réponse du catalogue** · `P1` · NFR
- Étapes : `curl -w '%{time_starttransfer}' -o /dev/null -s $API/v1/catalogue`, cinq mesures.
- Attendu : premier octet < 300 ms, stable ; `Cache-Control` conforme.
- Preuve : `10-02-catalogue-time.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-10-03 · Débit audio** · `P2` · AC3
- Étapes : lire un chapitre en entier depuis l'app, observer les requêtes 206.
- Attendu : aucune coupure, pas de requête `200` complète là où un `206` suffit.
- Preuve : `10-03-audio.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C11 — Retour arrière

**TC-11-01 · TTL et bascule DNS** · `P0` · plan P4
- Étapes : vérifier le TTL (300 s) avant bascule, puis simuler un retour vers l'ancienne IP.
- Attendu : propagation effective en moins de 5 min.
- Preuve : `11-01-dns.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-11-02 · Service après retour** · `P0` · plan P4
- Étapes : après retour DNS, rejouer TC-00-01 à TC-00-03.
- Attendu : catalogue identique, audio en 206, comptes inchangés.
- Preuve : `11-02-rollback.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-11-03 · Client sans mise à jour** · `P0` · E14
- Étapes : ouvrir une build installée avant la migration, avec son `API_BASE_URL` d'origine.
- Attendu : connexion, téléchargement et lecture fonctionnent sans nouvelle version.
- Preuve : `11-03-client.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

### C12 — Non-régression (AC9)

**TC-12-01 · Analyse statique** · `P0` · AC9
- Étapes : `flutter analyze`.
- Attendu : 0 issue.
- Preuve : `12-01-analyze.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-12-02 · Tests de l'application** · `P0` · AC9
- Étapes : `flutter test`.
- Attendu : tous les fichiers de `test/` verts.
- Preuve : `12-02-flutter-test.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-12-03 · Tests serveur et contenu** · `P0` · AC9
- Étapes : `.venv-server/Scripts/python.exe -m pytest server/tests tools/content/tests -q`.
- Attendu : 0 échec.
- Preuve : `12-03-pytest.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-12-04 · Chaîne de la vitrine** · `P0` · AC9
- Étapes : `npm ci`, `npm run check`, `npm run check:api`, `npm run build`, `npm run check:site`.
- Attendu : cinq étapes vertes, aucune régression de contenu.
- Preuve : `12-04-site-checks.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

**TC-12-05 · Parcours réel sur appareil** · `P0` · AC9
- Étapes : onboarding, lecture, audio, dictionnaire, révision, synchronisation, paywall.
- Attendu : parcours complet sans blocage ni erreur visible.
- Preuve : `12-05-journey.txt` — Résultat : `OK` / `KO` / `BLOQUÉ`

## 8. Critères d'entrée et de sortie

Entrée (avant d'exécuter) :

- staging déployé avec les mêmes variables que la production, hors identifiants de paiement ;
- jeu de données de la section 4 en place ;
- CI verte sur le commit déployé ;
- accès Cloudflare Access, admin et Supabase disponibles.

Sortie (avant bascule DNS) :

- tous les cas `P0` en `OK` sur staging, puis rejoués en production pour les cas non destructifs ;
- aucun `KO` ouvert sur les exigences E1 à E14 ;
- restauration complète exécutée et datée ;
- écarts de la section 12 traités ou acceptés explicitement.

## 9. Journal d'exécution

| Campagne | Environnement | Date | Exécutant | OK | KO | Bloqués | Anomalies |
|---|---|---|---|---|---|---|---|
| C0 Fumée | staging | | | | | | |
| C1 Contrat API | staging | | | | | | |
| C2 Comptes et sync | staging | | | | | | |
| C3 Paiements | staging | | | | | | |
| C4 Back-office | staging | | | | | | |
| C5 Docs et vitrine | staging | | | | | | |
| C6 Infrastructure | staging | | | | | | |
| C7 Sauvegardes | staging | | | | | | |
| C8 Observabilité | staging | | | | | | |
| C9 Sécurité | production | | | | | | |
| C10 Performance | production | | | | | | |
| C11 Retour arrière | staging | | | | | | |
| C12 Non-régression | local + CI | | | | | | |

## 10. Registre d'anomalies

| ID | Cas | Gravité | Description | Contournement | Correctif | Statut |
|---|---|---|---|---|---|---|
| AN-01 | | | | | | ouvert |

Gravité : `S1` service indisponible ou perte de données, `S2` parcours bloqué, `S3` dégradation,
`S4` cosmétique. Un `S1` ou un `S2` interdit la bascule DNS.

## 11. Sign-off

- [ ] Campagnes C0 à C12 exécutées sur staging, journal complété et daté.
- [ ] Cas `P0` de production rejoués après bascule (C0, C1, C6, C9).
- [ ] Restauration base + volume testée, durée consignée.
- [ ] Aucun secret versionné ni présent dans les logs.
- [ ] Écarts de la section 12 traités, acceptés ou documentés comme dette.
- [ ] Retour arrière répété au moins une fois sur staging.

## 12. Écarts constatés entre la spec et le code

Constats faits en préparant ce cahier, à trancher avant la recette :

| # | Constat | Impact sur la recette |
|---|---|---|
| 1 | L'identifiant réel du pack est `sleepy-hollow-a2` ; `requirements.md` emploie `sleepy-hollow` dans AC3 | Les commandes de ce cahier utilisent `$BOOK=sleepy-hollow-a2` |
| 2 | `POST /v1/payments/moneyfusion` répond `200` ; `validation.md` attend `201` | TC-03-02 attend `200` (contrat actuel du code) |
| 3 | `GET /v1/docs` et le deploy hook ne sont pas encore implémentés (plan P2) | Les cas marqués `P2` restent `BLOQUÉ` jusqu'à livraison |
| 4 | CORS n'autorise que `http://localhost` et `http://127.0.0.1` ; le domaine de la vitrine n'est pas requis (build serveur) | TC-01-08 vérifie ce comportement ; à revoir si un client web est déployé sur un domaine public |
| 5 | L'import de 200 Mo exige `admin.` en DNS-only ; Cloudflare refuse au-delà de 100 Mo | TC-04-06 documente le refus comme comportement attendu, pas comme anomalie |
