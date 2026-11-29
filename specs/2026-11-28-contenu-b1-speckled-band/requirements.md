# Phase 19 — Contenu supplémentaire : un second livre B1

## Contexte

Le catalogue embarqué ne contient qu'un pack : *The Legend of Sleepy Hollow*
(A2, 3 chapitres, audio TTS). La promesse produit parle d'un « catalogue de
classiques simplifiés par niveau » ; en hors-ligne, il n'y a aujourd'hui
qu'une seule histoire, et l'app est structurée autour d'un « pilote » unique
(`pilotManifestAsset`, `CatalogueView.pilot`, `TodayManifestProvider` retombe
sur le pilote). L'écran Bibliothèque boucle sur les livres embarqués mais
affiche toujours `value.pilot` : un second pack embarqué produirait des
cartes dupliquées.

Cette phase ajoute un deuxième pack embarqué au niveau B1 et transforme le
« pilote unique » en **catalogue embarqué multi-livres**, sans changement
serveur.

## Décisions de cadrage

- **Œuvre** : *The Adventure of the Speckled Band* d'Arthur Conan Doyle
  (domaine public, 1892), adaptation originale en anglais B1, crédit auteur.
  Titre : « The Speckled Band » / « La Bande mouchetée ». Id de pack :
  `speckled-band-b1`, id de livre `speckled-band`.
- **Pack complet comme le pilote** : 3 chapitres, vocabulaire annoté
  (définition EN, traduction FR, exemple, phonétique, CEFR), audio TTS
  aligné mot à mot (voix `en-US-AriaNeural`, pipeline existant
  `tools/content/audio_pipeline.py`), manifest `schemaVersion 1`,
  chapitres `schemaVersion 2`.
- **Franchise** : les deux livres embarqués restent gratuits (`isFree`
  vrai) ; le paywall et les entitlements ne changent pas.
- **Genres** : ajout d'un champ optionnel `genres` au manifest (ids
  `Interest`), pour que niveaux **et** intérêts influencent réellement la
  première lecture, y compris hors-ligne. Rétro-compatible : absent = vide.
- **Aucun changement serveur**, aucun nouveau secret, CI toujours différée.

## Périmètre

### 1. Catalogue embarqué multi-livres

- `ContentRepository` charge une **liste** de manifests embarqués (Sleepy
  Hollow A2 + Speckled Band B1) ; `pilotBookProvider` reste disponible pour
  les usages qui ont besoin d'un livre par défaut, mais le catalogue expose
  tous les livres embarqués (`isEmbedded: true`), chacun une seule fois.
- `CatalogueView` cesse d'avoir un pilote unique comme unique source
  d'affichage : la Bibliothèque rend une carte par livre embarqué (plus de
  duplication), avec « pour toi » sur le livre actif.
- `bookManifestProvider` et `TodayManifestProvider` résolvent **n'importe
  quel** livre embarqué par son id (sans téléchargement ni réseau) ;
  « Aujourd'hui » affiche le livre actif (`startBookProvider`), pas le
  pilote par défaut.
- `pubspec.yaml` déclare explicitement les nouveaux dossiers
  (`manifest.json`, `chapters/`, `audio/`).

### 2. Pack « Speckled Band » B1

- `assets/content/speckled-band-b1/` : `manifest.json` (id, titres, auteur,
  niveau `b1`, description FR, `genres: ["mystery", "adventure"]`,
  `packVersion` `1.0.0`, 3 chapitres de 6 à 8 min, `newWordCount` déclaré),
  `chapters/chapter-01..03.json`, `audio/chapter-01..03.mp3`.
- Chapitres : paragraphes en segments `{text, vocabId}`, vocabulaire utilisé
  partout où il est défini, timings audio monotones et comptant exactement
  les tokens du texte, `durationMs` ≥ dernier `endMs`.
- Vocabulaire : 8 à 12 mots nouveaux par chapitre, CEFR majoritairement B1
  (quelques A2/B2), traductions FR naturelles, exemples issus de
  l'histoire, phonétique non vide.
- Audio : généré par le pipeline existant, aligné sur la tokenisation de
  l'app, reproductible (script documenté ou commande consignée).

### 3. Sélection et intégration

- Onboarding 3/5 : niveau exact (A2 → Sleepy Hollow, B1 → Speckled Band) ;
  à défaut de niveau exact, niveau inférieur le plus proche (B2 → Speckled
  Band, règle de sélection validée en phase 17) ; intérêts `mystery` ou
  `adventure` départagent les égalités via `genres`.
- Bibliothèque : deux cartes embarquées, une seule occurrence chacune,
  tri « pour toi » stable ; le catalogue distant (si configuré) prime sur
  les embed de même id.
- Lecteur : les trois modes (Lire / Écouter / Lire + Écouter), le
  dictionnaire au tap et la détection des mots nouveaux fonctionnent sur
  les chapitres du nouveau pack ; la révision FSRS enchaîne après
  « Fin du chapitre ».
- États chargement/erreur/vide : un pack embarqué corrompu affiche
  l'erreur rechargeable sans bloquer les autres livres.

### 4. Outillage de validation de packs

- Script Python `tools/content/validate_packs.py` qui applique aux packs de
  `assets/content/` les règles des validateurs Flutter (manifest,
  chapitres, vocabulaire, audio) et sort en erreur explicite.
- Test Python associé dans `tools/content/tests/`, plus tests Flutter :
  modèle du nouveau pack, catalogue à deux livres, absence de doublons,
  sélection par niveau/genres, « Aujourd'hui » sur le livre actif,
  résolution d'un livre embarqué non pilote.

## Hors périmètre

- Quiz de compréhension, nouveaux types de cartes, dictionnaire libre
  (tranches suivantes)
- Nouveaux niveaux/langues, autres livres au-delà des deux embarqués
- Publication serveur/CDN du nouveau pack, back-office, CI, stores
- Refonte visuelle de la Bibliothèque au-delà du nécessaire

## Definition of Done

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers de la
  phase.
- `flutter test` vert, dont les nouveaux tests listés au §4.
- `.venv-server/Scripts/python -m pytest server/tests tools/content/tests`
  vert, dont `validate_packs` sur les deux packs.
- `flutter build apk --release` démarre ; validation SM-A526B : deux livres
  dans la Bibliothèque, onboarding B1 → Speckled Band, « Aujourd'hui » sur
  le livre actif, chapitres lisibles en mode Lire + Écouter avec
  surlignage synchronisé, dictionnaire au tap et révision après fin de
  chapitre ; aucune régression sur Sleepy Hollow.
- Aucun fichier serveur modifié ; aucun secret ; device serial absent du
  repo.