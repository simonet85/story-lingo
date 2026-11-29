---
title: "Format des packs de contenu"
description: "Structure d'un pack Storylingo : manifeste, chapitres segmentés, vocabulaire et horodatage audio mot à mot."
section: tech
order: 1
---

# Format des packs de contenu

Un livre Storylingo est un **pack** autonome : un dossier sous
`assets/content/<id>/` contenant un manifeste, les chapitres JSON et les
audios. Le même format sert à l'embarqué et aux téléchargements serveur.

## Arborescence

```
assets/content/sleepy-hollow-a2/
├── manifest.json
├── chapters/
│   ├── chapter-01.json
│   ├── chapter-02.json
│   └── chapter-03.json
└── audio/
    ├── chapter-01.mp3
    ├── chapter-02.mp3
    └── chapter-03.mp3
```

## Le manifeste

`manifest.json` décrit le livre et ses chapitres :

```json
{
  "schemaVersion": 1,
  "packVersion": "1.4.0",
  "id": "sleepy-hollow-a2",
  "title": "The Legend of Sleepy Hollow",
  "titleFr": "La Légende de Sleepy Hollow",
  "author": "Washington Irving",
  "level": "a2",
  "descriptionFr": "…",
  "genres": ["mystery", "gothic"],
  "isFree": true,
  "chapters": [
    {
      "id": "chapter-01",
      "number": 1,
      "title": "A Quiet Valley",
      "asset": "assets/content/sleepy-hollow-a2/chapters/chapter-01.json",
      "estimatedMinutes": 6,
      "newWordCount": 20
    }
  ]
}
```

L'`id` suit le modèle `<slug>-<niveau>` (`level` vaut `a2`, `b1` ou `b2`).
`isFree` décide de l'accès : un pack gratuit se lit sans abonnement, un pack
payant exige un accès actif.

## Le chapitre

Un chapitre (schéma 2) est un texte **segmenté**, jamais une chaîne HTML :

- `paragraphs` : liste de paragraphes, chacun composé de `segments` ;
- un segment peut porter un `vocabId` : le mot est alors lié à une entrée de
  vocabulaire et cliquable dans le lecteur ;
- `vocabulary` : fiches (mot, phonétique, définition anglaise, traduction
  française, exemple, niveau CEFR) ;
- `audio` : fichier MP3, durée et liste de mots horodatés
  (`text`, `startMs`, `endMs`) pour le surlignage karaoké.

Le surlignage ne dépend pas d'une reconnaissance vocale côté client : le
manifeste fournit l'horodatage de chaque mot.

## Vérifier un pack

Le validateur rejoue les règles des modèles Flutter (segments, vocabulaire,
horodatage, audio) :

```bash
python tools/content/validate_packs.py
```

Il sort en erreur dès qu'un lien de vocabulaire est orphelin, qu'un mot
audio ne correspond pas au texte, ou qu'un fichier annoncé manque.

## Ajouter un livre

1. Créer le dossier du pack et son manifeste.
2. Écrire les chapitres segmentés et générer les audios.
3. Passer le validateur, puis publier côté serveur
   (`server/scripts/publish_pack.py`) ou déclarer le pack en embarqué.
4. Le catalogue de l'app se met à jour : rien d'autre à modifier côté
   client.