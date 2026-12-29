import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/labeled.dart';
import '../common/name_field.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../recording/issues.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/layers_sheet.dart';
import 'about_page.dart';
import 'color_picker.dart';
import 'how_page.dart';
import 'offline_map_section.dart';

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
      appBar: AppBar(title: const Text(S.settings)),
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
                _Label(S.yourColor),
                ColorPicker(
                  value: s.color,
                  onChanged: (v) => _update((s) => s.copyWith(color: v)),
                ),
              ],
            ),
          ),
          Section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Label(S.hardestPiste, S.hardestPisteText),
                _Choice<Difficulty>(
                  value: s.maxDifficulty,
                  options: S.difficultyColors,
                  icon: (d) => DifficultyMark(d),
                  onChanged: (v) => _update((s) => s.copyWith(maxDifficulty: v)),
                ),
                const SizedBox(height: 22),
                _Label(S.appearance),
                _Choice<ThemeChoice>(
                  value: s.theme,
                  options: S.themes,
                  onChanged: (v) => _update((s) => s.copyWith(theme: v)),
                ),
                const SizedBox(height: 22),
                _Label(S.units),
                _Choice<Units>(
                  value: s.units,
                  options: S.unitNames,
                  onChanged: (v) => _update((s) => s.copyWith(units: v)),
                ),
              ],
            ),
          ),
          Section(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SwitchListTile(
                    value: s.keepScreenOn,
                    onChanged: (v) => _update((s) => s.copyWith(keepScreenOn: v)),
                    title: const Text(S.keepScreenOn),
                    subtitle: const Text(S.keepScreenOnText),
                  ),
                  SwitchListTile(
                    value: s.shareLiftTimes,
                    onChanged: (v) => _update((s) => s.copyWith(shareLiftTimes: v)),
                    title: const Text(S.shareLiftTimes),
                    subtitle: const Text(S.shareLiftTimesText),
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

class _Label extends StatelessWidget {
  const _Label(this.title, [this.text]);

  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        if (text != null) Text(text!, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({required this.value, required this.options, required this.onChanged, this.icon});

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final Widget Function(T)? icon;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    style: icon == null
        ? null
        : const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12))),
    segments: [
      for (final MapEntry(:key, value: label) in options.entries)
        ButtonSegment(
          value: key,
          label: icon == null
              ? Text(label, maxLines: 1, softWrap: false)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    // The ring keeps a black mark visible on the dark selection.
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: CircleBorder(
                          side: BorderSide(
                            color: key == value ? context.colors.surface : Colors.transparent,
                            width: 2,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          ),
                        ),
                      ),
                      child: icon!(key),
                    ),
                    Text(label, maxLines: 1, softWrap: false),
                  ],
                ),
        ),
    ],
    selected: {if (options.containsKey(value)) value},
    emptySelectionAllowed: true,
    onSelectionChanged: (s) => s.isEmpty ? null : onChanged(s.first),
  );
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
            for (final issue in open)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(S.issueTitles[issue]!, style: text.titleSmall),
                          Text(S.issueTexts[issue]!, style: text.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(onPressed: () => issues.fix(issue), child: const Text(S.fix)),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text(S.samsungTitle, style: text.titleSmall),
            Text(S.samsungText, style: text.bodySmall),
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
