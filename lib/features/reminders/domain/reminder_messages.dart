abstract final class ReminderMessages {
  static const List<String> all = [
    'Un chapitre vous attend : sept minutes suffisent.',
    'Reprenez l’histoire là où vous l’avez laissée.',
    'Votre prochain chapitre est prêt, à votre rythme.',
  ];

  /// Rotates the three messages by local calendar day, without randomness.
  static String forDate(DateTime date) {
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(2024)).inDays;
    return all[days % all.length];
  }
}
