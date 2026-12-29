import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/busy_button.dart';
import '../common/labeled.dart';
import '../common/name_field.dart';
import '../common/sheets.dart';
import '../config.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Who plans in the afternoon means the next day.
bool get _startsTomorrow => uiNow().toLocal().hour >= 15;

/// The end of a group that lasts for [days] ski days: four in the morning after
/// the last one, when nobody skis any more.
DateTime groupEnd(int days) {
  final now = uiNow().toLocal();
  return DateTime(now.year, now.month, now.day + days + (_startsTomorrow ? 1 : 0), 4);
}

/// Everything is filled in, so that one tap makes a group for a week: long enough
/// for a holiday, and nobody is seen unless they record. The server
/// is a quiet line for those who run their own.
class CreateGroupSheet extends StatefulWidget {
  const CreateGroupSheet({super.key});

  @override
  State<CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<CreateGroupSheet> {
  late final AppSettings _me = context.services.settings.settings.value;
  late final bool _askName = _me.name.isEmpty;
  final _myName = TextEditingController();
  late final _name = TextEditingController(text: _askName ? '' : S.groupOf(_me.name));
  late final _server = TextEditingController(
    text: _me.lastServer.isEmpty ? defaultServer : _me.lastServer,
  );
  final _code = TextEditingController();
  int _days = 7;
  bool _editServer = false;
  ServerInfo? _info;
  Uri? _checked;
  String? _nameError;
  String? _serverError;
  String? _codeError;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Early, so that a code is asked for before the button is pressed.
    if (_checked == null) _checkServer(quiet: true);
  }

  @override
  void dispose() {
    for (final c in [_myName, _name, _server, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Asks the server who it is, once per address.
  Future<bool> _checkServer({bool quiet = false}) async {
    final uri = parseServer(_server.text);
    if (uri == null) {
      setState(() {
        _serverError = S.serverInvalid;
        _editServer = true;
      });
      return false;
    }
    if (uri == _checked && _info != null) return true;
    _checked = uri;
    try {
      final info = await context.services.group.serverInfo(uri);
      if (!mounted || uri != _checked) return false;
      setState(() {
        _info = info;
        _serverError = null;
      });
      return true;
    } on GroupException catch (e) {
      if (mounted && !quiet) {
        setState(
          () => _editServer ? _serverError = S.groupError(e.code) : _error = S.groupError(e.code),
        );
      }
      return false;
    }
  }

  Future<void> _create() async {
    setState(() {
      _error = null;
      _codeError = null;
      _nameError = _askName && _myName.text.trim().isEmpty ? S.nameMissing : null;
    });
    final services = context.services;
    if (_nameError != null || !await _checkServer()) return;
    final needsCode = _info!.createCodeRequired;
    if (needsCode && _code.text.trim().isEmpty) {
      if (mounted) setState(() => _codeError = S.createCodeHelp);
      return;
    }
    try {
      if (_askName) await saveName(services.settings, _myName.text);
      final typed = _name.text.trim();
      await services.group.create(
        server: _checked!,
        groupName: typed.isEmpty ? S.groupOf(services.settings.settings.value.name) : typed,
        expiresAt: groupEnd(_days),
        createCode: needsCode ? _code.text.trim() : null,
      );
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
      return;
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final end = groupEnd(_days);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(S.createGroup),
        if (_askName) ...[
          NameField(controller: _myName, error: _nameError),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 40,
          decoration: const InputDecoration(hintText: S.groupName, counterText: ''),
        ),
        const SizedBox(height: 18),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final n in const [1, 3, 7])
              ButtonSegment(
                value: n,
                label: Text(
                  n > 1
                      ? S.durationDays(n)
                      : _startsTomorrow
                      ? S.durationTomorrow
                      : S.durationToday,
                  maxLines: 1,
                ),
              ),
          ],
          selected: {_days},
          onSelectionChanged: (s) => setState(() => _days = s.first),
        ),
        const SizedBox(height: 8),
        Text(S.groupLasts(fmt.lastNight(end)), style: Theme.of(context).textTheme.bodySmall),
        if (_info?.createCodeRequired ?? false) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autocorrect: false,
            decoration: InputDecoration(
              hintText: S.createCode,
              helperText: S.createCodeHelp,
              helperMaxLines: 3,
              errorText: _codeError,
              errorMaxLines: 3,
            ),
          ),
        ],
        if (_editServer) ...[const SizedBox(height: 16), _serverField()],
        const SizedBox(height: 20),
        ErrorNote(_error),
        BusyButton(label: S.createGroup, onPressed: _create),
        if (!_editServer) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => setState(() => _editServer = true),
            child: Text(
              S.otherServer,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.soft),
            ),
          ),
        ],
      ],
    );
  }

  Widget _serverField() => Labeled(
    S.server,
    child: TextField(
      controller: _server,
      keyboardType: TextInputType.url,
      autocorrect: false,
      onChanged: (_) => setState(() {
        _info = null;
        _serverError = null;
      }),
      onEditingComplete: () {
        FocusScope.of(context).unfocus();
        _checkServer();
      },
      decoration: InputDecoration(
        hintText: S.serverHint,
        helperText: _info == null ? S.serverHelp : S.serverFound(_info!.name),
        errorText: _serverError,
        errorMaxLines: 3,
      ),
    ),
  );
}
