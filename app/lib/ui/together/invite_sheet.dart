import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';

/// A QR code large enough to scan from the next seat on the lift.
class InviteSheet extends StatelessWidget {
  const InviteSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final invite = context.services.group.invite;
    if (invite == null) return const SheetHeader(S.inviteTitle, text: S.connecting);
    final link = invite.link.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(S.inviteTitle, text: S.inviteText),
        FilledButton.icon(
          onPressed: () => SharePlus.instance.share(ShareParams(text: S.inviteMessage(link))),
          icon: const Icon(Icons.share_outlined),
          label: const Text(S.inviteShare),
        ),
        const SizedBox(height: 18),
        Center(
          child: Container(
            // Dark on white in both modes, or many cameras cannot read it.
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            padding: const EdgeInsets.all(12),
            child: QrImageView(
              data: link,
              size: 260,
              semanticsLabel: S.inviteTitle,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: link));
            if (!context.mounted) return;
            Navigator.pop(context);
            showMessage(context, S.copied);
          },
          icon: const Icon(Icons.copy_rounded),
          label: const Text(S.inviteCopy),
        ),
      ],
    );
  }
}
