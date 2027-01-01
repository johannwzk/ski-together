import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app_api.dart';
import '../common/bottom_bar.dart';
import '../common/labeled.dart';
import '../common/name_field.dart';
import '../common/scale_legend.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../recording/issues.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'about_page.dart';
import 'backup_section.dart';
import 'choice.dart';
import 'color_picker.dart';
import 'hardest_piste.dart';
import 'how_page.dart';
import 'issue_row.dart';
import 'language_choice.dart';
import 'offline_map_section.dart';
import 'samsung.dart';
import 'shown_page.dart';
import 'ski_times_page.dart';

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: IconButton(
      tooltip: S.settings,
      onPressed: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
      icon: const Icon(Icons.settings_outlined, size: 28),
    ),
  );
}

/// Nothing in here has to be touched to use the app.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _name = TextEditingController(text: context.services.settings.settings.value.name);
  RecordingIssues? _issues;
  static final _version = PackageInfo.fromPlatform().then((i) => i.version);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _issues ??= RecordingIssues(context.services)..check();
  }

  @override
  void dispose() {
    _name.dispose();
    _issues?.dispose();
    super.dispose();
  }

  Future<void> _update(AppSettings Function(AppSettings) change) {
    final store = context.services.settings;
    return store.update(change(store.settings.value));
  }

  /// Empty is no name; the old one stays until something was typed.
  void _saveName() {
    final store = context.services.settings;
    if (_name.text.trim().isNotEmpty) saveName(store, _name.text);
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = context.settings;
    return Scaffold(
      appBar: AppBar(title: Text(S.settings)),
      bottomNavigationBar: const DoneBar(),
      body: ListView(
        children: [
          Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Focus(
                  onFocusChange: (focused) => focused ? null : _saveName(),
                  child: Labeled(
                    S.yourName,
                    child: NameField(controller: _name, onSubmitted: _saveName),
                  ),
                ),
                const SizedBox(height: 18),
                ChoiceLabel(S.yourColor),
                ColorPicker(
                  value: s.color,
                  onChanged: (v) => _update((s) => s.copyWith(color: v)),
                ),
              ],
            ),
          ),
          Section(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ChoiceLabel(S.whatIsShown, text: S.simpleModeText),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: ShownPreset(),
                  ),
                  _Link(S.chooseShown, () => _open(const ShownPage())),
                ],
              ),
            ),
          ),
          Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChoiceLabel(S.hardestPiste, text: S.hardestPisteText),
                const HardestPiste(),
                const SizedBox(height: 22),
                ChoiceLabel(S.appearance),
                Choice<ThemeChoice>(
                  value: s.theme,
                  options: S.themes,
                  onChanged: (v) => _update((s) => s.copyWith(theme: v)),
                ),
                const SizedBox(height: 22),
                ChoiceLabel(S.units),
                Choice<Units>(
                  value: s.units,
                  options: S.unitNames,
                  onChanged: (v) => _update((s) => s.copyWith(units: v)),
                ),
              ],
            ),
          ),
          Section(
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: s.slopeInPercent,
                    onChanged: (v) => _update((s) => s.copyWith(slopeInPercent: v)),
                    title: Text(S.slopeInPercent),
                    subtitle: Text(S.slopeInPercentText),
                  ),
                  const SizedBox(height: 14),
                  ChoiceLabel(S.steepnessColorsTitle, text: S.steepnessNote),
                  const SteepnessChooser(),
                ],
              ),
            ),
          ),
          Section(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  const SkiTimesTile(),
                  const LanguageTile(),
                  SwitchListTile(
                    value: s.joinShortBreaks,
                    onChanged: (v) => _update((s) => s.copyWith(joinShortBreaks: v)),
                    title: Text(S.joinShortBreaks),
                    subtitle: Text(S.joinShortBreaksText),
                  ),
                  SwitchListTile(
                    value: s.keepScreenOn,
                    onChanged: (v) => _update((s) => s.copyWith(keepScreenOn: v)),
                    title: Text(S.keepScreenOn),
                    subtitle: Text(S.keepScreenOnText),
                  ),
                  SwitchListTile(
                    value: s.shareLiftTimes,
                    onChanged: (v) => _update((s) => s.copyWith(shareLiftTimes: v)),
                    title: Text(S.shareLiftTimes),
                    subtitle: Text(S.shareLiftTimesText),
                  ),
                ],
              ),
            ),
          ),
          Section(
            title: S.reliability,
            child: _Reliability(issues: _issues!),
          ),
          const OfflineMapSection(),
          const BackupSection(),
          Section(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  _Link(S.howTitle, () => _open(const HowPage())),
                  _Link(S.about, () => _open(const AboutPage())),
                ],
              ),
            ),
          ),
          FutureBuilder(
            future: _version,
            builder: (context, version) => _Version(version.data ?? ''),
          ),
        ],
      ),
    );
  }
}

class _Reliability extends StatelessWidget {
  const _Reliability({required this.issues});

  final RecordingIssues issues;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: issues,
      builder: (context, _) {
        final open = [...issues.missing, ...issues.recommended];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (open.isEmpty) Text(S.reliabilityOk, style: text.bodyLarge),
            for (final issue in open) IssueRow(issue, onFix: () => issues.fix(issue)),
            const SamsungHint(),
          ],
        );
      },
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.title, this.onTap);

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 60,
    title: Text(title),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

/// A long press switches the demo day on and off.
class _Version extends StatelessWidget {
  const _Version(this.version);

  final String version;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onLongPress: () {
      final services = Services.of(context);
      showMessage(context, services.demo ? S.demoOff : S.demoOn);
      Navigator.pop(context);
      services.toggleDemo();
    },
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Text(
        S.version(version),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.soft),
      ),
    ),
  );
}
