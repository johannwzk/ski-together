import 'dart:ui' show Locale;

import '../app_api.dart';
import 'route/route_strings.dart';
import 'strings.dart';
import 'translations/de.dart';
import 'translations/fr.dart';
import 'translations/it.dart';
import 'translations/nl.dart';

/// The languages of the app. A new one is a file in `translations/` and a line here.
enum Language {
  de('Deutsch', TextsDe(), RouteTextsDe()),
  en('English', Texts(), RouteTexts()),
  fr('Français', TextsFr(), RouteTextsFr()),
  it('Italiano', TextsIt(), RouteTextsIt()),
  nl('Nederlands', TextsNl(), RouteTextsNl());

  const Language(this.ownName, this.texts, this.routeTexts);

  /// What people who speak it call it.
  final String ownName;
  final Texts texts;
  final RouteTexts routeTexts;

  Locale get locale => Locale(name);

  /// The first language of the phone's list that the app speaks, else English.
  static Language ofPhone(List<Locale> preferred) =>
      preferred.map((l) => ofCode(l.languageCode)).nonNulls.firstOrNull ?? en;

  static Language? ofCode(String? code) => values.where((l) => l.name == code).firstOrNull;

  /// What was chosen in the settings, else what the phone speaks.
  static Language of(AppSettings settings, List<Locale> preferred) =>
      ofCode(settings.language) ?? ofPhone(preferred);
}

/// The language in use. Every isolate has its own.
Language language = Language.en;
