import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../help/help_page.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_message.dart';
import 'tell_errors.dart';

/// One tap tells the whole group, without typing.
class MessageSheet extends StatefulWidget {
  const MessageSheet({super.key, required this.me});

  /// Own position; null when the friends may not see it.
  final GeoPoint? me;

  @override
  State<MessageSheet> createState() => _MessageSheetState();
}

class _MessageSheetState extends State<MessageSheet> {
  /// On its way to the server; until then no other can be sent.
  MessageKind? _sending;

  Future<void> _send(MessageKind kind) async {
    if (_sending != null) return;
    setState(() => _sending = kind);
    final group = context.services.group;
    final where = kind == MessageKind.comeToMe ? widget.me : null;
    final sent = await tellErrors(context, () => group.sendMessage(kind, where: where));
    if (!mounted) return;
    setState(() => _sending = null);
    if (!sent) return;
    showMessage(context, S.messageSent);
    // By now it may be closed, with something else in its place.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final danger = context.colors.danger;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(S.messageTitle),
        for (final kind in MessageKind.values)
          // Nobody can come to a place that the phone does not know.
          if (kind != MessageKind.comeToMe || widget.me != null)
            _Line(
              messageIcon(kind),
              S.messages[kind]!,
              busy: kind == _sending,
              onTap: _sending == null ? () => _send(kind) : null,
            ),
        const Divider(height: 20),
        _Line(
          Icons.sos_rounded,
          S.helpTitle,
          color: danger,
          onTap: () {
            Navigator.pop(context);
            openHelp(context);
          },
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, {required this.onTap, this.color, this.busy = false});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final Color? color;
  final bool busy;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 62,
    leading: Icon(icon, size: 28, color: color),
    title: Text(text, style: Theme.of(context).textTheme.titleMedium!.copyWith(color: color)),
    trailing: busy
        ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3))
        : null,
    onTap: onTap,
  );
}
