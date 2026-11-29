# Plan — Phase 21

## Tranche 1 — Serveur : comptes et jetons natifs

- `server/app/models.py` : `UserAccount` (`user_accounts`) —
  `id` (`usr_` + uuid4), `email` unique indexé, `password_hash` TEXT,
  `created_at`.
- `server/app/passwords.py` : `hash_password`, `verify_password`,
  `DUMMY_HASH` ; scrypt à paramètres fixes, encodage
  `scrypt$n$r$p$sel$dérivé` en base64, comparaison
  `hmac.compare_digest`.
- `server/app/config.py` : `auth_secret` depuis
  `STORYLINGO_AUTH_SECRET`.
- `server/app/auth.py` :
  - constantes `AUTH_AUDIENCE` / `AUTH_ISSUER`, TTL 30 jours ;
  - `JwtVerifier` reçoit aussi le secret natif, émet et vérifie les
    jetons `mode = "native"` ;
  - dépendance de session locale pour éviter le cycle avec `routes.py` ;
  - `POST /v1/auth/register` (201/409/422) et `POST /v1/auth/login`
    (200/401/422), même forme de réponse que `dev/login`.
- `server/app/main.py` : secret natif = `STORYLINGO_AUTH_SECRET` ou
  secret éphémère avec avertissement ; transmis au vérificateur.
- Tests : `test_passwords.py`, `test_native_auth.py` (inscription,
  doublon insensible à la casse, connexion, mauvais mot de passe,
  persistance après redémarrage, hachage non réversible, jeton expiré,
  `/me`).

## Tranche 2 — App : mode natif

- `AuthMode.native` ; libellé « Compte Storylingo » ; `canRefresh` reste
  réservé à Supabase.
- `AuthApi` : `nativeSignUp` → `/v1/auth/register`, `nativeSignIn` →
  `/v1/auth/login` ; `devLogin` retiré du client (les routes serveur
  restent) ; `devEnabled` renommé `apiEnabled`.
- `AuthRepository` : Supabase si configuré, sinon natif ; l'inscription
  natif écrit la session immédiatement.
- `authModeProvider` : Supabase ou natif.
- `AccountScreen` : formulaire email + mot de passe avec bascule
  connexion/inscription pour les deux modes ; message de configuration
  si `API_BASE_URL` manque.
- `AccountStep` (onboarding) : formulaire pour natif et Supabase ; carte
  « connexion nécessaire » sinon ; mot de passe 8 caractères minimum.

## Tranche 3 — Tests app, documentation et validation

- Tests Flutter : handlers `/v1/auth/register` et `/v1/auth/login`,
  parcours connexion, restauration, inscription native, absence d'API.
- README : nouvelle section « Comptes natifs » (secret, curl,
  inscription/connexion, 30 jours, pas de vérification d'email) ;
  remplacer la mention « l'app utilise dev login » ; lien de spec.
- `specs/tech-stack.md` : auth native scrypt + JWT, Supabase optionnel.
- `specs/roadmap.md` : phase 21.
- `validation.md` : commandes, résultats, limites.
