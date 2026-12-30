import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../strings.dart';

/// One line for each friend who is coming.
class OnTheWay extends StatelessWidget {
  const OnTheWay(this.coming, {super.key});

  final List<Member> coming;

  @override
  Widget build(BuildContext context) => Column(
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

/// Who of [members] has said that they are coming after a call for help.
List<Member> onMyWay(Iterable<Member> members, DateTime since) => [
  for (final m in members)
    if (saysOnMyWay(m, since)) m,
];

bool saysOnMyWay(Member? member, DateTime since) {
  final message = member?.message;
  return message?.kind == MessageKind.onMyWay && !message!.at.isBefore(since);
}
