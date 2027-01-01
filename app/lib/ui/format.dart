import 'dart:math' as math;

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'clock.dart';
import 'strings.dart';

/// A number and its unit, kept apart so the unit can be set smaller.
class Measure {
  const Measure(this.value, [this.unit = '']);

  static const none = Measure('–');

  final String value;
  final String unit;

  @override
  String toString() => unit.isEmpty
      ? value
      : unit == '°' || unit == '%'
      ? '$value$unit'
      : '$value\u00A0$unit';
}

/// "1.2", or "1,2" where people write a comma.
String decimal(double v, int digits) => v.toStringAsFixed(digits).replaceFirst('.', S.decimalPoint);

/// Short facts on one line. Where it is too long it breaks between two of them, never between a
/// number and its unit, nor inside "km/h".
String facts(Iterable<Object> parts) => parts
    .map(
      (p) =>
          _number.hasMatch('$p') ? '$p'.replaceAll(' ', '\u00a0').replaceAll('/', '/\u2060') : '$p',
    )
    .join('  ·  ');
final _number = RegExp(r'^\d');

/// Turns the metric values inside the app into text.
class Fmt {
  const Fmt(this.units, {this.use24h = true, this.slopeInPercent = false});

  final Units units;
  final bool use24h;
  final bool slopeInPercent;

  bool get _metric => units == Units.metric;
  static const _feet = 3.28084;
  static const _miles = 1 / 1609.344;

  String get speedUnit => _metric ? 'km/h' : 'mph';
  double speedValue(double ms) => ms * (_metric ? 3.6 : 2.236936);
  double eleValue(double m) => _metric ? m : m * _feet;
  String get eleUnit => _metric ? 'm' : 'ft';
  double farValue(double m) => _metric ? m / 1000 : m * _miles;
  String get farUnit => _metric ? 'km' : 'mi';

  Measure speed(double? ms, {int decimals = 0}) =>
      ms == null ? Measure.none : Measure(decimal(speedValue(ms), decimals), speedUnit);

  /// Altitudes and vertical metres.
  Measure ele(double? m) =>
      m == null ? Measure.none : Measure(_grouped(eleValue(m).round()), eleUnit);

  /// "47.08312": to about a metre, as precise as a phone gets.
  String degrees(double d) => decimal(d, 5);

  /// Short lengths in metres, long ones in kilometres.
  Measure distance(double? m) {
    if (m == null) return Measure.none;
    final short = _metric ? m : m * _feet;
    if (short < 1000) return Measure('${short.round()}', eleUnit);
    return far(m);
  }

  Measure far(double? m) {
    if (m == null) return Measure.none;
    final v = farValue(m);
    return Measure(decimal(v, v >= 100 ? 0 : 1), farUnit);
  }

  Measure count(int n) => Measure('$n');

  String get slopeUnit => slopeInPercent ? '%' : '°';

  /// Metres down on 100 m ahead are percent, so 45° are 100%.
  double slopeValue(double deg) => slopeInPercent ? math.tan(deg * math.pi / 180) * 100 : deg;

  /// And back from what is shown.
  double slopeDeg(num shown) =>
      slopeInPercent ? math.atan(shown / 100) * 180 / math.pi : shown.toDouble();

  Measure slope(double? deg) =>
      deg == null ? Measure.none : Measure('${slopeValue(deg.abs()).round()}', slopeUnit);

  /// The same in the other unit.
  Measure otherSlope(double deg) =>
      Fmt(units, use24h: use24h, slopeInPercent: !slopeInPercent).slope(deg);

  /// "4:05 h" from an hour on, "12 min" from a minute on, else seconds.
  Measure duration(Duration d) {
    if (d.inMinutes >= 60) {
      return Measure('${d.inHours}:${_two(d.inMinutes % 60)}', 'h');
    }
    if (d.inSeconds >= 60 || d == Duration.zero) return Measure('${d.inMinutes}', 'min');
    return Measure('${d.inSeconds}', 's');
  }

  /// "7:40 min", exact to the second.
  Measure exact(Duration d) => d.inSeconds < 60
      ? Measure('${d.inSeconds}', 's')
      : Measure('${d.inMinutes}:${_two(d.inSeconds % 60)}', 'min');

  /// Never "in 0 min", and hours from an hour on.
  String minutes(Duration d) {
    final m = (d.inSeconds / 60).round();
    if (m >= 60) return '${duration(Duration(minutes: m))}';
    return m < 1 ? S.lessThanAMinute : '$m min';
  }

  /// Minutes as a large number, "~" when they are only [about] right.
  Measure minutesLeft(Duration d, {bool about = false}) {
    final m = (d.inSeconds / 60).round();
    return Measure(m < 1 ? '<1' : '${about ? '~' : ''}$m', 'min');
  }

  String ago(DateTime t) {
    final d = uiNow().difference(t);
    if (d.inSeconds < 60) return S.justNow;
    if (d.inMinutes < 60) return S.ago('${d.inMinutes} min');
    if (d.inHours < 24) return S.ago('${d.inHours} h');
    return S.daysAgo(d.inDays);
  }

  String time(DateTime t) {
    final l = t.toLocal();
    if (use24h) return '${l.hour}:${_two(l.minute)}';
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    return '$h:${_two(l.minute)} ${l.hour < 12 ? 'am' : 'pm'}';
  }

  /// The night a group ends at [t]: "tonight", "Tuesday night", or the date when
  /// it is further away.
  String lastNight(DateTime t) {
    // The hours after midnight belong to the evening before.
    DateTime dayOf(DateTime t) {
      final l = t.toLocal().subtract(const Duration(hours: 5));
      return DateTime.utc(l.year, l.month, l.day);
    }

    final day = dayOf(t);
    return switch (day.difference(dayOf(uiNow())).inDays) {
      <= 0 => S.tonight,
      1 => S.tomorrowNight,
      < 7 => S.weekdayNight(day.weekday),
      _ => date(DateTime(day.year, day.month, day.day)),
    };
  }

  /// "Sat, 16 January", with the year when it is not the current one.
  String date(DateTime t) {
    final l = t.toLocal();
    return S.date(l, withYear: l.year != uiNow().toLocal().year);
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Thin spaces, which read the same in every country.
  static String _grouped(int n) {
    if (n.abs() < 10000) return '$n';
    final s = '$n';
    return '${s.substring(0, s.length - 3)}\u2009${s.substring(s.length - 3)}';
  }
}

extension FeatureNames on SkiMap {
  String? featureTitle(String? id) {
    final lift = liftById[id];
    if (lift != null) return liftTitle(lift);
    final piste = pisteById[id];
    return piste == null ? null : pisteTitle(piste);
  }
}

/// Next to a time there is little room: "Maximilian" for "Maximilian von Hohenfels".
String shortName(String name) {
  const most = 12;
  if (name.length <= most) return name;
  final first = name.split(' ').first;
  return first.length <= most ? first : '${first.characters.take(most - 1)}…';
}

final _onlyDate = RegExp(r'^\d{4}-\d\d-\d\d$');

/// The date stands beside it anyway, so a day named after it is called by its place.
String dayTitle(SessionSummary day) =>
    _onlyDate.hasMatch(day.name.trim()) ? day.areaName ?? S.skiDay : day.name;

String liftTitle(Lift lift, {Texts? texts}) =>
    lift.name ?? lift.ref ?? (texts ?? S).liftTypes[lift.type]!;

String placeTitle(SkiPlace place, {Texts? texts}) =>
    place.name ?? (texts ?? S).placeKinds[place.kind]!;

/// "Piste 31" when it has a number, else its name.
String pisteTitle(Piste piste, {Texts? texts}) => _pisteTitle(piste.ref, piste.name, texts ?? S);

String rideTitle(PisteRide ride) => _pisteTitle(ride.ref, ride.name, S);

String _pisteTitle(String? ref, String? name, Texts texts) =>
    ref != null ? texts.pisteNumber(ref) : name ?? texts.unnamedPiste;
