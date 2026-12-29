import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'scan_page.dart';

/// Joining by QR code or by a pasted link. Both lead to the same question,
/// which the app asks for every invite, see `ConfirmInviteSheet`.
class JoinGroupSheet extends StatefulWidget {
  const JoinGroupSheet({super.key});

  @override
  State<JoinGroupSheet> createState() => _JoinGroupSheetState();
}

class _JoinGroupSheetState extends State<JoinGroupSheet> {
  final _link = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _use(Invite invite) {
    final pending = context.services.group.pendingInvite;
    Navigator.pop(context);
    pending.value = invite;
  }

  Future<void> _scan() async {
    final invite = await Navigator.push(
      context,
      MaterialPageRoute<Invite>(builder: (_) => const ScanPage()),
    );
    if (invite != null && mounted) _use(invite);
  }

  void _submit() {
    final invite = Invite.parse(_link.text);
    if (invite == null) return setState(() => _error = S.joinInvalid);
    _use(invite);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeader(S.joinGroup),
      FilledButton.icon(
        onPressed: _scan,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text(S.joinScan),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          spacing: 12,
          children: [
            const Expanded(child: Divider()),
            Text(S.joinOr, style: TextStyle(color: context.colors.soft)),
            const Expanded(child: Divider()),
          ],
        ),
      ),
      TextField(
        controller: _link,
        keyboardType: TextInputType.url,
        autocorrect: false,
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: S.joinPaste,
          hintText: S.joinLinkHint,
          errorText: _error,
        ),
      ),
      const SizedBox(height: 14),
      OutlinedButton(
        onPressed: _link.text.trim().isEmpty ? null : _submit,
        child: const Text(S.next),
      ),
    ],
  );
}
