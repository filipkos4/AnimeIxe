import 'dart:ui' show PlatformDispatcher;

/// 1.3.0 app language (Settings → Language): 'auto' follows the
/// iPhone's language, 'hr' Croatian, 'en' English.
///
/// Strings are keyed by their English text, so a missing
/// translation simply shows English. Wrap any UI string in [t]:
/// `Text(t('Cancel'))`. Anime titles and synopses come from
/// AniList and are never translated.
class L10n {
  /// The effective language code: 'en' or 'hr'.
  static String code = 'en';

  /// Supported choices for the picker (setting value → label).
  static const List<(String, String)> choices = <(String, String)>[
    ('auto', 'Automatic'),
    ('hr', 'Hrvatski'),
    ('en', 'English'),
  ];

  /// Apply a stored setting ('auto' | 'hr' | 'en').
  static void apply(String setting) {
    if (setting == 'hr' || setting == 'en') {
      code = setting;
      return;
    }
    final String device =
        PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    // Croatian, plus the closely related Bosnian/Serbian/Montenegrin.
    code = const <String>{'hr', 'bs', 'sr', 'cnr'}.contains(device)
        ? 'hr'
        : 'en';
  }
}

/// Translate an English UI string into the current app language.
String t(String en) => L10n.code == 'hr' ? (_hr[en] ?? en) : en;

const Map<String, String> _hr = <String, String>{
  // Navigation.
  'Home': 'Početna',
  'Search': 'Traži',
  'Collection': 'Moja lista',
  'Downloads': 'Preuzeto',
  'Settings': 'Postavke',
  // Common.
  'Cancel': 'Odustani',
  'Clear All': 'Obriši sve',
  'Automatic': 'Automatski',
  'Language': 'Jezik',
  'Theme': 'Tema',
  'Dark': 'Tamna',
  'Light': 'Svijetla',
  'System': 'Sustav',
  'Accent color': 'Boja naglaska',
  'APPEARANCE': 'IZGLED',
  'The app restarts on the Home screen in the new language.':
      'Aplikacija se vraća na početnu stranicu na novom jeziku.',
  // Home.
  'START WATCHING': 'GLEDAJ',
  'Continue Watching': 'Nastavi gledati',
  'Airing Soon': 'Uskoro izlazi',
  'Movies': 'Filmovi',
  'NEWEST': 'NAJNOVIJE',
  'POPULAR': 'POPULARNO',
  'TRENDING': 'U TRENDU',
  'TOP RATED': 'NAJBOLJE',
  'All': 'Sve',
  'Notifications': 'Obavijesti',
  'No notifications yet': 'Još nema obavijesti',
  'Airing alerts': 'Obavijesti o epizodama',
  'Connect AniList to get airing alerts':
      'Poveži AniList za obavijesti o novim epizodama',
  'Airing alerts on — 15 min before each episode':
      'Obavijesti uključene — 15 min prije svake epizode',
  'Notifications are off — enable them in iOS Settings':
      'Obavijesti su isključene — uključi ih u postavkama iOS-a',
  'Clear Continue Watching?': 'Obrisati Nastavi gledati?',
  'This removes all your saved watch progress from the Home row.':
      'Ovo briše sav spremljeni napredak gledanja s početne stranice.',
  'Open Anime': 'Otvori anime',
  'Move to Watching': 'Premjesti u Gledam',
  'Move to Finished': 'Premjesti u Završeno',
  'Move to To Be Watched': 'Premjesti u Za gledanje',
  'Remove from list': 'Ukloni s liste',
  'Remove from Continue Watching': 'Ukloni iz Nastavi gledati',
  'Try another genre — there is nothing here yet.':
      'Probaj drugi žanr — ovdje još nema ničega.',
  'Nothing here yet': 'Ovdje još nema ničega',
  'Episode': 'Epizoda',
  'Resume': 'Nastavi',
  'left': 'preostalo',
  // Genres (AniList names).
  'Action': 'Akcija',
  'Adventure': 'Avantura',
  'Comedy': 'Komedija',
  'Drama': 'Drama',
  'Ecchi': 'Ecchi',
  'Fantasy': 'Fantazija',
  'Horror': 'Horor',
  'Mahou Shoujo': 'Mahou Shoujo',
  'Mecha': 'Mecha',
  'Music': 'Glazba',
  'Mystery': 'Misterij',
  'Psychological': 'Psihološki',
  'Romance': 'Romantika',
  'Sci-Fi': 'Znanstvena fantastika',
  'Slice of Life': 'Svakodnevica',
  'Sports': 'Sport',
  'Supernatural': 'Nadnaravno',
  'Thriller': 'Triler',
};
