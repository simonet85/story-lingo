# Phase 21 — Comptes natifs email + mot de passe

## Contexte

L'app sait aujourd'hui s'authentifier de deux façons : via Supabase (email +
mot de passe, inscription et connexion déléguées au projet Supabase) ou,
quand Supabase n'est pas configuré, via `POST /v1/auth/dev/login` (email
seul, aucun mot de passe). Le mode dev délivre un jeton à quiconque connaît
une adresse : il ne permet ni inscription réelle ni reconnexion protégée.

Cette phase ajoute une authentification **native dans l'API Storylingo** :
l'utilisateur crée un compte avec email + mot de passe, puis se reconnecte
avec ces identifiants, sans dépendre de Supabase. Supabase reste disponible
en option et garde la priorité quand il est configuré.

## Décisions de cadrage

- **Un seul système d'identité par déploiement.** Si `SUPABASE_URL` et
  `SUPABASE_ANON_KEY` sont fournis, l'app garde le mode Supabase. Sinon
  elle bascule sur le mode natif ; le mode dev n'est plus proposé par
  l'app (les routes serveur `dev-*` restent pour les diagnostics et les
  tests curl).
- **Mots de passe stockés hachés**, jamais en clair ni réversibles :
  `hashlib.scrypt` (n=16384, r=8, p=1, sel aléatoire de 16 octets, dérivé
  de 32 octets), comparaison en temps constant.
- **Jeton Bearer JWT HS256** émis par l'API, audience et issuer dédiés
  (`storylingo` / `storylingo`), durée 30 jours, sans jeton de
  rafraîchissement. À expiration, l'utilisateur se reconnecte.
- **Secret de signature** : `STORYLINGO_AUTH_SECRET`. S'il est absent, un
  secret éphémère est généré au démarrage avec un avertissement : les
  comptes persistent, mais les sessions tombent au redémarrage.
- **Pas de vérification d'email** dans cette phase : l'inscription ouvre
  immédiatement la session. Aucun envoi d'email n'est introduit.
- **Hors périmètre** : réinitialisation de mot de passe, changement
  d'email, suppression de compte, limitation de débit, vérification
  d'email, 2FA.

## Exigences fonctionnelles

- **FR-21.1** — `POST /v1/auth/register` avec `{email, password}` crée un
  compte, normalise l'email (espaces retirés, minuscules) et renvoie 201
  avec `accessToken`, `tokenType`, `expiresIn`, `mode = "native"` et
  `user {id, email}`. Un email déjà utilisé renvoie 409.
- **FR-21.2** — `POST /v1/auth/login` avec `{email, password}` renvoie 200
  et le même format. Email inconnu et mot de passe faux renvoient le même
  401 « Email ou mot de passe incorrect. ».
- **FR-21.3** — Le jeton natif est accepté par toutes les routes protégées
  (`/v1/auth/me`, sync, entitlements, téléchargements payants) comme un
  jeton dev ou Supabase ; `/v1/auth/me` renvoie `mode = "native"`.
- **FR-21.4** — L'app utilise Supabase si configuré, sinon l'API native
  via `API_BASE_URL`. L'écran Compte et l'étape Compte de l'onboarding
  proposent email + mot de passe et basculent entre « Se connecter » et
  « Créer un compte ».
- **FR-21.5** — La session native est conservée dans le stockage sécurisé
  et restaurée au lancement tant qu'elle n'est pas expirée.
- **FR-21.6** — Un mot de passe fait 8 à 128 caractères ; un email
  respecte le format existant et 320 caractères maximum. Les erreurs ne
  renvoient jamais le hachage ni le mot de passe.
- **FR-21.7** — Les routes `dev-*` restent inchangées et protégées par
  `STORYLINGO_DEV_AUTH=1`.

## Exigences non fonctionnelles

- **NFR-21.1** — Aucun secret, mot de passe ni hachage dans les logs.
- **NFR-21.2** — Le hachage coûte environ 50–100 ms et ne peut pas être
  amplifié par des paramètres stockés hors bornes (paramètres fixes
  vérifiés à la lecture).
- **NFR-21.3** — Les tests serveur et Flutter restent hors réseau réel.
- **NFR-21.4** — Aucun changement de schéma destructif : `create_all`
  ajoute `user_accounts`, la base existante reste lisible.

## Critères de sortie

- `pytest server/tests` vert, dont les nouveaux tests natifs.
- `flutter test` vert, dont inscription, connexion et restauration native.
- `flutter analyze` et `dart format --set-exit-if-changed` verts.
- Parcours curl rejoué : inscription → `/me` → déconnexion logique
  (oubli du jeton) → reconnexion → `/me`, doublon 409, mauvais mot de
  passe 401.
- README, roadmap et tech-stack à jour.
