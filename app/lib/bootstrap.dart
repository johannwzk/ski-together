import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';

import 'app_api.dart';
import 'data/analysis.dart';
import 'data/android_language.dart';
import 'data/backup.dart';
import 'data/database.dart';
import 'data/route_store.dart';
import 'data/saved_days.dart';
import 'data/session_store.dart';
import 'data/settings_store.dart';
import 'group/group_api.dart';
import 'group/group_client.dart';
import 'group/kept_invite.dart';
import 'map/map_data_controller.dart';
import 'map/kept_patrols.dart';
import 'map/map_repository.dart';
import 'map/offline_map.dart';
import 'map/pdf_tiles.dart';
import 'map/piste_maps.dart';
import 'map/region_store.dart';
import 'recording/recorder_client.dart';
import 'recording/recorder_host.dart';
import 'recording/recorder_notices.dart';
import 'recording/recorder_texts.dart';
import 'recording/ski_times_client.dart';
import 'ui/language.dart';

/// Builds the real services. Call once, after the widget binding exists.
Future<AppServices> createServices() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDb.open(await AppDb.defaultPath());
  final client = phoneClient();
  final maps = MapRepository(dir: await MapRepository.defaultDir(), client: client);
  takeOverSettings(db);
  final settings = DbSettingsStore(db);
  final routes = DbRouteStore(db);
  rememberPhoneLanguage(db);
  language = recorderLanguage(db);

  late final CachedMapDataController mapData;
  late final RecorderClient recorder;
  late final SkiTimesClient? skiTimes;
  final sessions = DbSessionStore(
    db: db,
    analyzer: SessionAnalyzer(db: db, maps: maps),
    settings: settings.settings,
    onLiftRides: () => mapData.reloadLiftTimes(),
    onExtras: (extras, {required firstDays}) =>
        extras.takeOver(settings, routes, firstDays: firstDays),
  );
  final host = ForegroundServiceHost();
  recorder = RecorderClient(
    db: db,
    host: host,
    settings: settings.settings,
    onSessionEnded: () {
      unawaited(sessions.refresh());
      skiTimes?.refresh();
    },
  );
  final notices = RecorderNotices()..setTexts();
  final group = GroupClient(
    db: db,
    settings: settings.settings,
    client: client,
    onChanged: recorder.notifySync,
    notices: notices,
  );
  group.myHelp.addListener(recorder.notifyHelp);
  mapData = CachedMapDataController(
    db: db,
    maps: maps,
    onNewData: recorder.notifyMap,
    fetchLiftTimes: group.liftTimes,
  );
  settings.settings.addListener(recorder.notifySync);
  // Later than the change of the language, which hears of the same event.
  settings.settings.addListener(() => scheduleMicrotask(notices.setTexts));
  skiTimes = Platform.isAndroid
      ? SkiTimesClient(
          db: db,
          alarm: SkiTimesAlarm(host.startArguments),
          groupEnd: () => group.view.value.group?.expiresAt,
          onChanged: recorder.notifySkiTimes,
        )
      : null;
  // Android shows their notices in the language of the app, which the screens
  // change on hearing of the same event.
  void refreshSkiTimes() => scheduleMicrotask(() => skiTimes?.refresh());
  settings.settings.addListener(refreshSkiTimes);
  final androidLanguage = AndroidLanguage(db, settings);
  final patrols = KeptPatrols(db: db, maps: maps);
  unawaited(patrols.refresh());
  WidgetsBinding.instance.addObserver(
    _PhoneLanguage(() {
      androidLanguage.sync();
      rememberPhoneLanguage(db);
      recorder.notifySync();
      refreshSkiTimes();
    }),
  );

  final saved = SavedDays(db);
  for (final changing in [sessions.sessions, settings.settings, routes.book]) {
    changing.addListener(saved.changed);
  }

  AppLifecycleListener(
    onResume: () {
      group.setForeground(true);
      skiTimes?.refresh();
      androidLanguage.sync();
      unawaited(patrols.refresh());
    },
    onHide: () {
      group.setForeground(false);
      unawaited(saved.save());
      // Android forgets alarms when an app is force-stopped, sometimes only
      // seconds after it was opened again.
      skiTimes?.refresh();
    },
  );
  group.setForeground(true);
  keepUntilAnswered(group.pendingInvite, db);
  AppLinks().uriLinkStream.listen((link) {
    if (link.scheme == 'skitogether' && link.host == 'day') {
      skiTimes?.showDay.value = true;
    } else {
      group.openLink(link);
    }
  }, onError: (_) {});

  await androidLanguage.sync();
  await recorder.init();
  // Also computes sessions again that lacked map data or ended with a kill.
  unawaited(sessions.refresh());
  unawaited(saved.restore(sessions.refresh).whenComplete(saved.save));

  return AppServices(
    recorder: recorder,
    sessions: sessions,
    group: group,
    mapData: mapData,
    settings: settings,
    routes: routes,
    backup: FileBackup(db),
    offlineMap: KeptMapController(
      db: db,
      regions: MapLibreRegions(),
      mapData: mapData,
      recorder: recorder,
      group: group,
      client: client,
    ),
    pisteMaps: Platform.isAndroid
        ? KeptPisteMaps(
            dir: await KeptPisteMaps.defaultDir(),
            maps: maps,
            client: client,
            pdf: AndroidPdfTiles(),
          )
        : const NoPisteMaps(),
    patrols: patrols,
    skiTimes: skiTimes,
  );
}

class _PhoneLanguage with WidgetsBindingObserver {
  _PhoneLanguage(this._onChanged);

  final void Function() _onChanged;

  @override
  void didChangeLocales(List<Locale>? locales) => _onChanged();
}
