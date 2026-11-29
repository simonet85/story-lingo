# Plan — Phase 20

## Tranche 1 — Backend : genres et téléchargements protégés

- `server/app/models.py` : `Book.genres: Mapped[str]` (TEXT JSON, défaut
  `"[]"`).
- `server/app/db.py` : `ensure_schema(engine)` appelée par `create_app`
  après `create_all` ; si `books` existe sans `genres`, exécute
  `ALTER TABLE books ADD COLUMN genres VARCHAR(200) NOT NULL DEFAULT '[]'`
  (SQLite et PostgreSQL).
- `server/app/packs.py` :
  - `publish_pack` lit `manifest.genres` (liste optionnelle), la valide
    contre les ids d'intérêts (`mystery`, `adventure`, `gothic`, `fantasy`,
    `satire`, `history`), la sérialise et l'enregistre ;
  - `catalogue_entry` ajoute `"genres": [...]` ;
  - `manifest_payload` continue de transmettre les genres du manifest.
- `server/scripts/backfill_genres.py` : parcourt `Book`, lit le manifest du
  pack publié, remplit `genres` quand la colonne est vide (idempotent).
- Back-office `server/app/admin/routes.py` : affichage des genres en
  lecture seule dans le détail.
- `server/app/routes.py` : dépendance `require_download_access(book,
  user)` sur `download_descriptor`, `download_file` et `audio` —
  `require_user` (Bearer) puis `entitlement_payload` actif quand
  `not book.is_free` ; 401 sans jeton, 403 `"Abonnement requis"` sans
  abonnement, accès public si `book.is_free`. `/v1/catalogue` et
  `/v1/books/{id}` restent publics. Réutilise les routes dev
  grant/revoke de `billing.py` pour les tests, sans nouveau secret.
- Tests (`server/tests/test_publish.py`, `test_api.py`, nouveau
  `test_migration.py`, nouveau `test_download_access.py`) : genres
  publiés et exposés, genre inconnu rejeté, migration d'une base SQLite
  antique, backfill, et matrice 200/401/403 (gratuit public ; payant sans
  jeton ; payant avec jeton sans abonnement ; payant avec abonnement actif
  sur descripteur, fichier et audio ; jeton expiré).

## Tranche 2 — Contenus : quatre nouveaux packs

- `assets/content/wizard-oz-a2/` — *The Wonderful Wizard of Oz* (A2,
  `genres: ["fantasy", "adventure"]`) : 3 chapitres (le cyclone, le pays
  des Munchkins, la route de briques jaunes).
- `assets/content/jekyll-hyde-b1/` — *Dr Jekyll and Mr Hyde* (B1,
  `genres: ["gothic"]`) : 3 chapitres (la porte, le testament, la
  transformation).
- `assets/content/frankenstein-b2/` — *Frankenstein* (B2,
  `genres: ["gothic"]`) : 3 chapitres (la création, la créature, la
  poursuite) ; **pack starter embarqué**.
- `assets/content/rue-morgue-b2/` — *The Murders in the Rue Morgue* (B2,
  `genres: ["mystery"]`) : 3 chapitres (les deux voix, la chambre close,
  l'orang-outan).
- Chaque pack : manifest (`packVersion` `1.0.0`, `isFree` explicite),
  chapitres `schemaVersion 2` (segments + vocabulaire 10–20 entrées,
  exemples issus du texte, phonétique), textes 5–8 min.
- Audio : `tools/content/generate_chapter_audio.py --pack <id>
  --chapter chapter-0N` (voix `en-US-AriaNeural`), 12 MP3 + timings
  alignés.
- `assets/content/sleepy-hollow-a2/manifest.json` : `genres` et `isFree`
  ajoutés, `packVersion` `1.3.0` → `1.4.0` ; mettre à jour les deux
  assertions épinglées (`test/pilot_pack_test.dart:28`,
  `test/program_flow_test.dart:421`) et vérifier que Flutter et le
  serveur relisent l'ancien format sans erreur.
- `pubspec.yaml` : ajouter uniquement
  `assets/content/frankenstein-b2/manifest.json`,
  `.../chapters/`, `.../audio/` (Sleepy et Speckled déjà déclarés ; les
  trois packs serveur restent hors assets de l'app).
- `tools/content/validate_packs.py` / tests : six packs validés, dont les
  genres et l'absence de fichiers manquants.

## Tranche 3 — App : programme par livre, bibliothèque unifiée, téléchargements autorisés

- `lib/core/prefs/prefs_keys.dart` : `programActiveBook`.
- `lib/features/library/application/active_book_provider.dart` (nouveau) :
  lecture/écriture de la préférence, invalidation après choix.
- `lib/features/library/application/start_book_provider.dart` :
  - `startBookProvider` retourne le livre actif s'il figure dans le
    catalogue, sinon `selectStartBook` ;
  - `todayManifestProvider` résout le livre actif (installé ou embarqué) ;
    expose son état « non installé » et « verrouillé » pour l'écran
    Aujourd'hui.
- Programme par livre :
  - `lib/features/program/domain/program_session.dart` :
    `bookId` optionnel dans le JSON (rétro-compatible) ;
  - `lib/features/program/domain/program_progress.dart` :
    `computeProgramProgress` filtre les sessions du livre demandé
    (`bookId`), série/minutes calculées sur l'ensemble ;
  - `lib/features/program/presentation/program_provider.dart` (et
    `today_screen.dart`) : jour du livre actif, attribution de chaque
    session au livre lu (`bookId` du chapitre ouvert), plus de règle
    « compte uniquement pour le livre actif » ;
  - migration one-time : au premier chargement après mise à jour, les
    sessions sans `bookId` reçoivent celui du livre actif courant puis
    sont persistées ; test dédié.
- `lib/features/library/presentation/library_screen.dart` :
  - grille unique sur `value.books` rendue par `CatalogueBookCard` ;
    `lib/features/library/presentation/pilot_book_card.dart` supprimé ;
  - chips de filtre Tous / A2 / B1 / B2 ;
  - « Pour toi » = livre actif ; badge « Inclus » sur les starters ;
  - sélection du livre actif quand un chapitre est ouvert depuis une
    carte.
- `test/support/library_finders.dart` : finders migrés de `PilotBookCard`
  vers la carte unifiée (Sleepy Hollow) ; mettre à jour les 5 tests qui
  les utilisent (`audio_reading_flow`, `dictionary_flow`,
  `library_reading_flow`, `reading_session_flow`, `review_flow`).
- `lib/features/library/presentation/catalogue_book_card.dart` : libellé
  d'action et états inclus/téléchargé/à télécharger/verrouillé ; un
  starter embarqué n'affiche jamais `BookDownloadControl` (même hors
  `DownloadIndex`).
- Téléchargement autorisé :
  - `lib/features/downloads/data/pack_downloader.dart` envoie
    `Authorization: Bearer <jeton>` (descripteur et fichiers) quand une
    session existe, via un callback injecté par
    `download_providers.dart` (`authControllerProvider` →
    `session?.accessToken`) ;
  - nouvelle `DownloadForbiddenException` (ou drapeau équivalent) mappée
    depuis 401/403 ; `BookDownloadControl` et l'écran Aujourd'hui
    ouvrent le paywall au lieu d'une erreur générique.
- `lib/features/today/presentation/today_screen.dart` : carte de session
  avec état « à télécharger » (bouton → job) puis CTA chapitre une fois
  installé ; si le livre actif est payant sans entitlement → paywall ;
  message hors-ligne sans bascule silencieuse.
- `lib/features/content/domain/chapter_dictionary.dart` : `_clipFor`
  accepte `audio.localFile` ; `just_audio_clip_pronouncer.dart` utilise
  `setFilePath` pour un chemin local, `setAsset` pour un asset, et laisse
  le repli TTS pour une URL seule.
- Copie paywall : `paywall_screen.dart` — sous-titre et bénéfices
  annoncent « 3 livres offerts, un par niveau » et « l'abonnement
  débloque les 3 autres livres ».
- Tests : catalogue six livres deux par niveau via manifests/entrées de
  test (pas de `rootBundle` pour les packs serveur), filtre, sélection
  par genres réseau, livre actif persistant et repli, Aujourd'hui à
  télécharger/verrouillé puis lecture, programme par livre (bascule
  A → B → A sans perte), migration legacy, Bearer/403 du téléchargement,
  starter sans bouton Télécharger, clip local du dictionnaire, copie du
  paywall, non-régression des flows existants.

## Tranche 4 — Distribution release

- README : section « Catalogue serveur » — publication des trois packs
  payants (`server/scripts/publish_pack.py assets/content/<pack> --paid`),
  `STORYLINGO_CONTENT_DIR` / `STORYLINGO_PUBLIC_BASE_URL`, build avec
  `--dart-define=API_BASE_URL=…`, build App Bundle, et parcours de test
  local : `POST /v1/entitlements/dev-grant` puis `dev-revoke` pour
  vérifier le 403 des téléchargements payants.
- `flutter build apk --release` (sans define, starters seuls) et
  `flutter build appbundle --release` avec API de démo.
- Vérifier l'APK : absence des trois packs serveur, présence des trois
  starters ; consigner les tailles (contenu ≈ 2,5 Mo/livre, moteur
  dominant).
- Aucun secret ; pas de port 8080/9222 ; série d'appareil absente.

## Tranche 5 — Validation

- `flutter analyze`, format strict des fichiers de la phase,
  `flutter test`, `pytest server/tests tools/content/tests`.
- API locale sur `127.0.0.1:8000`, émulateur (`10.0.2.2`) ou SM-A526B :
  catalogue à six livres, filtre de niveau, 403 puis téléchargement
  autorisé après `dev-grant` (et 403 après `dev-revoke`), lecture
  complète (audio, dictionnaire, révision), paywall, livre actif sur
  « Aujourd'hui », bascule de livre actif avec programmes distincts,
  hors-ligne sur les starters.
- Remplir `validation.md` (commandes, constats, écarts).