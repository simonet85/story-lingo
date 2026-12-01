---
title: "Installer le serveur"
description: "Installer le serveur Storylingo en local : environnement Python, variables d'environnement, publication des packs et vérification des accès."
section: tech
order: 3
---

# Installer le serveur

Le serveur sert le catalogue, les chapitres, les audios et les
téléchargements protégés. Il est sans état côté contenu : les packs sont des
dossiers publiés sur disque, la base ne garde que livres, abonnements et
accès.

## Prérequis

- Python 3.12 ou plus récent.
- Les packs de contenu (`assets/content/`) ou un dossier de packs publiés.

## Environnement

```bash
python -m venv .venv-server
.venv-server/Scripts/python.exe -m pip install -r server/requirements.txt
```

Sous macOS ou Linux, remplacer `.venv-server/Scripts/python.exe` par
`.venv-server/bin/python`.

## Lancer en local

```bash
export STORYLINGO_DEV_AUTH=1
export STORYLINGO_CONTENT_DIR=server/data/packs
export STORYLINGO_PUBLIC_BASE_URL=http://10.0.2.2:8000
.venv-server/Scripts/python.exe -m uvicorn server.app.main:create_app \
  --factory --host 0.0.0.0 --port 8000
```

| Variable | Rôle |
|---|---|
| `STORYLINGO_CONTENT_DIR` | dossier des packs publiés |
| `STORYLINGO_PUBLIC_BASE_URL` | URL vue par le client, utilisée dans les manifestes |
| `STORYLINGO_DEV_AUTH` | active les routes `dev-*`, **jamais en production** |
| `STORYLINGO_DATABASE_URL` | base SQLAlchemy (SQLite par défaut) |

`STORYLINGO_PUBLIC_BASE_URL` doit correspondre à ce que le client appelle :
depuis l'émulateur Android, l'hôte est `10.0.2.2`. En production, c'est
l'URL HTTPS publique de l'API.

## Publier les packs

```bash
for pack in wizard-oz-a2 jekyll-hyde-b1 rue-morgue-b2; do
  .venv-server/Scripts/python.exe server/scripts/publish_pack.py \
    "assets/content/$pack" --paid
done
```

`--paid` réserve le pack à un abonnement actif ; `--free` le rend
accessible sans compte. Publier un pack recopie ses fichiers dans
`STORYLINGO_CONTENT_DIR` et enregistre ses métadonnées.

## Vérifier les accès

Avec `STORYLINGO_DEV_AUTH=1` :

```bash
TOKEN=$(curl -s -X POST http://127.0.0.1:8000/v1/auth/dev/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"demo@storylingo.local"}' \
  | .venv-server/Scripts/python.exe -c \
    "import json,sys; print(json.load(sys.stdin)['accessToken'])")

# livre payant sans abonnement : 403
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8000/v1/books/jekyll-hyde-b1/download
```

Sans abonnement actif, la réponse est `403`. Après un octroi `dev-grant`
(ou un webhook de paiement), la même requête renvoie le descripteur.

## Production

- Désactiver `STORYLINGO_DEV_AUTH` : les routes `dev-*` doivent répondre
  `404`.
- Servir l'API en **HTTPS** : une build release Android refuse le cleartext.
- Fournir `STORYLINGO_ADMIN_SETUP_TOKEN` (inscription du premier compte) et
  `STORYLINGO_ADMIN_SESSION_SECRET` pour le back-office interne, puis créer
  les comptes depuis `/admin/users`. Ne jamais exposer `/admin` publiquement.
- Les secrets (clé de paiement, jetons) restent dans l'environnement du
  serveur : aucun n'est livré avec l'application.