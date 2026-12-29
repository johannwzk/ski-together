import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../help/help_page.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'tell_errors.dart';

/// What each message looks like in a list and beside a friend.
IconData messageIcon(MessageKind kind) => switch (kind) {
  MessageKind.waiting => Icons.hourglass_bottom_rounded,
  MessageKind.onBreak => Icons.free_breakfast_outlined,
  MessageKind.goingOn => Icons.downhill_skiing_rounded,
  MessageKind.comeToMe => Icons.place_outlined,
  MessageKind.onMyWay => Icons.directions_run_rounded,
};

/// One tap tells the whole group, without typing.
class MessageSheet extends StatelessWidget {
  const MessageSheet({super.key, required this.me});

  final GeoPoint? me;

  Future<void> _send(BuildContext context, MessageKind kind) async {
    final group = context.services.group;
    if (!await tellErrors(context, () => group.sendMessage(kind, where: me))) return;
    if (!context.mounted) return;
    showMessage(context, S.messageSent);
    Navigator.pop(context);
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
          if (kind != MessageKind.comeToMe || me != null)
            _Line(
              messageIcon(kind),
              S.messages[kind]!,
              onTap: () => _send(context, kind),
            ),
        const Divider(height: 20),
        _Line(
          Icons.sos_rounded,
          S.iNeedHelp,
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
  const _Line(this.icon, this.text, {required this.onTap, this.color});

  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 62,
    leading: Icon(icon, size: 28, color: color),
    title: Text(text, style: Theme.of(context).textTheme.titleMedium!.copyWith(color: color)),
    onTap: onTap,
  );
}
