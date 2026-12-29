import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/name_field.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';

/// "Join this group?" with one button, and one field for whoever has no name
/// yet. Fills a sheet, or the first screen when the app was opened by an invite.
class JoinInvite extends StatefulWidget {
  const JoinInvite({super.key, required this.invite, required this.onDone});

  final Invite invite;

  /// Joined or turned down.
  final void Function(bool joined) onDone;

  @override
  State<JoinInvite> createState() => _JoinInviteState();
}

class _JoinInviteState extends State<JoinInvite> {
  final _name = TextEditingController();
  late final bool _askName = context.services.settings.settings.value.name.isEmpty;
  InvitePreview? _preview;
  String? _nameError;
  String? _error;

  /// The group has ended, or the link is not complete.
  bool _over = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final preview = await context.services.group.preview(widget.invite);
      if (mounted) setState(() => _preview = preview);
    } on GroupException catch (e) {
      if (!mounted) return;
      setState(() => e.code == 'not_found' ? _over = true : _error = S.groupError(e.code));
    }
  }

  Future<void> _retry() async {
    setState(() => _error = null);
    await _load();
  }

  Future<void> _join() async {
    setState(() {
      _error = null;
      _nameError = _askName && _name.text.trim().isEmpty ? S.nameMissing : null;
    });
    if (_nameError != null) return;
    final services = context.services;
    try {
      if (_askName) await saveName(services.settings, _name.text);
      await services.group.join(widget.invite);
      if (mounted) widget.onDone(true);
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_over) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(S.inviteOver, text: S.inviteOverText),
          FilledButton(onPressed: () => widget.onDone(false), child: Text(S.close)),
        ],
      );
    }
    final fmt = context.fmt;
    final preview = _preview;
    final old = context.services.group.view.value.group;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          preview == null ? S.joinConfirmTitle : S.joinNamed(preview.groupName),
          text: preview == null
              ? null
              : S.joinConfirmText(preview.memberCount, fmt.lastNight(preview.expiresAt)),
        ),
        if (preview == null && _error == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (preview != null) ...[
          if (_askName) ...[
            NameField(controller: _name, error: _nameError, onSubmitted: _join),
            const SizedBox(height: 16),
          ],
          Text(S.joinConfirmNote, style: Theme.of(context).textTheme.bodyMedium),
          if (old != null) ...[
            const SizedBox(height: 10),
            Text(S.joinLeavesOld(old.name), style: Theme.of(context).textTheme.titleSmall),
          ],
          const SizedBox(height: 20),
        ],
        ErrorNote(_error),
        if (preview != null)
          BusyButton(label: S.join, onPressed: _join)
        else if (_error != null)
          BusyButton(label: S.tryAgain, onPressed: _retry),
        const SizedBox(height: 6),
        TextButton(onPressed: () => widget.onDone(false), child: Text(S.notNow)),
      ],
    );
  }
}
