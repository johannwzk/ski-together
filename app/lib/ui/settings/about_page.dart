import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../common/bottom_bar.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../strings.dart';

/// Opens [url] in the app it belongs to; [failed] says what to do when there is none.
Future<void> openLink(BuildContext context, String url, {String? failed}) async {
  final opened = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  ).onError((_, _) => false);
  if (!opened && context.mounted) showMessage(context, failed ?? S.linkFailed);
}

/// Who made the maps, and the licences.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.aboutTitle)),
    bottomNavigationBar: const DoneBar(),
    body: ListView(
      children: [
        Section(child: Text(S.aboutText, style: Theme.of(context).textTheme.bodyLarge)),
        Section(
          title: S.aboutData,
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (final (name, text, url) in S.dataSources)
                  ListTile(
                    title: Text(name),
                    subtitle: Text(text),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () => openLink(context, url),
                  ),
              ],
            ),
          ),
        ),
        Section(
          child: OutlinedButton(
            onPressed: () => showLicensePage(context: context, applicationName: S.appName),
            child: Text(S.aboutLicenses),
          ),
        ),
      ],
    ),
  );
}
