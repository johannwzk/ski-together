import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/app_mark.dart';
import '../common/name_field.dart';
import '../common/sheets.dart';
import '../recording/issues.dart';
import '../recording/prepare_sheet.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/enter_group.dart';
import '../together/join_group_sheet.dart';
import '../together/join_invite.dart';

/// The very first screen: one question. Opened by an invite it asks only
/// whether to join. Everything else is asked when it is needed.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.issues});

  final RecordingIssues issues;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool _friends = false;

  Future<void> _finish() {
    final store = context.services.settings;
    return store.update(store.settings.value.copyWith(onboardingDone: true));
  }

  /// To the map, and there the phone gets ready.
  Future<void> _finishAndPrepare() async {
    final navigator = Navigator.of(context);
    await _finish();
    if (navigator.mounted) await offerPrepare(navigator.context, widget.issues);
  }

  void _answered(bool joined) {
    context.services.group.pendingInvite.value = null;
    if (joined) _finishAndPrepare();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_friends,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => _friends = false);
    },
    child: Scaffold(
      backgroundColor: context.colors.surface,
      body: SafeArea(
        child: ValueListenableBuilder<Invite?>(
          valueListenable: context.services.group.pendingInvite,
          builder: (context, invite, _) => _Centered(
            child: invite != null
                ? JoinInvite(key: ValueKey(invite), invite: invite, onDone: _answered)
                : _friends
                ? _Friends(issues: widget.issues, onReady: _finish)
                : _Choice(
                    onSolo: _finishAndPrepare,
                    onFriends: () => setState(() => _friends = true),
                  ),
          ),
        ),
      ),
    ),
  );
}

/// Content at the lower end, where the thumb is; scrolls when it has to.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 44),
        child: IntrinsicHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 12,
                children: [
                  const AppMark(size: 36),
                  Text(S.appName, style: Theme.of(context).textTheme.titleLarge),
                ],
              ),
              const Spacer(),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.onSolo, required this.onFriends});

  final VoidCallback onSolo;
  final VoidCallback onFriends;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.welcome, style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 28),
        _BigChoice(
          icon: Icons.person_rounded,
          title: S.solo,
          text: S.soloText,
          fill: c.sunken,
          ink: c.ink,
          onTap: onSolo,
        ),
        const SizedBox(height: 14),
        _BigChoice(
          icon: Icons.groups_rounded,
          title: S.withFriends,
          text: S.withFriendsText,
          fill: SkiColors.go,
          ink: SkiColors.onGo,
          onTap: onFriends,
        ),
      ],
    );
  }
}

class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.icon,
    required this.title,
    required this.text,
    required this.fill,
    required this.ink,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String text;
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
          child: Row(
            children: [
              Icon(icon, size: 44, color: ink),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: style.headlineSmall!.copyWith(color: ink)),
                    const SizedBox(height: 2),
                    Text(text, style: style.bodyLarge!.copyWith(color: ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name, then a new group or that of a friend.
class _Friends extends StatefulWidget {
  const _Friends({required this.issues, required this.onReady});

  final RecordingIssues issues;
  final VoidCallback onReady;

  @override
  State<_Friends> createState() => _FriendsState();
}

class _FriendsState extends State<_Friends> {
  late final _name = TextEditingController(text: context.services.settings.settings.value.name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _saveName() async {
    final missing = _name.text.trim().isEmpty;
    setState(() => _error = missing ? S.nameMissing : null);
    if (missing) return false;
    FocusScope.of(context).unfocus();
    await saveName(context.services.settings, _name.text);
    return mounted;
  }

  Future<void> _create() async {
    if (await _saveName() && mounted) {
      await createGroup(context, widget.issues, onCreated: widget.onReady);
    }
  }

  Future<void> _join() async {
    if (await _saveName() && mounted) {
      await showSkiSheet<void>(context, (_) => const JoinGroupSheet());
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(S.friendsName, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 18),
      NameField(controller: _name, error: _error, autofocus: true),
      const SizedBox(height: 22),
      FilledButton(onPressed: _create, child: const Text(S.createGroup)),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: _join, child: const Text(S.joinGroup)),
    ],
  );
}
