import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../format.dart';
import '../strings.dart';

/// European piste colours, brightened in dark mode. Calm enough for a whole ski
/// area at once, yet clearly blue, red and black in the sun.
Color difficultyColor(Difficulty d, {required bool dark}) => switch (d) {
  Difficulty.novice => dark ? const Color(0xFF52B878) : const Color(0xFF2F9156),
  Difficulty.easy => dark ? const Color(0xFF5D9FEA) : const Color(0xFF2C6FC7),
  Difficulty.intermediate => dark ? const Color(0xFFEE6A64) : const Color(0xFFCE3F45),
  Difficulty.advanced || Difficulty.expert => const Color(0xFF1D2328),
  Difficulty.extreme ||
  Difficulty.freeride => dark ? const Color(0xFFD9995A) : const Color(0xFFB97A3C),
  Difficulty.unknown => dark ? const Color(0xFF90A0AC) : const Color(0xFF7A8791),
};

/// The rim around a piste: snow by day, night by night, but light around black
/// pistes in dark mode, which would vanish otherwise.
Color difficultyCasing(Difficulty d, {required bool dark}) => !dark
    ? const Color(0xFFFFFFFF)
    : d == Difficulty.advanced || d == Difficulty.expert
    ? const Color(0xFFDCE5EB)
    : const Color(0xFF0B1217);

/// For words about a piste. Black ones would be unreadable at night.
Color pisteInk(Difficulty d, {required bool dark}) =>
    dark && (d == Difficulty.advanced || d == Difficulty.expert)
    ? difficultyCasing(d, dark: true)
    : difficultyColor(d, dark: dark);

/// All of it for the map.
PisteColors pisteColors(Difficulty d, {required bool dark}) => (
  color: hex(difficultyColor(d, dark: dark)),
  casing: hex(difficultyCasing(d, dark: dark)),
  ink: hex(pisteInk(d, dark: dark)),
);

/// Colours that flow into each other along a scale of values.
class ColorScale {
  const ColorScale(this.at, this.light, this.dark, {required this.fine});

  /// The value of each colour, ascending.
  final List<double> at;
  final List<Color> light;
  final List<Color> dark;

  /// Values closer than this share a shade, so that lines can be drawn in pieces.
  final double fine;

  /// Number of the shade of [value].
  int shadeOf(double value) => ((value.clamp(at.first, at.last) - at.first) / fine).round();

  Color shade(int number, {required bool dark}) {
    final value = at.first + number * fine, colors = dark ? this.dark : light;
    final i = at.indexWhere((v) => value < v);
    if (i <= 0) return i == 0 ? colors.first : colors.last;
    return Color.lerp(colors[i - 1], colors[i], (value - at[i - 1]) / (at[i] - at[i - 1]))!;
  }

  Color of(double value, {required bool dark}) => shade(shadeOf(value), dark: dark);
}

/// Degrees. Blue pistes are mostly below 14°, red ones below 22°.
const _degrees = [5.0, 12.0, 19.0, 26.0, 35.0];

ColorScale steepnessScale(SteepnessColors colors) => switch (colors) {
  SteepnessColors.greenToRed => const ColorScale(
    _degrees,
    [Color(0xFF3FA65A), Color(0xFFE2BE2A), Color(0xFFEE8A2A), Color(0xFFD63C34), Color(0xFF7D1626)],
    [Color(0xFF4DBD6C), Color(0xFFEFD34A), Color(0xFFF79A45), Color(0xFFF2574C), Color(0xFFB92A44)],
    fine: 1,
  ),
  SteepnessColors.blueToRed => const ColorScale(
    _degrees,
    [Color(0xFF2C6FB5), Color(0xFF7DB6D3), Color(0xFFEFCB4C), Color(0xFFE8742F), Color(0xFF9E1220)],
    [Color(0xFF3F86D0), Color(0xFF8CC7E2), Color(0xFFF7DA6A), Color(0xFFF58A45), Color(0xFFD02B38)],
    fine: 1,
  ),
  SteepnessColors.yellowToViolet => const ColorScale(
    _degrees,
    [Color(0xFFF2CB45), Color(0xFFF09A2E), Color(0xFFDD4B3E), Color(0xFFA62A78), Color(0xFF4F1C7E)],
    [Color(0xFFFFE07A), Color(0xFFFFAE52), Color(0xFFF36A62), Color(0xFFCF57AE), Color(0xFF9566F0)],
    fine: 1,
  ),
  SteepnessColors.blues => const ColorScale(
    _degrees,
    [Color(0xFF9AD6DC), Color(0xFF55AFC3), Color(0xFF2A7DA6), Color(0xFF1F4E84), Color(0xFF141F4A)],
    [Color(0xFF2A6B82), Color(0xFF3B98A9), Color(0xFF70C3C2), Color(0xFFB4E3D9), Color(0xFFF4FFFA)],
    fine: 1,
  ),
  SteepnessColors.grayToRed => const ColorScale(
    _degrees,
    [Color(0xFFA9B5BD), Color(0xFF9AA3AA), Color(0xFFC98F84), Color(0xFFD2453F), Color(0xFF86101F)],
    [Color(0xFF5B6B77), Color(0xFF74828C), Color(0xFFBE8A80), Color(0xFFF0605A), Color(0xFFFF2F45)],
    fine: 1,
  ),
};

/// Metres per second, coloured at 10, 30, 45, 60, 75 and 90 km/h.
const speedScale = ColorScale(
  [2.778, 8.333, 12.5, 16.667, 20.833, 25],
  [
    Color(0xFFFFD23F),
    Color(0xFFFBA524),
    Color(0xFFF26B21),
    Color(0xFFD8344A),
    Color(0xFFA31D72),
    Color(0xFF5B1A86),
  ],
  [
    Color(0xFFFFE07A),
    Color(0xFFFFB84D),
    Color(0xFFFF8A4A),
    Color(0xFFF2607A),
    Color(0xFFD14FB0),
    Color(0xFFA873FF),
  ],
  fine: 0.7,
);

String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Values sorted into a few steps, each with its own colour. Steps are easier
/// to tell apart on a thin line in bright sun than a smooth ramp.
class ColorSteps {
  const ColorSteps(this.limits, this.light, this.dark);

  /// Upper limits of all steps but the last.
  final List<double> limits;
  final List<Color> light;
  final List<Color> dark;

  int stepOf(double value) {
    final i = limits.indexWhere((l) => value < l);
    return i < 0 ? limits.length : i;
  }

  List<Color> colors({required bool dark}) => dark ? this.dark : light;
}

/// Cool and in one direction. On purpose not the yellow-orange-red-violet of
/// avalanche maps, which this must not be mistaken for.
const steepnessSteps = ColorSteps(
  [8, 13, 18, 23, 28],
  [
    Color(0xFFA9DDE0),
    Color(0xFF6BBFCB),
    Color(0xFF3796B2),
    Color(0xFF216D99),
    Color(0xFF1C457C),
    Color(0xFF141F4A),
  ],
  [
    Color(0xFF235B70),
    Color(0xFF2C8096),
    Color(0xFF45A9B4),
    Color(0xFF80CCC8),
    Color(0xFFBCE7DC),
    Color(0xFFF4FFFA),
  ],
);

/// Metres per second: 20, 35, 50, 65 and 80 km/h.
const speedSteps = ColorSteps(
  [5.556, 9.722, 13.889, 18.056, 22.222],
  [
    Color(0xFFFFD23F),
    Color(0xFFFBA524),
    Color(0xFFF26B21),
    Color(0xFFD8344A),
    Color(0xFFA31D72),
    Color(0xFF5B1A86),
  ],
  [
    Color(0xFFFFE07A),
    Color(0xFFFFB84D),
    Color(0xFFFF8A4A),
    Color(0xFFF2607A),
    Color(0xFFD14FB0),
    Color(0xFFA873FF),
  ],
);

List<String> stepLabels(ColorSteps steps, Fmt fmt) {
  final limits = [
    for (final l in steps.limits)
      identical(steps, speedSteps) ? fmt.speedValue(l).round().toString() : l.round().toString(),
  ];
  return ['0', ...limits];
}

String stepUnit(ColorSteps steps, Fmt fmt) =>
    identical(steps, speedSteps) ? fmt.speedUnit : S.degrees;
