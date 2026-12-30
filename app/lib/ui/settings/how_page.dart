import 'package:material_ui/material_ui.dart';

import '../common/bottom_bar.dart';
import '../common/section.dart';
import '../config.dart';
import '../strings.dart';
import 'about_page.dart';

/// For the curious: what is stored, who sees what, and how to host it oneself.
class HowPage extends StatelessWidget {
  const HowPage({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(S.howTitle)),
      bottomNavigationBar: const DoneBar(),
      body: ListView(
        children: [
          for (final (title, body) in S.how)
            Section(
              title: title,
              child: Text(body, style: text.bodyLarge),
            ),
          Section(
            title: S.howServer,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(S.howServerText, style: text.bodyLarge),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: () => openLink(context, projectUrl),
                  child: Text(S.howServerOpen),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
