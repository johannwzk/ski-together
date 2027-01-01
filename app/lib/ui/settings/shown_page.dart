import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/bottom_bar.dart';
import '../common/section.dart';
import '../services.dart';
import '../strings.dart';
import 'choice.dart';

/// All parts at once, or only the two numbers of the simple mode. Neither is chosen for whoever
/// has picked parts.
class ShownPreset extends StatelessWidget {
  const ShownPreset({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.services.settings;
    final hidden = context.settings.hidden;
    return Choice<int>(
      value: hidden.isEmpty
          ? 0
          : hidden.length == ShownPart.simple.length && context.simple
          ? 1
          : -1,
      options: {0: S.showEverything, 1: S.simpleMode},
      onChanged: (v) =>
          store.update(store.settings.value.copyWith(hidden: v == 0 ? const {} : ShownPart.simple)),
    );
  }
}

/// Every part with a switch.
class ShownPage extends StatelessWidget {
  const ShownPage({super.key});

  static const _numbers = [
    ShownPart.speed,
    ShownPart.distance,
    ShownPart.descent,
    ShownPart.steepness,
    ShownPart.altitude,
    ShownPart.time,
  ];
  static const _rest = [
    ShownPart.onMap,
    ShownPart.timeline,
    ShownPart.charts,
    ShownPart.fastest,
    ShownPart.bests,
  ];

  @override
  Widget build(BuildContext context) {
    final store = context.services.settings;
    Widget section(List<ShownPart> parts) => Section(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final part in parts)
              SwitchListTile(
                value: context.shows(part),
                onChanged: (on) {
                  final hidden = {...store.settings.value.hidden};
                  on ? hidden.remove(part) : hidden.add(part);
                  store.update(store.settings.value.copyWith(hidden: hidden));
                },
                title: Text(S.shownParts[part]!),
              ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(S.whatIsShown)),
      bottomNavigationBar: const DoneBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChoiceLabel(S.shownHint, text: S.shownKept),
                const ShownPreset(),
              ],
            ),
          ),
          section(_numbers),
          section(_rest),
        ],
      ),
    );
  }
}
