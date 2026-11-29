---
title: "Construire l'application"
description: "Compiler Storylingo pour Android et pour le web, viser l'API locale ou distante et comprendre le mode hors-ligne par défaut."
section: tech
order: 4
---

# Construire l'application

L'application est un projet Flutter. Le serveur est optionnel : sans
`API_BASE_URL`, elle fonctionne en mode hors-ligne complet avec les trois
livres embarqués.

## Lancer en debug

```bash
flutter run --debug \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Le cleartext HTTP n'est autorisé qu'en debug
(`android/app/src/debug/AndroidManifest.xml`). Depuis un émulateur Android,
`10.0.2.2` désigne la machine hôte ; sur un appareil physique, utiliser
l'adresse IP du poste sur le réseau local.

## Build release Android

Une build release doit viser une API **HTTPS** :

```bash
flutter build appbundle --release \
  --dart-define=API_BASE_URL=https://api.example.com
```

Sans `API_BASE_URL`, la build reste hors-ligne : les starters embarqués et
les packs déjà téléchargés restent lisibles, aucun nouveau téléchargement
n'est possible.

La signature utilise `android/key.properties` et un keystore **hors du
dépôt** ; ces fichiers ne sont jamais versionnés.

## Build web

```bash
flutter build web --release
```

Le résultat est un site statique autonome. Il reprend les écrans de
consultation et de lecture ; les téléchargements natifs et le paiement
mobile money restent hors périmètre du web. Cette build n'est pas le site
vitrine : elle se déploie à part, sur son propre domaine.

## Options de compilation

| Défine | Effet |
|---|---|
| `API_BASE_URL` | active le catalogue serveur et les téléchargements |
| `MOBILE_MONEY_ENABLED` | active le paiement mobile money (Android, debug) |
| `MONEYFUSION_STATUS_BASE_URL` | statut de paiement contre un backend de test |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | authentification et synchronisation |
| `REVENUECAT_API_KEY` | abonnements via les stores |
| `MIXPANEL_TOKEN` | statistiques anonymes, toujours soumises au consentement |

Aucun de ces paramètres n'embarque de secret : les clés privées restent côté
serveur.

## Vérifier une build

```bash
flutter analyze
flutter test
```

L'analyse est stricte (`flutter_lints`), les tests couvrent les parcours
lecture, audio, vocabulaire, programme, compte et accès aux livres. Une
build sans test vert ne doit pas être publiée.