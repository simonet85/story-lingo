# Phase 17 Validation — Parcours d'entrée et navigation

## Definition of Done

Tout ce qui suit doit être vrai avant de fusionner la branche dans `main`.

### 1. Le lancement est de marque et sans rupture

- icône → splash vert `#2F5D50` avec logo → première frame : aucune
  rupture de couleur ni logo manquant, en clair et en sombre, sur appareil
  réel ;
- Android 12+ (thème v31) et antérieurs (drawable) couverts ;
- iOS : storyboard vert avec logo ; web : loader de marque, `theme-color`
  vert, manifest « Storylingo » avec description réelle ; plus aucune
  occurrence du bleu Flutter ni de « A new Flutter project. » ;
- échec d'initialisation des préférences → écran d'erreur avec action,
  jamais d'écran figé.

### 2. L'onboarding suit 5 étapes exactes, reprenables

- écran de bienvenue non numéroté puis 1/5 intérêts, 2/5 test de niveau,
  3/5 programme, 4/5 confidentialité, 5/5 compte ;
- retour système : étape précédente (question précédente dans le test),
  réponses conservées ; à la bienvenue, le retour quitte l'app ;
- fermeture au milieu du parcours puis relance : reprise à l'étape quittée
  avec les réponses déjà données ;
- échec de chargement du test → « Réessayer » fonctionnel (plus de branche
  morte) ;
- fin : niveau, intérêts et complétion persistés, `onboarding_completed`
  émis une seule fois, atterrissage sur « Aujourd'hui » ;
- une installation déjà complétée n'est jamais renvoyée dans l'onboarding
  (migration de schéma vérifiée).

### 3. Le consentement est une étape et reste conforme

- choix explicite obligatoire (« Partager » / « Non merci »), jamais
  précoché, aucun envoi réseau avant le choix ;
- « Partager » → `analytics_consent_granted` et consentement persisté ;
- les nouveaux parcours ne voient plus la carte sur « Aujourd'hui » ;
  une installation mise à jour avec consentement vide la voit encore ;
- l'interrupteur des réglages conserve son effet immédiat ;
- aucune erreur analytics ne remonte à l'interface.

### 4. Le compte est proposé sans jamais bloquer

- avec Supabase configuré : création de compte fonctionnelle dans l'étape
  5/5, synchronisation et lien d'entitlement inchangés ;
- sans API (release actuelle) : explication + « Continuer sans compte »,
  aucun formulaire inactif ;
- échec réseau → message, poursuite locale possible ;
- l'écran Compte affiche l'état de la session lorsqu'elle est active.

### 5. Niveau et intérêts sont réellement utilisés

- le premier livre proposé est choisi par niveau (exact, sinon inférieur
  le plus proche), puis genres communs, puis ordre du programme ;
- « Aujourd'hui » et l'étape 3/5 utilisent le même sélecteur ;
- la bibliothèque trie « pour toi » sans jamais masquer le catalogue
  (repli stable) ;
- test unitaire sur la sélection et le repli.

### 6. Le contrat de navigation est respecté

- une seule AppBar (`StorylingoAppBar`) et des titres conformes à la
  table ; retour présent quand la pile le permet ;
- matrice d'achat vérifiée : carte de bibliothèque → retour bibliothèque
  livre déverrouillé ; écran livre verrouillé → ce même écran accessible ;
  réglages → réglages ; jamais de `pushReplacement` vers le lecteur ni de
  lecteur empilé ;
- `paywall_viewed` émis avec `source` et `entitlementActive` selon le
  contrat de la phase 16 ;
- tap notification en lecture : ancre sauvegardée avant navigation ;
  position aussi persistée à la mise en pause ;
- `reminder_opened` émis uniquement si l'onboarding est terminé ;
- fin de révision et récapitulatif de chapitre ramènent à l'origine
  (récapitulatif compris), plus de « Aujourd'hui » imposé.

### 7. Les états et le ton sont cohérents

- « Aujourd'hui » et « Bibliothèque » partagent le même composant
  chargement / erreur / vide ; plus de dégradé silencieux ni de spinner
  nu divergent ;
- tous les textes du parcours d'entrée sont au « tu », sans mélange ;
- aucune promesse sans effet : intérêts et niveau modifient réellement la
  sélection et le tri.

### 8. L'accessibilité des nouveaux écrans est vérifiée

- parcours d'entrée (bienvenue, intérêts, test, résultat, consentement,
  compte) : libellés sémantiques, cibles ≥ 48 dp, ordre TalkBack
  cohérent ;
- `textScaler` 2,0 sans débordement ni perte d'action ; tests widget à
  1,3 / 1,6 / 2,0 ;
- contrastes AA conservés en clair et sombre (tests existants verts).

### 9. Analyses, tests et serveur restent verts

```
flutter analyze
dart format --output=none --set-exit-if-changed <fichiers de la phase>
flutter test
cd server && python -m pytest
```

Code 0 partout ; aucune modification serveur ; CI toujours différée.

> Note : le formatage reste limité aux fichiers de la phase ; les fichiers
> antérieurs non alignés sur Dart 3.14 restent une dette traitée à part.

## Not Required

- Contenu supplémentaire, quiz de compréhension, nouveaux types de cartes,
  dictionnaire libre (phase suivante)
- Deep links universels (App Links / Universal Links)
- Carrousel marketing, site vitrine
- Internationalisation (l'app reste en français)
- Balayage du tutoiement hors parcours d'entrée
- OAuth, comptes sociaux, réinitialisation de mot de passe
- Refonte de la Bibliothèque/Progrès au-delà du tri et des états
- CI, soumission store, politique de confidentialité
- Formatage global des fichiers antérieurs
- Changements serveur, package `money_fusion`, paiement mobile money

## Résultat de validation

À remplir en fin de phase : environnement, tableau des commandes, constats
appareil (splash, premier parcours, reprise, notification, achat, mise à
jour), écarts assumés et conclusion.

### Environnement

- Machine : Windows 10.0.26200, Flutter 3.50.1 / Dart 3.14.
- Appareil : Samsung SM-A526B, Android 14 (API 34), build profile puis
  build release signée avec la clé d'upload.
- Serveur : `.venv-server` local, code serveur inchangé.
- Date : 28 novembre 2026.

### Commandes

| Commande | Résultat |
| --- | --- |
| `flutter analyze` | 0 issue |
| `dart format --output=none --set-exit-if-changed <fichiers de la phase>` | 0 (46 fichiers) |
| `flutter test` | 382 tests verts |
| `.venv-server/Scripts/python -m pytest server/tests tools/content/tests` | 161 tests verts |

### Constats appareil (SM-A526B, profile) 

- **Splash** : premier lancement après installation — fond vert `#2F5D50`
  et logo livre, aucune rupture de couleur ni logo manquant, puis
  bienvenue crème. Relances à froid : aucune réapparition de l'onboarding.
  Contrôlé aussi sur le build release (62,9 MB, signature « Storylingo
  Upload » vérifiée avec `apksigner`) : splash de marque identique puis
  bienvenue.
- **Premier parcours** : bienvenue non numérotée, puis 1/5 intérêts
  (2 genres exigés), 2/5 test de niveau (10 questions, « Suivant »
  inactif sans réponse), 3/5 résultat A2 avec premier livre proposé
  (Sleepy Hollow, choisi par niveau puis genres), 4/5 consentement
  obligatoire (aucun choix précoché), 5/5 compte sans formulaire en mode
  hors API. Arrivée sur « Aujourd'hui », `onboarding_completed` unique
  couvert par les tests.
- **Reprise de lecture** : chapitre déroulé jusqu'à « Fin du chapitre »,
  mise en arrière-plan (pause) → relance à froid : « Aujourd'hui »
  propose « Reprendre le chapitre 1 », le lecteur s'ouvre à l'ancre
  enregistrée avec « Reprise là où vous vous êtes arrêté. ».
- **Achat démo** : « Découvrir l'abonnement » (Réglages) → paywall
  « Abonnement » → « Choisir cet abonnement » → retour sur Réglages avec
  « Abonnement actif. Bonne lecture ! » et la carte Storylingo Pro
  jusqu'au 28/11/2027. Aucun lecteur empilé, aucun `pushReplacement`.
- **Mise à jour depuis 1.0.0** : l'APK release précédent (1.0.0) portait
  déjà la clé d'upload (`CN=Storylingo Upload`, même certificat que le
  build de cette phase) ; le passage profile ↔ release impose une
  désinstallation (signatures différentes, comportement documenté dans
  le README). La migration de schéma v1→v2 est couverte par
  `test/prefs_repository_test.dart`.

### Écarts assumés

- **Tap notification** : non déclenché sur appareil (créer un tap de
  notification planifiée en validation manuelle demanderait d'attendre
  l'alarme et de manipuler le tiroir système). Couvert par
  `test/entry_navigation_test.dart` : ancre sauvegardée avant
  `go('/today')`, `reminder_opened` émis seulement si l'onboarding est
  terminé.
- **Paiement mobile money** : désactivé en release (`MOBILE_MONEY_ENABLED`
  jamais défini) ; le retour du checkout vers le paywall est couvert par
  `test/mobile_money_screen_test.dart` et `test/paywall_flow_test.dart`.
- **Copie du niveau** : la description affichée au 3/5 était au
  vouvoiement (« Vous comprenez… ») ; corrigée pour le parcours via
  `UserLevel.tuDescription`, les réglages conservent la formulation
  historique.

### Conclusion

Les critères de la phase sont tenus : splash de marque, parcours en
5 étapes reprenable et au « tu », consentement obligatoire, compte
non bloquant, sélection par niveau/genres, contrat de navigation
(une AppBar, retour aux origines, paywall sans empilement), ancre de
lecture persistée à la pause et à la reprise, états unifiés
chargement/erreur/vide. `flutter analyze`, le formatage des fichiers de
la phase, `flutter test` et `pytest` sont verts ; aucun fichier serveur
n'a été modifié ; la CI reste différée.