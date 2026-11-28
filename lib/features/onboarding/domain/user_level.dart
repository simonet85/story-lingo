enum UserLevel {
  a2(
    id: 'a2',
    shortLabel: 'A2',
    label: 'A2 — Élémentaire',
    description:
        'Vous comprenez les phrases courantes et les histoires simples.',
    tuDescription:
        'Tu comprends les phrases courantes et les histoires simples.',
  ),
  b1(
    id: 'b1',
    shortLabel: 'B1',
    label: 'B1 — Intermédiaire',
    description:
        'Vous suivez une intrigue et les idées principales d’un récit.',
    tuDescription: 'Tu suis une intrigue et les idées principales d’un récit.',
  ),
  b2(
    id: 'b2',
    shortLabel: 'B2',
    label: 'B2 — Avancé',
    description:
        'Vous lisez avec aisance des textes nuancés et des tournures '
        'idiomatiques.',
    tuDescription:
        'Tu lis avec aisance des textes nuancés et des tournures '
        'idiomatiques.',
  );

  const UserLevel({
    required this.id,
    required this.shortLabel,
    required this.label,
    required this.description,
    required this.tuDescription,
  });

  final String id;
  final String shortLabel;
  final String label;
  final String description;

  /// Same meaning as [description], phrased for the “tu” entry flow.
  final String tuDescription;

  static UserLevel fromId(String? id) {
    for (final level in values) {
      if (level.id == id) return level;
    }
    return a2;
  }
}
