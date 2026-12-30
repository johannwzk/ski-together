import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../strings.dart';

/// Who of [members] has said that they are coming after a call for help.
class OnTheWay extends StatelessWidget {
  const OnTheWay(this.members, {super.key, required this.since});

  final Iterable<Member> members;
  final DateTime since;

  @override
  Widget build(BuildContext context) {
    final coming = [
      for (final m in members)
        if (saysOnMyWay(m, since)) m,
    ];
    if (coming.isEmpty) return const SizedBox();
    return Column(
      spacing: 8,
      children: [
        for (final m in coming)
          Row(
            children: [
              Avatar(name: m.name, color: m.color, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  S.noticeMessage(m.name, MessageKind.onMyWay),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

bool saysOnMyWay(Member? member, DateTime since) {
  final message = member?.message;
  return message?.kind == MessageKind.onMyWay && !message!.at.isBefore(since);
}
