# Phase 21 Validation — Comptes natifs email + mot de passe

## Definition of Done

Voir `requirements.md` §Critères de sortie. Récapitulatif :

- `pytest server/tests` vert, dont les tests natifs (`test_passwords.py`,
  `test_native_auth.py`).
- `flutter test` vert, dont inscription, connexion et restauration native.
- `flutter analyze` et `dart format --set-exit-if-changed` verts.
- Parcours curl rejoué : inscription → `/me` → oubli du jeton →
  reconnexion → `/me`, doublon 409, mauvais mot de passe 401.
- README, roadmap et tech-stack à jour.

## Résultat de validation

### Environnement

- Flutter 3.50.1 / Dart 3.14, Windows 11.
- API locale FastAPI (`server.app.main:create_app`), SQLite temporaire
  (`%TEMP%/storylingo-ui-auth.db`), `STORYLINGO_AUTH_SECRET` défini.
- Émulateur Android `sdk gphone64 x86 64`, app debug compilée avec
  `--dart-define=API_BASE_URL=http://10.0.2.2:8000`.

### Commandes

| Commande | Résultat |
|---|---|
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed lib test` | 223 fichiers, 0 modifié |
| `flutter test` | 438 tests verts |
| `pytest server/tests tools/content/tests -q` | 232 tests verts |
| `validate_packs.py` | 6 packs valides |

### Tests serveur natifs

`test_passwords.py` : sel unique par hachage, vérification d'un bon mot de
passe, refus d'un mauvais mot de passe, refus des hachages malformés
(algorithme, paramètres, base64, tailles).

`test_native_auth.py` : inscription 201 et forme de réponse (aucun mot de
passe ni hachage renvoyé), hachage `scrypt$` stocké en base, normalisation
et doublon insensible à la casse (409), connexion puis `sync/pull` 200,
401 identique pour mot de passe faux et email inconnu, validation 422
(email, mot de passe < 8), persistance à travers un redémarrage de l'API,
jeton expiré ou signé avec un autre secret 401, `dev/login` 404 sans
`STORYLINGO_DEV_AUTH`.

### Parcours curl (base temporaire, `127.0.0.1:8002`)

| Requête | Attendu | Obtenu |
|---|---|---|
| `POST /v1/auth/register` email avec espaces et majuscules | 201, email normalisé, `mode=native` | 201 |
| `GET /v1/auth/me` avec le jeton | 200, `mode=native` | 200 |
| `POST /v1/auth/register` même email | 409 | 409 |
| `POST /v1/auth/login` mauvais mot de passe | 401 | 401 |
| `POST /v1/auth/dev/login` sans flag | 404 | 404 |
| Redémarrage API (même secret) puis `POST /v1/auth/login` | 200 | 200 |
| `GET /v1/auth/me` après reconnexion | 200, `mode=native` | 200 |
| `POST /v1/auth/register` mot de passe de 3 caractères | 422 | 422 |

### Validation sur émulateur

1. **Création de compte** — écran Compte, « Créer un compte »,
   `reader@example.com` / `correcthorse` : réglages affichant l'email,
   « Compte Storylingo », dernière synchronisation et bandeau « Compte
   créé. Synchronisation en cours. ».
2. **Déconnexion** — « Se déconnecter » puis confirmation : retour à la
   carte Compte avec « Se connecter », bandeau « Déconnecté. Données
   locales conservées. ».
3. **Reconnexion** — mêmes identifiants via « Se connecter » : réglages
   affichant de nouveau « Compte Storylingo », synchronisation à 12:24 et
   bandeau « Connexion réussie. Synchronisation en cours. ».

Contrôle base : une seule ligne `user_accounts` (`usr_…`,
`reader@example.com`, créée à 12:17), hachage `scrypt$…` de 86
caractères ; la connexion de 12:24 n'a créé aucun doublon.

### Validation sur appareil réel

Samsung SM-A526B (Android 14, 1080×2400), API locale exposée par
`adb reverse tcp:8000 tcp:8000` et APK debug compilé avec
`--dart-define=API_BASE_URL=http://127.0.0.1:8000`.

L'app déjà installée sur le téléphone est signée « Storylingo Upload »
(`android/key.properties`) : l'APK debug a été re-signé avec cette même
clé (zipalign + `apksigner`) pour installer par-dessus sans perdre les
données locales. Le build restant debug, le HTTP cleartext est autorisé.

1. **Création de compte** — réglages (« Compte Storylingo »),
   `phone@example.com` / `phonehorse9`, bascule « Créer un compte » :
   réglages affichant l'email et la synchronisation de 13:12.
2. **Déconnexion** — confirmation « Se déconnecter ? », retour à la carte
   Compte.
3. **Reconnexion** — mêmes identifiants : « Compte Storylingo »,
   synchronisation de 13:13.

Logs serveur correspondants :

```text
POST /v1/auth/register → 201
POST /v1/sync/push     → 200
GET  /v1/sync/pull?since=0 → 200
POST /v1/auth/login    → 200
POST /v1/sync/push     → 200
GET  /v1/sync/pull?since=1 → 200
```

Nettoyage : reverse USB retiré, serveur arrêté, base temporaire
supprimée. L'écran du téléphone s'est verrouillé avant la déconnexion de
nettoyage : la session de test reste affichée jusqu'à « Se déconnecter »
côté app ; le compte correspondant vivait dans la base temporaire et
n'existe plus.

### Hygiène

- Base temporaire et secret de test supprimés après validation ; serveur
  arrêté (port 8000 libéré).
- Aucun secret, mot de passe ni hachage dans les logs ou le dépôt.
- Ports 8080 et 9222 non utilisés ; série d'appareil absente du dépôt.

## Limites connues

- Pas de vérification d'email : l'inscription ouvre immédiatement la
  session.
- Pas de réinitialisation de mot de passe, de changement d'email ni de
  suppression de compte.
- Pas de limitation de débit sur `register` / `login`.
- Jeton de 30 jours sans rafraîchissement : à expiration, reconnexion
  requise.
- Sans `STORYLINGO_AUTH_SECRET`, le secret est éphémère : les comptes
  persistent, les sessions tombent au redémarrage.
- Parcours UI validé en debug sur HTTP cleartext (émulateur et appareil
  réel via `adb reverse`) ; non rejoué en release HTTPS.
