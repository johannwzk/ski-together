import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_api.dart';
import 'common/sheets.dart';
import 'demo/demo_services.dart';
import 'language.dart';
import 'onboarding/welcome_page.dart';
import 'recording/issues.dart';
import 'recording/prepare_sheet.dart';
import 'services.dart';
import 'shell.dart';
import 'strings.dart';
import 'theme/theme.dart';
import 'together/join_invite.dart';

/// The app around the screens: theme, demo day, invites and the screen lock.
class SkiApp extends StatefulWidget {
  const SkiApp({super.key, required this.services, this.demo});

  final AppServices services;

  /// Starts with this invented day instead of the real data.
  final DemoWorld? demo;

  @override
  State<SkiApp> createState() => _SkiAppState();
}

class _SkiAppState extends State<SkiApp> {
  late DemoWorld? _demo = widget.demo;

  @override
  void dispose() {
    _demo?.close();
    super.dispose();
  }

  void _toggleDemo() => setState(() {
    if (_demo case final running?) {
      running.close();
      _demo = null;
    } else {
      final chosen = widget.services.settings.settings.value.language;
      final settings = (_demo = DemoWorld()..open()).settings;
      unawaited(settings.update(settings.settings.value.copyWith(language: chosen)));
    }
  });

  @override
  Widget build(BuildContext context) {
    final services = _demo?.services ?? widget.services;
    return Services(
      services: services,
      demo: _demo != null,
      toggleDemo: _toggleDemo,
      // A new key throws away every screen that still holds the other services.
      child: _Root(key: ObjectKey(services), services: services, demo: _demo != null),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root({super.key, required this.services, required this.demo});

  final AppServices services;
  final bool demo;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _shell = GlobalKey<ShellState>();
  late final _issues = RecordingIssues(_services);
  late final AppLifecycleListener _lifecycle;
  late final bool _firstTime;
  bool _awake = false;
  bool _asking = false;

  AppServices get _services => widget.services;

  @override
  void initState() {
    super.initState();
    _firstTime = !_services.settings.settings.value.onboardingDone;
    language = _wanted;
    WidgetsBinding.instance.addObserver(this);
    _services.settings.settings.addListener(_speak);
    unawaited(_issues.check());
    _lifecycle = AppLifecycleListener(onResume: _issues.check);
    _services.recorder.live.addListener(_keepAwake);
    _services.settings.settings.addListener(_keepAwake);
    _services.group.pendingInvite.addListener(_askInvite);
    WidgetsBinding.instance.addPostFrameCallback((_) => _askInvite());
    _keepAwake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _services.settings.settings.removeListener(_speak);
    _lifecycle.dispose();
    _services.recorder.live.removeListener(_keepAwake);
    _services.settings.settings.removeListener(_keepAwake);
    _services.group.pendingInvite.removeListener(_askInvite);
    _issues.dispose();
    super.dispose();
  }

  Language get _wanted => Language.of(
    _services.settings.settings.value,
    WidgetsBinding.instance.platformDispatcher.locales,
  );

  @override
  void didChangeLocales(List<Locale>? locales) => _speak();

  /// Changes the texts of all open screens, which otherwise stay as they are.
  void _speak() {
    if (_wanted == language) return;
    language = _wanted;
    void rebuild(Element e) => e
      ..markNeedsBuild()
      ..visitChildren(rebuild);
    rebuild(context as Element);
  }

  void _keepAwake() {
    final awake =
        _services.settings.settings.value.keepScreenOn &&
        _services.recorder.live.value.status == RecorderStatus.recording;
    if (awake == _awake) return;
    _awake = awake;
    unawaited(WakelockPlus.toggle(enable: awake).onError((_, _) {}));
  }

  /// The first screen asks by itself; see [WelcomePage].
  Future<void> _askInvite() async {
    final pending = _services.group.pendingInvite;
    final invite = pending.value;
    final context = _navigator.currentContext;
    if (invite == null || context == null) return;
    if (!_services.settings.settings.value.onboardingDone) return;
    final mine = _services.group.invite;
    if (mine != null && mine.link == invite.link) {
      pending.value = null;
      return _showGroup();
    }
    if (_asking) return;
    _asking = true;
    // Another link replaces the question on the screen.
    final joined = await showSkiSheet<bool>(
      context,
      (context) => ValueListenableBuilder(
        valueListenable: pending,
        builder: (context, newer, _) => JoinInvite(
          key: ValueKey((newer ?? invite).link),
          invite: newer ?? invite,
          onDone: (yes) => Navigator.pop(context, yes),
        ),
      ),
    );
    _asking = false;
    pending.value = null;
    if (joined != true) return;
    _showGroup();
    if (context.mounted) await offerPrepare(context, _issues);
  }

  /// Whoever comes with an invite wants to see the friends, wherever the app was.
  void _showGroup() {
    _navigator.currentState?.popUntil((route) => route.isFirst);
    _shell.currentState?.showGroup();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _services.settings.settings,
    builder: (context, settings, _) => SettingsScope(
      settings: settings,
      child: MaterialApp(
        title: S.appName,
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        locale: language.locale,
        supportedLocales: [for (final l in Language.values) l.locale],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: skiTheme(Brightness.light),
        darkTheme: skiTheme(Brightness.dark),
        themeMode: switch (settings.theme) {
          ThemeChoice.system => ThemeMode.system,
          ThemeChoice.light => ThemeMode.light,
          ThemeChoice.dark => ThemeMode.dark,
        },
        // Headers have light signs in the status bar, everything else follows the theme.
        builder: (context, child) => AnnotatedRegion(
          value: systemBars(Theme.of(context).brightness),
          child: widget.demo ? _DemoBadge(child: child!) : child!,
        ),
        home: settings.onboardingDone || widget.demo
            ? Shell(
                key: _shell,
                issues: _issues,
                withFriends: _firstTime && _services.group.view.value.inGroup,
              )
            : WelcomePage(issues: _issues),
      ),
    ),
  );
}

/// Nobody should mistake invented friends for real ones.
class _DemoBadge extends StatelessWidget {
  const _DemoBadge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Banner(message: S.demoBadge, location: BannerLocation.topEnd, child: child);
}
