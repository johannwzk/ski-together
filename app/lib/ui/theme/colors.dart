import 'package:material_ui/material_ui.dart';

/// The app's own colours: ink on snow, and yellow for skiing.
///
/// All text pairs reach at least 4.5:1, most of them 7:1, because the screen is
/// read in bright sun.
@immutable
class SkiColors extends ThemeExtension<SkiColors> {
  const SkiColors({
    required this.page,
    required this.surface,
    required this.sunken,
    required this.ink,
    required this.soft,
    required this.line,
    required this.run,
    required this.lift,
    required this.rest,
    required this.warnFill,
    required this.warnInk,
    required this.danger,
    required this.header,
  });

  static const light = SkiColors(
    page: Color(0xFFF1F4F7),
    surface: Color(0xFFFFFFFF),
    sunken: Color(0xFFE6EBF0),
    ink: Color(0xFF0E1A24),
    soft: Color(0xFF46545F),
    line: Color(0xFFD3DBE1),
    run: Color(0xFFF5A300),
    lift: Color(0xFF5B6B78),
    rest: Color(0xFFC3CDD5),
    warnFill: Color(0xFFFFE9B8),
    warnInk: Color(0xFF3D2A00),
    danger: Color(0xFFB3261E),
    header: Color(0xFF12324D),
  );

  static const dark = SkiColors(
    page: Color(0xFF0B1217),
    surface: Color(0xFF131D24),
    sunken: Color(0xFF1F2B34),
    ink: Color(0xFFF2F6F8),
    soft: Color(0xFFAFBDC7),
    line: Color(0xFF2B3943),
    run: Color(0xFFFFC233),
    lift: Color(0xFF8798A5),
    rest: Color(0xFF3B4A55),
    warnFill: Color(0xFF4A3600),
    warnInk: Color(0xFFFFE3A3),
    danger: Color(0xFFFF9A8F),
    header: Color(0xFF1A3D5A),
  );

  /// For everything that stands on [header]: light on night blue in both modes.
  SkiColors get onHeader => SkiColors(
    page: header,
    surface: header,
    sunken: const Color(0xFF2A5070),
    ink: Colors.white,
    soft: const Color(0xFFC9DAE8),
    line: const Color(0xFF39607F),
    run: dark.run,
    lift: const Color(0xFF9DB4C6),
    rest: const Color(0xFF4A6E8B),
    warnFill: dark.warnFill,
    warnInk: dark.warnInk,
    danger: dark.danger,
    header: header,
  );

  /// Signal yellow of the start button, the same in both modes.
  static const go = Color(0xFFFFC800);
  static const onGo = Color(0xFF0E1A24);

  final Color page;
  final Color surface;

  /// Slightly set back from [surface]: fields, unselected choices, tracks of bars.
  final Color sunken;
  final Color ink;
  final Color soft;
  final Color line;
  final Color run;
  final Color lift;
  final Color rest;
  final Color warnFill;
  final Color warnInk;
  final Color danger;

  /// The night sky above the snow: headers with the title of a screen.
  final Color header;

  @override
  SkiColors copyWith() => this;

  @override
  SkiColors lerp(SkiColors? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Colours people can pick. None of them looks like a piste colour, so a friend
/// is never mistaken for a run on the map.
const memberColors = <int>[
  0x7C3AED,
  0xD6249F,
  0xF26B00,
  0x008C95,
  0x8D5524,
  0xF2B705,
  0x5C7A00,
  0x1E88E5,
];

Color memberColor(int rgb) => Color(0xFF000000 | rgb);

/// Black or white, whichever reads better on [background].
Color inkOn(Color background) =>
    background.computeLuminance() > 0.32 ? const Color(0xFF0E1A24) : Colors.white;

extension SkiColorsContext on BuildContext {
  SkiColors get colors => Theme.of(this).extension<SkiColors>()!;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
