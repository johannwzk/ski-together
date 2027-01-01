import 'geo.dart';
import 'heights.dart';

/// Lift types as named by OpenSkiMap.
enum LiftType {
  chairLift('chair_lift'),
  gondola('gondola'),
  cableCar('cable_car'),
  mixedLift('mixed_lift'),
  funicular('funicular'),
  railway('railway'),
  dragLift('drag_lift'),
  tBar('t-bar'),
  jBar('j-bar'),
  platter('platter'),
  ropeTow('rope_tow'),
  magicCarpet('magic_carpet'),
  other('other');

  const LiftType(this.code);
  final String code;

  /// Whether people can also ride down. Nobody does on a drag lift.
  bool get carriesDown => switch (this) {
    chairLift || gondola || cableCar || mixedLift || funicular || railway => true,
    _ => false,
  };

  static LiftType parse(String? code) =>
      values.firstWhere((t) => t.code == code, orElse: () => other);
}

/// Piste difficulty, ordered from easiest to hardest. The European colours are
/// novice green, easy blue, intermediate red, advanced/expert black.
enum Difficulty {
  novice,
  easy,
  intermediate,
  advanced,
  expert,
  extreme,
  freeride,
  unknown;

  static Difficulty parse(String? code) =>
      values.firstWhere((d) => d.name == code, orElse: () => unknown);
}

/// A lift. [line] always runs from the bottom to the top station, except for
/// lifts without a clear uphill direction.
class Lift {
  const Lift({
    required this.id,
    required this.type,
    required this.line,
    this.name,
    this.ref,
    this.durationS,
    this.capacityPerHour,
    this.occupancy,
    this.twoWay = false,
    this.areaIds = const [],
  });

  final String id;
  final LiftType type;
  final List<GeoPoint> line;
  final String? name;
  final String? ref;

  /// Ride time from the map data, seconds. Often missing.
  final int? durationS;
  final int? capacityPerHour;
  final int? occupancy;

  /// True when people also ride it down.
  final bool twoWay;
  final List<String> areaIds;

  GeoPoint get bottom => line.first;
  GeoPoint get top => line.last;
  double? get verticalM =>
      bottom.ele == null || top.ele == null ? null : top.ele! - bottom.ele!;
}

/// "L'Itinéraire" alone is the name of a blue piste in Châtel. Without a
/// lookbehind, which Safari only knows since 16.4.
final _skiRouteName = RegExp(
  r"s(k|ch)i[ -]?route|(?:^|[^'’]|[^l]['’])itin[ée]raire|itinerario",
  caseSensitive: false,
);

/// A piste (or marked ski route). [line] runs downhill.
class Piste {
  const Piste({
    required this.id,
    required this.difficulty,
    required this.line,
    this.name,
    this.ref,
    this.grooming,
    this.isArea = false,
    this.areaIds = const [],
    this.profile = const [],
    this.profileStepM = 25,
  });

  final String id;
  final Difficulty difficulty;
  final List<GeoPoint> line;
  final String? name;
  final String? ref;
  final String? grooming;

  /// True when the map draws this piste as a polygon; [line] is then its outline
  /// and must not be used for routing or length.
  final bool isArea;
  final List<String> areaIds;

  /// Elevations every [profileStepM] metres along the line, when known.
  final List<double> profile;
  final double profileStepM;

  /// What it takes to ski it: a colour promises a groomed piste, and without
  /// grooming, or when its name says so, this is a ski route, whatever its colour.
  Difficulty get skiedAs => isUngroomed || _namedSkiRoute ? Difficulty.freeride : difficulty;

  /// Whether the map says that it is not groomed. It is silent about many ski routes.
  bool get isUngroomed => grooming == 'backcountry' || grooming == 'mogul';

  /// A stretch with several numbers is shared with a groomed piste. Green ones are
  /// easy links: Trysil calls its signposted ways "Skiroute 7".
  bool get _namedSkiRoute =>
      name != null &&
      difficulty != Difficulty.novice &&
      _skiRouteName.hasMatch(name!) &&
      refs.length < 2;

  /// The numbers of a stretch that several pistes share, like "30, 32".
  List<String> get refs => [
    for (final r in ref?.split(RegExp('[,;/]')) ?? const <String>[])
      if (r.trim().isNotEmpty) r.trim(),
  ];
}

/// Kinds of [SkiPlace], best place for a longer break first.
enum PlaceKind {
  /// A staffed mountain hut.
  hut,
  restaurant,
  cafe,
  bar,
  toilets;

  static PlaceKind? parse(String? code) => values.where((k) => k.name == code).firstOrNull;
}

/// Somewhere to take a break, on or beside the pistes.
class SkiPlace {
  const SkiPlace({required this.id, required this.kind, required this.point, this.name});

  final String id;
  final PlaceKind kind;

  /// With an elevation that is right to a few tens of metres.
  final GeoPoint point;

  /// Missing for most toilets and a few others.
  final String? name;
}

class SkiArea {
  const SkiArea({required this.id, required this.name, required this.center, this.country});

  final String id;
  final String name;
  final GeoPoint center;

  /// ISO 3166-1 alpha-2, when known.
  final String? country;
}

/// All lifts and pistes of the region the phone has loaded.
class SkiMap {
  SkiMap({
    required this.areas,
    required this.lifts,
    required this.pistes,
    this.places = const [],
    this.heights = Heights.none,
  });

  final List<SkiArea> areas;
  final List<Lift> lifts;
  final List<Piste> pistes;

  /// Huts and the like. Empty where the map data has none, see tool/map_data.
  final List<SkiPlace> places;

  /// Heights of the ground, as far as they are loaded. They tell how steep a run is.
  final Heights heights;

  late final Map<String, Lift> liftById = {for (final l in lifts) l.id: l};
  late final Map<String, Piste> pisteById = {for (final p in pistes) p.id: p};

  bool get isEmpty => lifts.isEmpty && pistes.isEmpty;

  static SkiMap empty() => SkiMap(areas: const [], lifts: const [], pistes: const []);
}
