# Phase 20 — Catalogue multi-niveaux et distribution serveur

## Contexte

Le catalogue embarqué contient deux livres (Sleepy Hollow A2, Speckled Band
B1). Un lecteur B2 est servi par le livre B1 le plus proche ; il n'existe
qu'un seul livre par niveau. La promesse produit (« des classiques
simplifiés par niveau ») demande au moins deux choix par niveau.

Le backend de contenu existe déjà depuis les phases 10/12/13 :
FastAPI + SQLAlchemy (`server/app/routes.py`) avec `/v1/catalogue`,
`/v1/books/{id}`, `/v1/books/{id}/download`, les fichiers de pack et les
chapitres ; publication par `server/scripts/publish_pack.py` ; back-office
`/admin`. Côté app, le client distant (`CatalogueRepository`), le cache
ETag, l'installation locale (`lib/features/downloads/`) et le paywall sont
également en place. Le build release part sans `API_BASE_URL` : il ne
fonctionne qu'avec les packs embarqués.

Cette phase passe à **6 livres, deux par niveau (A2, B1, B2)**, expose les
`genres` dans le catalogue serveur pour que la sélection « pour toi »
fonctionne aussi en ligne, et ajoute le choix du **livre actif** côté app.

## Le déplacement du contenu vers le backend est-il légitime ?

**Oui, avec des limites.** Décisions de cadrage :

- **Déjà prévu et partiellement livré** : les phases 10 à 13 ont conçu
  l'architecture « catalogue distant + téléchargement local ». Le backend
  sait publier (`server/scripts/publish_pack.py`) ; l'app sait interroger
  le catalogue, télécharger, installer, mettre à jour et verrouiller des
  packs. Il ne s'agit pas d'un nouveau chantier d'architecture, mais de
  publier, brancher et **protéger** ce qui existe : aujourd'hui les routes
  de téléchargement sont publiques, seul l'écran masque les livres payants.
- **Gain réel de poids : modeste.** L'APK release actuel pèse 68,4 Mo :
  ~5,3 Mo d'assets dont 5,0 Mo de contenu audio/JSON, le reste étant le
  moteur Flutter et les bibliothèques natives (3 ABIs). Retirer tout le
  contenu gagnerait ~5 Mo (7 %). Le gain principal du backend est de
  **faire grandir le catalogue sans republier l'app**, pas d'alléger
  l'APK.
- **Politique retenue** : garder **un livre embarqué par niveau** (A2, B1,
  B2) comme point d'entrée hors-ligne et démonstration sans serveur ; les
  trois autres livres vivent uniquement côté serveur. Les packs non
  embarqués ne sont **pas** déclarés dans `pubspec.yaml` (l'APK ne grossit
  que d'un livre, ~2,5 Mo, au lieu de ~7,5 Mo si tout était embarqué).
- **Ce qui doit rester côté app** : le lecteur, le karaoké, le dictionnaire,
  la révision, le paywall et les téléchargements fonctionnent hors-ligne
  une fois le pack installé. Aucun appel réseau n'est introduit dans le
  parcours de lecture.
- **Ce qui doit rester côté serveur** : catalogue, manifests, fichiers de
  pack, audio (URL publique/CDN via `STORYLINGO_PUBLIC_BASE_URL`),
  publication, métadonnées, arbitrage `isFree` et **autorisation des
  téléchargements payants**. Aucun secret dans l'app.
- **Alternative rejetée** : tout déplacer sur le backend (APK −5 Mo) casse
  le premier lancement hors-ligne et la démo sans serveur ; garder les 6
  livres embarqués (APK +7,5 Mo) annule le bénéfice de taille.
- **Piste complémentaire** : livrer un **App Bundle** (découpage par ABI
  géré par le store) plutôt qu'un APK universel à trois ABIs — c'est là
  que se trouve l'essentiel du poids, pas dans le contenu.

## Catalogue cible

| id | Niveau | Œuvre (domaine public) | Genres | Distribution | Accès |
| --- | --- | --- | --- | --- | --- |
| `sleepy-hollow-a2` | A2 | *The Legend of Sleepy Hollow* (Irving, 1820) — existant | `mystery`, `gothic` (ajout) | Embarqué | Gratuit |
| `wizard-oz-a2` | A2 | *The Wonderful Wizard of Oz* (Baum, 1900) | `fantasy`, `adventure` | Serveur | Payant |
| `speckled-band-b1` | B1 | *The Speckled Band* (Doyle, 1892) — existant | `mystery`, `adventure` | Embarqué | Gratuit |
| `jekyll-hyde-b1` | B1 | *Dr Jekyll and Mr Hyde* (Stevenson, 1886) | `gothic` | Serveur | Payant |
| `frankenstein-b2` | B2 | *Frankenstein* (Shelley, 1818) | `gothic` | Embarqué | Gratuit |
| `rue-morgue-b2` | B2 | *The Murders in the Rue Morgue* (Poe, 1841) | `mystery` | Serveur | Payant |

Trois livres offerts (un par niveau) au lieu de « 1 à 2 » dans la spec
freemium : chaque niveau garde une porte d'entrée gratuite, l'abonnement
ouvre les trois autres. Cette politique amende explicitement
`specs/2026-11-22-freemium-paywall/requirements.md` FR-13.1 et
`specs/roadmap.md` §Phase 13 ; la copie du paywall est mise à jour dans
`lib/features/billing/presentation/paywall_screen.dart` (titre et
bénéfices listés au §3).

## Périmètre

### 1. Contenu : quatre nouveaux packs (et genres Sleepy Hollow)

- Quatre dossiers dans `assets/content/` : `wizard-oz-a2`,
  `jekyll-hyde-b1`, `frankenstein-b2`, `rue-morgue-b2`, au format des packs
  existants (manifest `schemaVersion 1`, chapitres `schemaVersion 2`,
  segments + vocabulaire CEFR + audio aligné).
- Chaque pack : 3 chapitres de 5 à 8 min, 10 à 20 mots nouveaux par
  chapitre, `genres` cohérents avec les intérêts de l'onboarding
  (`mystery`, `adventure`, `gothic`, `fantasy`, `satire`, `history`).
- Audio TTS `en-US-AriaNeural` généré par
  `tools/content/generate_chapter_audio.py --pack <id>` (12 MP3 au total),
  timings monotones comptant exactement les tokens du texte.
- `sleepy-hollow-a2` : ajout de `genres: ["mystery", "gothic"]` et de
  `isFree: true` explicite ; `packVersion` passe de `1.3.0` à `1.4.0`, et
  les deux assertions épinglées sur `1.3.0` sont mises à jour
  (`test/pilot_pack_test.dart:28`, `test/program_flow_test.dart:421`).
- Les quatre nouveaux packs restent dans le dépôt pour la génération et la
  publication, mais seuls les trois packs « starter » sont déclarés dans
  `pubspec.yaml`.
- `tools/content/validate_packs.py` valide les six packs sans exception
  (dont les genres).

### 2. Backend : genres, catalogue et téléchargements protégés

- `server/app/models.py` : colonne `genres` sur `Book` (TEXT JSON, défaut
  `[]`).
- Migration légère au démarrage (`Base.metadata.create_all` n'altère pas
  une table existante) : `ALTER TABLE books ADD COLUMN genres …` si la
  colonne manque, testée sur une base SQLite créée avant la colonne.
- `server/app/packs.py` : `publish_pack` lit et valide `manifest.genres`
  (ids d'intérêts connus, liste non vide si présente), l'enregistre, et
  `catalogue_entry` expose `genres` (liste) — l'app la parse déjà.
- Script de rattrapage `server/scripts/backfill_genres.py` pour remplir la
  colonne depuis les manifests déjà publiés (idempotent).
- Back-office : le détail d'un livre affiche les genres (lecture seule,
  le manifest reste la source).
- **Autorisation des téléchargements** : `GET /v1/books/{id}/download`,
  `/v1/books/{id}/files/...` et `/v1/books/{id}/audio/...` exigent
  `Authorization: Bearer <jeton>` et un entitlement actif quand
  `Book.is_free` est faux ; pour un livre gratuit, elles restent
  publiques. Réutilisation de `require_user` (`server/app/auth.py`) et de
  `entitlement_payload` (`server/app/billing.py`) : jeton absent ou
  invalide → 401 ; jeton valide sans abonnement actif → 403
  `{"detail": "Abonnement requis"}`. Le catalogue (`/v1/catalogue`), le
  manifest (`/v1/books/{id}`) et les options CORS restent publics.
  Aucun nouveau secret ; les routes dev grant/revoke existantes servent
  aux tests et à la validation locale.
- Tests serveur : publication avec genres, rejet d'un genre inconnu,
  payload `/v1/catalogue` avec genres, migration d'une base sans colonne,
  et matrice d'accès des téléchargements (gratuit sans jeton → 200 ;
  payant sans jeton → 401 ; payant avec jeton sans abonnement → 403 ;
  payant avec abonnement actif → 200 sur descripteur, fichier et audio ;
  jeton expiré → 401).
- Aucun autre contrat d'API modifié ; pas de nouveau secret ; pas de
  changement de port (8000 en local, jamais 8080 ni 9222).

### 3. App : sélection par niveau et livre actif

- **Deux livres par niveau** : `booksForYou`/`selectStartBook` restent la
  règle (niveau exact, puis inférieur le plus proche, puis genres communs,
  puis ordre du catalogue) ; les tests couvrent les égalités de niveau
  départagées par les intérêts, y compris avec les genres venus du réseau.
- **Livre actif** : nouvelle préférence `program.active_book`. Toucher
  « Lire le chapitre N » sur une carte de la Bibliothèque active ce livre ;
  « Aujourd'hui » suit le livre actif s'il existe dans le catalogue, sinon
  la sélection par niveau. Le badge « Pour toi » marque le livre actif.
- **Décision — programme 28 jours par livre** : chaque livre a son propre
  programme. `ProgramSession` gagne `bookId` ; le jour et les jours
  validés se calculent sur les sessions du livre concerné (jour = nombre
  de jours de session de ce livre + 1), `chapterForDay` s'applique au
  manifest du livre actif. La série, la meilleure série et les minutes
  totales restent globales ; les badges suivent le programme du livre
  actif. Une session terminée est **attribuée au livre lu** (son
  `bookId`), donc au programme de ce livre — elle ne fait pas avancer
  « Aujourd'hui » si ce n'est pas le livre actif. Conséquences :
  - changer de livre actif ne remet rien à zéro : le nouveau livre reprend
    à son propre jour (1 s'il n'a aucune session), l'ancien conserve le
    sien ; retourner sur un livre retrouve son programme — aucun remap
    modulo et aucune bascule silencieuse ;
  - la bascule reste une action explicite de l'utilisateur (choix du livre
    actif ou ouverture d'un chapitre depuis sa carte) ; un livre
    indisponible ne provoque jamais de bascule implicite ;
  - migration rétro-compatible : les sessions enregistrées avant la phase
    (sans `bookId`) sont attribuées une fois au livre actif courant au
    premier chargement après mise à jour, puis persistées avec `bookId`.
    Le payload `/v1/sync` (namespace `program`) reste accepté par le
    serveur, qui ne valide que la taille et le type du dictionnaire.
- **Bibliothèque unifiée** : une seule grille pour tous les livres du
  catalogue (embarqués et distants), sans doublon ; badge « Inclus » pour
  les starters, téléchargement/lock pour les autres ; filtre de niveau
  (Tous / A2 / B1 / B2) au-dessus de la grille. La carte unifiée
  remplace `PilotBookCard` : `lib/features/library/presentation/
  pilot_book_card.dart` est supprimé et `test/support/library_finders.dart`
  est migré vers la carte unifiée, avec mise à jour des tests qui
  l'utilisent (`audio_reading_flow`, `dictionary_flow`,
  `library_reading_flow`, `reading_session_flow`, `review_flow`).
- **État embarqué** : un pack embarqué n'affiche jamais « Télécharger »,
  même absent de `DownloadIndex` : l'action est « Lire » (ou « Relire »)
  et le badge « Inclus » remplace tout contrôle de téléchargement.
- **Aujourd'hui avec un livre non installé** : si le livre actif n'est ni
  embarqué ni téléchargé et que l'API est configurée, la carte de session
  propose « Télécharger (≈ 2,5 Mo) » puis lance le chapitre une fois le
  pack installé. Si le livre actif est payant et sans entitlement actif,
  la carte renvoie au paywall — jamais au téléchargement. Hors-ligne ou
  sans API, un message explicite invite à choisir un livre disponible.
- **Paywall** : les trois livres serveur payants ne sont téléchargeables
  qu'avec un entitlement actif, garanti côté serveur (§2) et pas seulement
  par le masquage de l'UI. `PackDownloader` envoie
  `Authorization: Bearer` quand une session existe (descripteur et
  fichiers) ; un 401/403 devient une erreur d'accès qui ouvre l'écran
  verrouillé/paywall au lieu d'un échec générique. Une fois installés,
  les packs restent lisibles hors-ligne (comportement existant de
  `BookAccess.installed`, FR-13.14).
- **Dictionnaire sur pack téléchargé** : le clip audio d'un mot utilise le
  fichier local du pack (`setFilePath`) quand `audio.localFile` existe ;
  un clip uniquement distant retombe sur la voix TTS. Aucun appel réseau
  n'est introduit dans le parcours de lecture.
- **Copie du paywall** : dans
  `lib/features/billing/presentation/paywall_screen.dart`, le sous-titre
  et les bénéfices mentionnent « 3 livres offerts, un par niveau » et
  « l'abonnement débloque les 3 autres livres ». `locked_book_screen`
  reste inchangé (livres payants uniquement).
- États chargement/erreur/cache existants conservés ; un pack corrompu ou
  absent n'empêche pas les autres livres de s'afficher.

### 4. Distribution et builds

- Build release avec `--dart-define=API_BASE_URL=…` : catalogue distant,
  téléchargements et métadonnées serveur. Build sans la define : les trois
  starters embarqués uniquement (comportement actuel, sans régression).
- `pubspec.yaml` ne déclare que les dossiers des trois starters ; vérifier
  dans l'APK que les packs distants n'y figurent pas.
- Documentation README : commandes de publication des trois packs payants
  (`publish_pack.py … --paid`), variables `STORYLINGO_*` utiles, build
  App Bundle (`flutter build appbundle`).
- Aucun secret, aucune URL privée, aucun token dans le dépôt.

### 5. Outillage et tests

- `validate_packs.py` sur les six packs ; tests pytest associés étendus.
- Tests Flutter : catalogue à six livres (deux par niveau) construit avec
  des entrées/manifests de test — les trois packs serveur n'étant pas
  déclarés dans `pubspec.yaml`, aucun test ne doit passer par `rootBundle`
  pour eux ; filtre de niveau, genres réseau pris en compte dans la
  sélection, livre actif persistant et repli, « Aujourd'hui » sur le livre
  actif, état « à télécharger » du livre actif, refus paywall si le livre
  actif est payant sans entitlement.
- Tests programme par livre : jour et jours validés calculés par `bookId`,
  série/minutes globales, bascule A → B → A sans perte (B démarre au jour
  1, A retrouve son jour), migration des sessions legacy attribuées au
  livre actif.
- Tests téléchargement : `PackDownloader` envoie le Bearer pour le
  descripteur et chaque fichier ; 403 → erreur d'accès/paywall (fake HTTP,
  aucun appel réseau réel) ; un starter embarqué n'affiche jamais
  « Télécharger ».
- Tests dictionnaire : clip construit depuis `audio.localFile` pour un
  pack téléchargé, repli TTS quand seul `audio.url` existe.
- Tests de copie : le paywall mentionne « 3 livres offerts » et
  « l'abonnement débloque les 3 autres livres ».
- Non-régression des flows lecture/audio/dictionnaire/révision sur les
  starters, finders de bibliothèque migrés vers la carte unifiée.
- Tests serveur : genres (publication, catalogue, migration, backfill)
  et matrice d'accès des téléchargements (§2).

## Hors périmètre

- Plusieurs programmes affichés simultanément (un seul livre actif à la
  fois) ; répartition d'une même journée entre plusieurs livres.
- Quiz de compréhension, nouveaux types de cartes.
- Nouvelles langues sources, nouveaux intérêts, refonte visuelle du
  paywall (seule la copie du §3 change).
- Achat/orchestration CDN, déploiement production, CI, soumission stores.
- Synchronisation multi-appareils du livre actif (préférence locale).

## Definition of Done

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers de la
  phase.
- `flutter test` vert, dont les nouveaux tests du §5 (dont migration des
  sessions legacy, programme par livre, Bearer/403 du téléchargement,
  finders de bibliothèque migrés, assertions `packVersion` à jour).
- `.venv-server/Scripts/python -m pytest server/tests tools/content/tests`
  vert, dont `validate_packs` sur les six packs, la migration `genres` et
  la matrice d'accès des téléchargements protégés.
- `flutter build apk --release` et `flutter build appbundle --release`
  réussissent ; l'APK sans `API_BASE_URL` reste utilisable hors-ligne.
- Validation release avec API locale (`10.0.2.2:8000` sur émulateur, ou
  l'appareil SM-A526B s'il est branché) : Bibliothèque à six livres
  filtrables par niveau, téléchargement d'un livre serveur autorisé,
  refus 403 d'un livre payant sans abonnement puis succès après
  `dev-grant`, lecture (Lire + Écouter, dictionnaire, fin de chapitre →
  révision), paywall sur un livre verrouillé, « Aujourd'hui » sur le
  livre actif choisi, bascule de livre actif sans perte de programme, et
  non-régression sur les trois starters hors-ligne.
- Aucun secret dans le dépôt ; ports 8080 et 9222 non utilisés ; numéro
  de série d'appareil absent du dépôt.