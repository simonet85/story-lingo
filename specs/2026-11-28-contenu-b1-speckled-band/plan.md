# Plan — Phase 19

## Tranche 1 — Catalogue embarqué multi-livres

- `lib/features/content/domain/book_manifest.dart` : champ optionnel
  `genres` (liste d'ids `Interest`, validation type liste de strings
  non vides), exposé sur `BookManifest`.
- `lib/features/content/domain/catalogue.dart` : `CatalogueBook.fromManifest`
  transmet `manifest.genres`.
- `lib/features/content/data/content_repository.dart` :
  - constante de liste des manifests embarqués
    (`assets/content/sleepy-hollow-a2/manifest.json`, nouveau pack) ;
  - provider chargeant tous les manifests embarqués ;
  - `catalogueProvider` fusionne tous les embed (un par id, dédoublonné)
    puis les livres installés/réseau, le tout dédoublonné ;
  - `bookManifestProvider` résout un id embarqué sans réseau ;
  - `pilotBookProvider` conservé (livre par défaut = Sleepy Hollow) pour
    les usages existants, sans que l'affichage en dépende.
- `lib/features/library/application/start_book_provider.dart` :
  `todayManifestProvider` résout le manifest du livre sélectionné, embed
  compris (plus de repli systématique vers le pilote).
- `lib/features/library/presentation/library_screen.dart` : une carte par
  livre embarqué (corrige la boucle `value.pilot`), « pour toi » sur le
  livre actif.
- Tests : catalogue à deux livres sans doublon, résolution d'un livre
  embarqué non pilote, « Aujourd'hui » sur le livre actif, sélection par
  niveau/genres (`test/start_book_test.dart`, `test/catalogue_*`,
  `test/support/content_fixtures.dart` si besoin).

## Tranche 2 — Pack « Speckled Band » B1 et outillage

- Contenu (adaptation originale, domaine public) :
  `assets/content/speckled-band-b1/manifest.json`,
  `chapters/chapter-01..03.json` (segments + vocabulaire CEFR + exemples),
  textes de 6 à 8 min chacun.
- Audio : paramétrer l'outil (`generate_chapter_audio.py` est codé en dur
  sur Sleepy Hollow) ou utiliser `audio_pipeline` depuis un petit script
  d'import pour produire `audio/chapter-01..03.mp3` + blocs `audio`
  alignés (voix `en-US-AriaNeural`, durées vérifiées).
- `pubspec.yaml` : entrées d'assets explicites pour le nouvelles dossiers
  (les entrées de répertoire ne sont pas récursives).
- `tools/content/validate_packs.py` + `tools/content/tests/test_validate_packs.py` :
  règles manifest/chapitre/audio/vocabulaire équivalentes aux validateurs
  Flutter, appliquées aux packs de `assets/content/`.
- Tests Flutter : chargement du pack, validation du modèle, cohérence
  audio/tokens, vocabulaire utilisé.

## Tranche 3 — Intégration et parcours

- Onboarding 3/5 : vérifier A2/B2 → Sleepy Hollow, B1 → Speckled Band ;
  intérêts `mystery`/`adventure` départagent via `genres`.
- Bibliothèque : deux cartes, tri stable, états chargement/erreur.
- Lecteur : modes Lire / Écouter / Lire + Écouter sur le nouveau pack,
  dictionnaire au tap, mots nouveaux, révision après fin de chapitre.
- Tests d'intégration et a11y sur les écrans touchés (échelles 1,3 / 1,6 /
  2,0 si la surface change).

## Tranche 4 — Validation

- `flutter analyze`, format strict des fichiers de la phase,
  `flutter test`, `pytest server/tests tools/content/tests`.
- `flutter build apk --release`, validation SM-A526B (voir DoD), puis
  remplir `validation.md`.