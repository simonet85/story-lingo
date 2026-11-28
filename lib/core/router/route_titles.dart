/// Source unique des titres d'écran affichés par `StorylingoAppBar`.
abstract final class RouteTitles {
  static const today = 'Aujourd’hui';
  static const library = 'Bibliothèque';
  static const progress = 'Progrès';
  static const settings = 'Réglages';
  static const account = 'Compte';
  static const words = 'Ma liste de mots';
  static const review = 'Révision';
  static const paywall = 'Abonnement';
  static const mobileMoney = 'Paiement mobile money';
  static const reading = 'Lecture';

  static const Map<String, String> byLocation = {
    '/today': today,
    '/library': library,
    '/progress': progress,
    '/settings': settings,
    '/account': account,
    '/words': words,
    '/review': review,
    '/paywall': paywall,
    '/paywall/mobile-money': mobileMoney,
    '/read': reading,
  };

  static String? forLocation(String location) => byLocation[location];
}
