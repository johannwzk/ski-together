import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../strings.dart';
import '../theme/colors.dart';
import 'crown.dart';

/// First letters of up to two words, as shown in the circles on the map.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.characters.take(2).toString();
  return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

/// A person's coloured circle, the same as on the map, with a crown for who leads the group.
/// [faded] marks old positions.
class Avatar extends StatelessWidget {
  const Avatar(this.member, {super.key, this.size = 44, this.faded = false});

  final Member member;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final own = memberColor(member.color);
    final fill = faded ? context.colors.rest : own;
    final circle = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: faded ? Border.all(color: own, width: 3) : null,
      ),
      child: Text(
        initialsOf(member.name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: faded ? context.colors.ink : inkOn(fill),
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
        ),
      ),
    );
    if (!member.admin) return circle;
    return Semantics(
      label: S.admin,
      child: CustomPaint(foregroundPainter: const CrownPainter(), child: circle),
    );
  }
}
