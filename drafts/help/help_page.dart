import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/section.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'hold_button.dart';

Future<void> openHelp(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HelpPage()));

/// Somebody is hurt. The numbers to call come first, then what they will ask
/// for, and only then the friends.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  late final _fixes = context.getInheritedWidgetOfExactType<Services>()!.services.recorder.locate();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.helpTitle)),
    body: StreamBuilder(
      stream: _fixes,
      builder: (context, fix) => ListView(
        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Section(child: _Numbers(at: fix.data?.geo)),
          Section(title: S.helpPosition, child: _Position(fix.data)),
          _Friends(fix.data),
        ],
      ),
    ),
  );
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.at});

  final GeoPoint? at;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final (i, number) in emergencyNumbers(at).indexed)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: i == 0 ? context.colors.danger : null,
              foregroundColor: i == 0 ? context.colors.surface : null,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            ),
            onPressed: () => openLink(context, 'tel:${number.number}'),
            child: Row(
              children: [
                const Icon(Icons.call_rounded, size: 30),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(S.call(number.number), style: text.headlineSmall!.copyWith(color: null)),
                      Text(S.emergencyNumber(number.kind)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Large enough to read out with cold fingers.
class _Position extends StatelessWidget {
  const _Position(this.fix);

  final TrackPoint? fix;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fmt = context.fmt;
    final fix = this.fix;
    if (fix == null) return Text(S.helpNoPosition, style: text.bodyLarge);
    final old = uiNow().difference(fix.time) > const Duration(minutes: 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in [
          fix.lat < 0 ? S.south(fmt.degrees(-fix.lat)) : S.north(fmt.degrees(fix.lat)),
          fix.lon < 0 ? S.west(fmt.degrees(-fix.lon)) : S.east(fmt.degrees(fix.lon)),
        ])
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(line, style: text.headlineMedium),
          ),
        const SizedBox(height: 6),
        if (fix.ele case final ele?) Text(S.helpHeight('${fmt.height(ele)}'), style: text.bodyLarge),
        if (fix.accuracy case final m?)
          Text(S.helpAccuracy('${fmt.height(m)}'), style: text.bodyLarge),
        if (old)
          Text(
            S.helpPositionOld(fmt.ago(fix.time)),
            style: text.bodyLarge!.copyWith(color: context.colors.danger),
          ),
      ],
    );
  }
}

/// Tells the group, for as long as help is needed.
class _Friends extends StatelessWidget {
  const _Friends(this.fix);

  final TrackPoint? fix;

  @override
  Widget build(BuildContext context) {
    final group = context.services.group;
    return ListenableBuilder(
      listenable: Listenable.merge([group.view, group.myHelp]),
      builder: (context, _) {
        final help = group.myHelp.value;
        final canTell = group.view.value.group?.canMessage ?? false;
        if (!canTell && help == null) return const SizedBox();
        return Section(
          title: S.helpFriends,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: help == null || help.over
                ? [
                    HoldButton(
                      label: S.helpHold,
                      color: context.colors.danger,
                      onHeld: () => group.callForHelp(fix?.geo, fix?.accuracy),
                    ),
                    Text(S.helpFriendsText),
                  ]
                : [
                    _Told(help),
                    OutlinedButton(onPressed: group.endHelp, child: Text(S.helpOver)),
                  ],
          ),
        );
      },
    );
  }
}

class _Told extends StatelessWidget {
  const _Told(this.help);

  final MyHelp help;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        Icon(
          help.sent ? Icons.check_circle_rounded : Icons.cloud_off_rounded,
          color: help.sent ? context.colors.ink : context.colors.danger,
          size: 30,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            help.sent ? S.helpSent(context.fmt.time(help.at)) : S.helpSending,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    ),
  );
}
