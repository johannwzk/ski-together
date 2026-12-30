import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/section.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/friend_status.dart';
import 'emergency_calls.dart';
import 'hold_button.dart';
import 'on_the_way.dart';
import 'position_text.dart';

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
  late final _services = context.getInheritedWidgetOfExactType<Services>()!.services;
  StreamSubscription<TrackPoint>? _fixes;
  late final Timer _clock;
  TrackPoint? _fix;

  /// The phone keeps the place to itself.
  bool _refused = false;

  /// Whether [_fix] was new when it came. A phone that lies still may send no
  /// other, so it stays good.
  bool _current = false;

  /// A call that names a place further away than this is put right.
  static const _movedM = 30.0;

  @override
  void initState() {
    super.initState();
    _locate();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    unawaited(_fixes?.cancel());
    _clock.cancel();
    super.dispose();
  }

  void _locate() {
    unawaited(_fixes?.cancel());
    _fixes = _services.recorder.locate().listen(
      _onFix,
      onDone: () {
        if (mounted && _fix == null) setState(() => _refused = true);
      },
    );
  }

  void _onFix(TrackPoint fix) {
    _current = uiNow().difference(fix.time) < oldAfter;
    setState(() => _fix = fix);
    final help = _services.group.myHelp.value;
    if (help == null || help.ended || !_current) return;
    final told = help.place;
    if (told == null || distanceM(told, fix.geo) > _movedM) _call();
  }

  /// Rather no place than a wrong one: the friends still see where I was last.
  void _call() {
    final fix = _current ? _fix : null;
    unawaited(_services.group.callForHelp(fix?.geo, accuracy: fix?.accuracy));
  }

  Future<void> _allow() async {
    await _services.recorder.fixIssue(RecordingIssue.locationPermission);
    if (!mounted) return;
    setState(() => _refused = false);
    _locate();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.helpTitle)),
    body: ListView(
      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        Section(child: EmergencyCalls(at: _fix?.geo)),
        Section(title: S.helpPosition, child: _position(context)),
        _Friends(onCall: _call),
      ],
    ),
  );

  Widget _position(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fix = _fix;
    if (fix != null) {
      return PositionText(
        fix.geo,
        ele: fix.ele,
        accuracy: fix.accuracy,
        warning: uiNow().difference(fix.time) < oldAfter
            ? null
            : S.helpPositionOld(context.fmt.ago(fix.time)),
      );
    }
    if (!_refused) return Text(S.helpNoPosition, style: text.bodyLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(S.issueTitles[RecordingIssue.locationPermission]!, style: text.bodyLarge),
        OutlinedButton(onPressed: _allow, child: Text(S.fix)),
      ],
    );
  }
}

/// Tells the group, for as long as help is needed.
class _Friends extends StatelessWidget {
  const _Friends({required this.onCall});

  final VoidCallback onCall;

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
            children: help == null || help.ended
                ? [
                    HoldButton(label: S.helpHold, color: context.colors.danger, onHeld: onCall),
                    Text(S.helpFriendsText),
                  ]
                : [
                    _Told(help),
                    // The time the server gave it, like those of the messages.
                    OnTheWay(
                      group.view.value.others,
                      since: group.view.value.me?.help?.at ?? help.at,
                    ),
                    OutlinedButton(onPressed: group.endHelp, child: Text(S.helpOver)),
                  ],
          ),
        );
      },
    );
  }
}

/// Whether the friends have heard it.
class _Told extends StatelessWidget {
  const _Told(this.help);

  final MyHelp help;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sent = help.sentAt;
    final time = sent == null ? '' : context.fmt.time(sent);
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(
            sent == null ? Icons.cloud_off_rounded : Icons.check_circle_rounded,
            color: sent == null ? c.danger : c.ink,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              sent == null
                  ? S.helpSending
                  : help.place == null
                  ? S.helpSentNoPlace(time)
                  : S.helpSent(time),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}
