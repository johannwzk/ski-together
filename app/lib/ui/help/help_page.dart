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
import 'patrol_calls.dart';
import 'position_text.dart';

const _route = RouteSettings(name: 'help');

Future<void> openHelp(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(settings: _route, builder: (_) => const HelpPage()));

/// Closes what lies on top, but not the page itself if it is already open.
void returnToHelp(BuildContext context) {
  var open = false;
  Navigator.of(context).popUntil((route) {
    open = route.settings.name == _route.name;
    return open || route.isFirst;
  });
  if (!open) unawaited(openHelp(context));
}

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
    unawaited(_services.patrols.refresh());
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
    if (help == null || help.ended || help.lost || !_current) return;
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
  Widget build(BuildContext context) {
    final fix = _fix;
    final here = fix == null ? null : (geo: fix.geo, time: _current ? uiNow() : fix.time);
    return Scaffold(
      appBar: AppBar(title: Text(S.helpTitle)),
      body: ListView(
        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Section(
            child: EmergencyCalls(
              at: _current ? fix?.geo : null,
              patrol: here,
              patrolWarning: fix == null || _current
                  ? null
                  : S.patrolOld(context.fmt.ago(fix.time)),
            ),
          ),
          Section(title: S.helpPosition, child: _position(context)),
          _Friends(onCall: _call),
          if (here != null) PatrolNotes(place: here),
        ],
      ),
    );
  }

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
    final AppServices(:group, :recorder) = context.services;
    return ListenableBuilder(
      listenable: Listenable.merge([group.view, group.myHelp, recorder.runs]),
      builder: (context, _) {
        final help = group.myHelp.value;
        final out = help != null && !help.ended;
        final view = group.view.value;
        final canTell = (view.group?.canMessage ?? false) && view.others.isNotEmpty;
        if (!canTell && !out) return const SizedBox();
        return Section(
          title: S.helpFriends,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: help != null && help.lost
                ? [
                    _Headline(S.helpLost, icon: Icons.cloud_off_rounded, bad: true),
                    Text(S.helpLostText, style: Theme.of(context).textTheme.bodyLarge),
                    OutlinedButton(onPressed: group.endHelp, child: Text(S.close)),
                  ]
                : !out
                ? [
                    HoldButton(label: S.helpHold, color: context.colors.danger, onHeld: onCall),
                    Text(S.helpFriendsText),
                  ]
                : [
                    // The time the server gave it, like those of the messages.
                    _Told(
                      help,
                      coming: onMyWay(view.others, view.me?.help?.at ?? help.at),
                      goesOn: recorder.runs.value,
                    ),
                    OutlinedButton(onPressed: group.endHelp, child: Text(S.helpOver)),
                  ],
          ),
        );
      },
    );
  }
}

/// What is known of the call, and no more: sent is not yet heard.
class _Told extends StatelessWidget {
  const _Told(this.help, {required this.coming, required this.goesOn});

  final MyHelp help;

  /// Who has answered.
  final List<Member> coming;

  /// Whether the phone sends the call and where I am without this page. Null while
  /// that is not known.
  final bool? goesOn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sent = help.sentAt;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (sent == null)
            _Headline(S.helpNotSent, icon: Icons.cloud_off_rounded, bad: true)
          else
            _Headline(S.helpSent(context.fmt.time(sent)), icon: Icons.done_rounded),
          if (sent == null) ...[
            if (goesOn != null)
              Text(goesOn! ? S.helpNotSentText : S.helpNotSentKeepOpen, style: text.bodyLarge),
          ] else if (coming.isEmpty)
            Text(S.helpNoAnswer, style: text.bodyLarge)
          else
            OnTheWay(coming),
          if (sent != null && help.place == null)
            Text(goesOn ?? true ? S.helpNoPlaceYet : S.helpNoPlaceSent, style: text.bodyLarge)
          else if (sent != null && goesOn == false)
            Text(S.helpMoveKeepOpen, style: text.bodyLarge),
        ],
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline(this.text, {required this.icon, this.bad = false});

  final String text;
  final IconData icon;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Icon(icon, color: bad ? c.danger : c.ink, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleLarge!.copyWith(color: bad ? c.danger : null),
          ),
        ),
      ],
    );
  }
}
