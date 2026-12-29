import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../strings.dart';

/// European piste colours, brightened in dark mode.
Color difficultyColor(Difficulty d, {required bool dark}) => switch (d) {
  Difficulty.novice => dark ? const Color(0xFF3CC46B) : const Color(0xFF16873C),
  Difficulty.easy => dark ? const Color(0xFF4A97FF) : const Color(0xFF1460D2),
  Difficulty.intermediate => dark ? const Color(0xFFFF5A52) : const Color(0xFFD42A2A),
  Difficulty.advanced || Difficulty.expert => const Color(0xFF111417),
  Difficulty.extreme ||
  Difficulty.freeride => dark ? const Color(0xFFFF9A3D) : const Color(0xFFC75A00),
  Difficulty.unknown => dark ? const Color(0xFF90A0AC) : const Color(0xFF66737D),
};

/// The rim around a piste: snow by day, night by night, but light around black
/// pistes in dark mode, which would vanish otherwise.
Color difficultyCasing(Difficulty d, {required bool dark}) => !dark
    ? const Color(0xFFFFFFFF)
    : d == Difficulty.advanced || d == Difficulty.expert
    ? const Color(0xFFDCE5EB)
    : const Color(0xFF0B1217);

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

String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
