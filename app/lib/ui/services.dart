import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'format.dart';

final _groomed = Expando<SkiMap>();

/// The same one every time, as a map draws again only for a new one.
SkiMap _withoutSkiRoutes(SkiMap map) => _groomed[map] ??= SkiMap(
  areas: map.areas,
  lifts: map.lifts,
  pistes: [
    for (final p in map.pistes)
      if (p.skiedAs != Difficulty.freeride) p,
  ],
  places: map.places,
);

/// Hands the services down to every screen.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.services,
    required this.demo,
    required this.toggleDemo,
    required super.child,
  });

  final AppServices services;

  /// True while the invented demo day is shown instead of real data.
  final bool demo;
  final VoidCallback toggleDemo;

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>()!;

  @override
  bool updateShouldNotify(Services old) => old.services != services || old.demo != demo;
}

/// The settings of the moment, so that units rebuild where they are used.
class SettingsScope extends InheritedWidget {
  const SettingsScope({super.key, required this.settings, required super.child});

  final AppSettings settings;

  @override
  bool updateShouldNotify(SettingsScope old) => old.settings != settings;
}

extension ServicesContext on BuildContext {
  AppServices get services => Services.of(this).services;
  AppSettings get settings =>
      dependOnInheritedWidgetOfExactType<SettingsScope>()?.settings ?? const AppSettings();

  /// Whether somebody wants to see [part]. Every screen asks here.
  bool shows(ShownPart part) => !settings.hidden.contains(part);

  /// Whether there is so little to show that it is shown large.
  bool get simple => settings.simple;

  /// The hardest piste that is not pale on the map; null when none is.
  Difficulty? get hardestShown => settings.fadeHarder ? settings.maxDifficulty : null;

  /// [map] as it is drawn: without the ski routes for whoever has switched them off.
  SkiMap shownMap(SkiMap map) => settings.showSkiRoutes ? map : _withoutSkiRoutes(map);

  Fmt get fmt => Fmt(
    settings.units,
    use24h: MediaQuery.maybeAlwaysUse24HourFormatOf(this) ?? true,
    slopeInPercent: settings.slopeInPercent,
  );
}
