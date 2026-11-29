---
title: "API catalogue et téléchargements"
description: "Routes publiques et protégées du serveur Storylingo : catalogue ETag, manifeste, chapitres, audio et téléchargement vérifié."
section: tech
order: 2
---

# API catalogue et téléchargements

Le serveur expose un catalogue en lecture et des téléchargements protégés.
Les routes vivent sous `/v1` et renvoient du JSON, sauf l'audio.

## Routes publiques

| Méthode | Route | Rôle |
|---|---|---|
| `GET` | `/v1/health` | sonde de vie (`{"status":"ok"}`) |
| `GET` | `/v1/catalogue` | catalogue complet + `updatedAt` |
| `GET` | `/v1/books/{book_id}` | manifeste du livre (URLs absolues) |
| `GET` | `/v1/books/{book_id}/chapters/{chapter_id}` | chapitre segmenté |
| `GET` | `/v1/books/{book_id}/audio/{filename}` | fichier audio |

### Cache du catalogue

`/v1/catalogue` renvoie un `ETag` (SHA-256 du corps) et
`Cache-Control: public, max-age=60`. Un client peut envoyer
`If-None-Match` : si le catalogue n'a pas changé, le serveur répond `304`
sans corps. Le client n'a donc pas à comparer les livres un par un.

## Routes protégées

| Méthode | Route | Accès |
|---|---|---|
| `GET` | `/v1/books/{id}/download` | descripteur de téléchargement |
| `GET` | `/v1/books/{id}/files/{path}` | fichiers du pack |

Le descripteur liste chaque fichier avec sa taille (`sizeBytes`) et son
empreinte (`sha256`). Le client vérifie les deux pendant le transfert et
refuse un fichier incomplet.

### Accès

- Un livre gratuit se télécharge sans compte.
- Un livre payant exige un abonnement actif : sans accès, la réponse est
  `403`.
- Un jeton invalide ou absent sur une route protégée est refusé ; les
  erreurs ne révèlent pas le contenu du pack.

En développement, `STORYLINGO_DEV_AUTH=1` active des routes `dev-*`
(connexion et octroi d'accès) réservées aux vérifications locales ; elles
répondent `404` en production.

## Paiements et webhooks

L'activation d'un abonnement vient du **webhook** du fournisseur de
paiement, pas de la page de checkout. Le statut affiché côté client ne sert
qu'à l'interface : la source de vérité reste l'événement reçu par le
serveur.

## Erreurs

- `404` : livre, chapitre ou fichier inconnu.
- `403` : accès payant absent.
- `422`/`400` : identifiant ou paramètre invalide.

Le client traite ces codes comme des états explicites : il ne confond jamais
un pack absent avec un pack verrouillé.