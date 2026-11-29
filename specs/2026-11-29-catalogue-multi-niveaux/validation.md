# Phase 20 Validation — Catalogue multi-niveaux et distribution serveur

## Definition of Done

Voir `requirements.md` §Definition of Done. Récapitulatif :

- `flutter analyze` : 0 issue.
- `dart format --output=none --set-exit-if-changed` sur les fichiers de la
  phase.
- `flutter test` vert (catalogue six livres, filtre de niveau, livre
  actif, états de téléchargement, programme par livre et migration,
  Bearer/403 du téléchargement, finders migrés, copie du paywall,
  non-régression).
- `pytest server/tests tools/content/tests` vert, dont `validate_packs` sur
  les six packs, la migration `genres` et la matrice d'accès des
  téléchargements (401/403/200).
- Builds release APK + App Bundle ; APK sans `API_BASE_URL` utilisable
  hors-ligne.
- Validation release avec API locale : six livres, filtre de niveau,
  refus d'un téléchargement payant sans abonnement puis succès après
  `dev-grant`, lecture complète, paywall, livre actif sur « Aujourd'hui »,
  bascule de livre actif sans perte, non-régression des starters.
- Aucun secret ; ports 8080/9222 non utilisés ; série d'appareil absente.

> **Amendement post-audit (2026-11-29).** « Validation release avec API
> locale » s'entend avec une API **HTTPS**. Le cleartext HTTP n'est autorisé
> qu'en debug (`android/app/src/debug/AndroidManifest.xml`) : un build
> release pointant sur `http://…` ne joint pas l'API. La validation avec
> l'API locale en HTTP se fait donc en debug, et la release est validée
> hors-ligne ; les deux sont consignées ci-dessous.

## Résultat de validation

### Environnement

- Flutter 3.50.1 / Dart 3.14, Windows 11.
- API locale FastAPI (`server.app.main:create_app`) sur `127.0.0.1:8000`,
  alias émulateur `10.0.2.2:8000`, `STORYLINGO_DEV_AUTH=1`,
  SQLite `server/data/storylingo.db`, six packs publiés
  (`server/data/packs`).
- Émulateur Android `sdk gphone64 x86 64`, Android 16 (API 36), app debug
  compilée avec `--dart-define=API_BASE_URL=http://10.0.2.2:8000`.

### Commandes

| Commande | Résultat |
|---|---|
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed lib test` | 0 fichier modifié |
| `flutter test` | 434 tests verts |
| `pytest server/tests tools/content/tests -q` | 219 tests verts |
| `validate_packs.py` | 6 packs valides |

### API locale — matrice d'accès au téléchargement

| Requête | Attendu | Obtenu |
|---|---|---|
| `GET /v1/catalogue` | six livres, 3 inclus / 3 abonnement | six livres, niveaux et genres conformes |
| `GET /v1/books/sleepy-hollow-a2/download` sans jeton | 200 (inclus) | 200 |
| `GET /v1/books/rue-morgue-b2/download` sans jeton | 401 | 401 |
| idem avec jeton, sans abonnement | 403 | 403 |
| `POST /v1/entitlements/dev-grant` puis download | 200 | 200 |
| `POST /v1/entitlements/dev-revoke` puis download | 403 | 403 |
| manifeste starter | URL audio `http://10.0.2.2:8000/...` | conforme |

### Constats appareil

- **Catalogue six livres** : Bibliothèque = 3 inclus (Sleepy Hollow A2,
  Speckled Band B1, Frankenstein B2) + 3 abonnement (Wizard of Oz A2,
  Jekyll & Hyde B1, Rue Morgue B2), badge « Inclus »/« Abonnement »/
  « À télécharger » correct.
- **Filtre de niveau** : « B2 » ne montre que Rue Morgue et Frankenstein ;
  « A2 » que Sleepy Hollow et Wizard of Oz.
- **Paywall** : depuis un livre verrouillé, l'écran Abonnement s'ouvre avec
  « 3 livres offerts, un par niveau… débloque les 3 autres livres ».
- **Abonnement et téléchargement** : connexion dev par e-mail ; après
  `dev-grant`, Wizard of Oz passe en « À télécharger », Rue Morgue se
  télécharge (« Téléchargé · 1.9 Mo »), puis lecture.
- **Lecture** : chapitre B2 « The Two Voices » rendu, mots surlignés,
  dictionnaire (`analytical`, définition + exemple), ajout à la liste
  (« Dans ma liste de mots »), audio « Écouter » (durée 1:42, lecture à
  0:04), fin de chapitre (« Jour 1 validé · série de 1 j », 13 mots),
  révision (10 cartes, réponse puis notation « Bien » → carte 2).
- **Livre actif sur « Aujourd'hui »** : Sleepy Hollow affiche « À faire
  aujourd'hui » ; Rue Morgue affiche « Objectif du jour terminé ».
- **Bascule de livre actif** : A2 → B2 marque le jour de Rue Morgue, le
  programme de Sleepy Hollow reste intact ; retour B2 → A2 → B2 conserve
  chaque programme (aucune perte, aucun mélange).
- **`dev-revoke`** : Wizard of Oz redevient verrouillé ; le download serveur
  repasse à 403. Rue Morgue reste lisible car son pack est déjà téléchargé
  (hors-ligne assumé) ; tout nouveau téléchargement est refusé.
- **Hors-ligne** : Wi-Fi et données coupés puis relance → « Aujourd'hui » et
  Bibliothèque servis depuis le cache, starter lu, audio embarqué chargé
  (durée 2:23).

### Écarts assumés

- Le refus 403 d'un téléchargement payant n'est pas déclenchable depuis
  l'UI : un livre payant non téléchargé affiche le verrou (« Abonnement »)
  et le paywall, jamais un bouton de téléchargement. La preuve 403 est la
  matrice API ci-dessus, le test widget `DownloadForbiddenException` →
  « Voir l’abonnement » → paywall, et le retour au verrou après `dev-revoke`.
- La saisie ADB de l'e-mail de test a dupliqué le premier caractère
  (`vvalidation@…`) ; le compte dev ainsi créé est resté local, sans effet
  produit.
- Un pack payant déjà téléchargé reste lisible après révocation
  (offline-first) ; le serveur refuse en revanche tout nouveau
  téléchargement (403).

### Corrections post-audit (2026-11-29)

Audit adversarial du README : cinq points corrigés, dont un point incertain
levé par un test réel.

| Écart | Correction |
|---|---|
| Release + API HTTP locale | Le README distingue désormais debug HTTP (`flutter run --debug`) et release HTTPS ; l'amendement de DoD ci-dessus acte la limite. |
| Parcours dev non reproductible | Venv, lancement serveur (`STORYLINGO_DEV_AUTH=1`), login curl et second `GET` après `dev-grant` ajoutés. |
| Prérequis venv implicites | `python -m venv .venv-server` et `pip install -r server/requirements.txt` documentés. |
| APK release hors-ligne non exécuté | Test réel de l'APK release démo sans `API_BASE_URL`, réseau coupé (ci-dessous). |
| « Seuls les trois starters » hors-ligne | Formulation corrigée : les packs déjà téléchargés restent disponibles (offline-first). |

Commandes rejouées avec les blocs du README (serveur local sur `8000`) :

| Étape | Résultat |
|---|---|
| `POST /v1/auth/dev/login` (`demo@storylingo.local`) | jeton de 309 caractères |
| `GET /v1/books/rue-morgue-b2/download` sans abonnement | 403 |
| `POST /v1/entitlements/dev-grant` | `active: true`, expiration à 30 jours (2026-12-29) |
| même téléchargement | 200 |
| `POST /v1/entitlements/dev-revoke` | `active: false` |
| même téléchargement | 403 |
| `GET /v1/catalogue` | 6 livres |
| boucles `publish_pack.py --paid` ×3 puis `--free` ×3 | 6 packs publiés pendant que le serveur tourne |

#### APK release hors-ligne

`android/key.properties` a été déplacé hors du dépôt le temps du build pour
obtenir la signature debug via `-Pstorylingo.demoSigning`, puis restauré.

| Étape | Résultat |
|---|---|
| `flutter build apk --release -Pstorylingo.demoSigning` (sans `API_BASE_URL`) | `app-release.apk` 67,3 Mo |
| `adb install -r` sur l'émulateur | succès sans désinstallation (`lastUpdateTime` 02:18:29 → 02:58:25) |
| mode avion, Wi-Fi et données cellulaires coupés (`airplane_mode_on = 1`) | — |
| « Aujourd'hui » | « Jour 1 sur 28 », Sleepy Hollow, session à faire |
| Bibliothèque | Sleepy Hollow A2, Speckled Band B1, Frankenstein B2 (« Inclus ») + Rue Morgue B2 « Téléchargé » ; bandeau catalogue hors-ligne |
| Lecture | chapitre « The Two Voices » ouvert, audio local 1:42 joué jusqu'à 0:03 |
| réseau rétabli | `airplane_mode_on = 0`, Wi-Fi et données réactivés |

Sans données préexistantes, l'APK ne contient que les trois starters ; avec un
pack déjà téléchargé, celui-ci reste lisible, conformément à l'offline-first.

### Tranche 4 — builds release (2026-11-29)

| Commande | Résultat |
|---|---|
| `flutter build apk --release` | `app-release.apk` 67,3 Mo (70 552 419 octets) |
| `flutter build appbundle --release --dart-define=API_BASE_URL=http://10.0.2.2:8000` | `app-release.aab` 67,0 Mo (70 232 534 octets) |
| `python server/scripts/publish_pack.py assets/content/<pack> --paid` ×3 | `wizard-oz-a2`, `jekyll-hyde-b1`, `rue-morgue-b2` publiés en payant |

Contenu de l'APK (`unzip -l`) : trois starters seulement, 7 entrées chacun
(`sleepy-hollow-a2`, `speckled-band-b1`, `frankenstein-b2`) ; aucun des trois
packs serveur. Moteur dominant : `libflutter.so` 11,3–12,5 Mo par ABI et
`libapp.so` 8,9–9,7 Mo, pour ≈ 7 Mo de contenu embarqué (2,5 Mo max, 2,0 Mo
min par starter ; les six packs du dépôt totalisent 13 Mo). `key.properties` reste git-ignoré ; aucun secret dans
le README (jetons uniquement en variables). Ports utilisés : 8000 / 8091,
jamais 8080 ni 9222. Aucune série d'appareil consignée.

L'AAB construit avec `API_BASE_URL=http://10.0.2.2:8000` est un artefact de
compilation : il n'a pas été exécuté et ne peut pas joindre l'API locale en
release (cleartext refusé). La validation appareil de la phase a utilisé la
build debug.

### Conclusion

Les critères de la phase sont tenus : catalogue six livres à deux niveaux
par palier, filtres, téléchargements protégés (401/403) puis autorisés par
`dev-grant` et de nouveau refusés après `dev-revoke`, lecture, audio,
dictionnaire et révision, livre actif et programmes distincts par livre,
hors-ligne sur les starters, APK release exécuté hors-ligne (starters et
pack téléchargé, audio local), builds mesurés et APK allégé des packs
serveur. Les écarts relevés sont attendus (verrou UI en amont du 403,
offline-first des packs téléchargés, release HTTP local impossible par
conception).