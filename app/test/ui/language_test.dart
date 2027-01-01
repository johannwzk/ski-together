import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/language.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/meet_title.dart';
import 'package:skitogether/ui/together/search_page.dart';

import 'harness.dart';

/// The names of the texts in a class of a source file.
Set<String> textsIn(String file, String className) {
  final source = File(file).readAsStringSync();
  final from = source.indexOf('class $className ');
  final body = source.substring(from, source.indexOf('\n}', from));
  return {
    for (final m in RegExp(
      r'^  [A-Z][\w<>, ()]* (?:get ([a-z]\w*)|([a-z]\w*)\()',
      multiLine: true,
    ).allMatches(body))
      m[1] ?? m[2]!,
  };
}

void main() {
  setUpUi();
  tearDown(() => language = Language.en);

  group('every text is translated to', () {
    final english = {
      'Texts': textsIn('lib/ui/strings.dart', 'Texts'),
      'RouteTexts': textsIn('lib/ui/route/route_strings.dart', 'RouteTexts'),
    };
    // The same everywhere, or made of other texts.
    const same = {
      'appName',
      'unitNames',
      'demoBadge',
      'attribution',
      'serverHint',
      'monthTitle',
      'daysAgo',
      'noticeNumbers',
      'count',
      'skiDays',
      'withUnit',
    };

    for (final l in Language.values.where((l) => l != Language.en)) {
      test(l.ownName, () {
        final code = l.name[0].toUpperCase() + l.name.substring(1);
        for (final MapEntry(key: name, value: texts) in english.entries) {
          expect(texts, isNotEmpty);
          final own = textsIn('lib/ui/translations/${l.name}.dart', '$name$code');
          expect(own.difference(texts), isEmpty, reason: 'not used any more');
          final missing = texts.difference(own).difference(same);
          expect(missing, isEmpty, reason: 'still English in ${l.name}.dart');
        }
      });
    }
  });

  test('the phone decides unless a language was chosen', () {
    const phone = [Locale('sv', 'SE'), Locale('de', 'AT'), Locale('en', 'GB')];
    expect(Language.ofPhone(phone), Language.de);
    expect(Language.ofPhone(const [Locale('sv')]), Language.en);
    expect(Language.ofPhone(const []), Language.en);
    expect(Language.of(const AppSettings(), phone), Language.de);
    expect(Language.of(const AppSettings(language: 'nl'), phone), Language.nl);
    expect(Language.of(const AppSettings(language: 'xx'), phone), Language.de);
  });

  for (final l in Language.values) {
    test('every kind of piste has words where a way is harder than liked: ${l.ownName}', () {
      language = l;
      final places = <String Function(Difficulty, bool)>[
        (d, ungroomed) => RouteS.hard('1 km', d, ungroomed: ungroomed),
        (d, ungroomed) => S.meetHardPiste('Anna', '1 km', d, ungroomed: ungroomed),
        (d, ungroomed) => S.meetHardPisteYou('1 km', d, ungroomed: ungroomed),
      ];
      for (final says in places) {
        final texts = {
          for (final d in Difficulty.values)
            for (final ungroomed in [false, true]) says(d, ungroomed),
        };
        // Only for a ski route it matters what the map says about grooming.
        expect(texts, hasLength(Difficulty.values.length + 1));
      }
    });
  }

  test('everybody reads the name of a meeting point in their language', () {
    language = Language.de;
    expect(meetTitle('Top of Versingbahn'), 'Bergstation Versingbahn');
    expect(meetTitle('Bottom of A 1'), 'Talstation A 1');
    expect(meetTitle('Where piste 31 meets Traverse'), 'Wo Piste 31 auf Traverse trifft');
    expect(meetTitle('Meeting point'), 'Treffpunkt');
    expect(meetTitle('Hut'), 'Hütte');
    expect(meetTitle('Bei Omas Hütte'), 'Bei Omas Hütte');
  });

  for (final l in Language.values) {
    testWidgets('nothing is cut off on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone, inGroup: false);
      await tester.pullUpPanel();
      await tester.tapText(S.createGroup);
      expect(tester.cutTexts, isEmpty);
      await tester.tapAt(const Offset(20, 40));
      await tester.settle();
      for (final tab in [S.tabHistory, S.tabDay]) {
        await tester.tapText(tab);
        expect(tester.cutTexts, isEmpty);
      }
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      await tester.scrollTo(S.howTitle);
      await tester.tapText(S.howTitle);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('a warning fits on a small phone with large text: ${l.ownName}', (tester) async {
      await tester.openApp(
        speaks: l,
        textScale: 1.3,
        size: smallPhone,
        recording: false,
        prepare: (w) => w.recorder.issues = [RecordingIssue.preciseLocation],
      );
      await tester.tapText(S.tabDay);
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(S.start);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('recording by itself fits on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      final world = await tester.openApp(
        speaks: l,
        textScale: 1.3,
        size: smallPhone,
        recording: false,
        onMap: false,
        now: DateTime(2026, 12, 29, 8, 12),
        prepare: (w) => w.skiTimes.times.value = SkiTimes(
          days: const {1, 2, 4, 5},
          lastDay: DateTime(2027, 1, 3),
        ),
      );
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(S.skipToday);
      expect(tester.cutTexts, isEmpty);
      world.skiTimes.issues = [RecordingIssue.backgroundLocation];
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.skiTimes);
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(S.skiTimes);
      expect(tester.cutTexts, isEmpty);
      await tester.scrollTo(S.goodToKnow);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('a run and the bests fit on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone);
      await tester.tapText(S.tabHistory);
      await tester.tapText(S.bests);
      expect(tester.cutTexts, isEmpty);
      await tester.closeSheet();
      await tester.tapText('See');
      expect(tester.cutTexts, isEmpty);
      final run = S.pisteNumbers(['24', '32', '30']);
      await tester.scrollTo(run);
      await tester.tapText(run);
      await tester.scrollTo(S.runParts);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('restaurants and faded pistes fit on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone);
      await tester.askWhereToMeet();
      await tester.scrollTo(S.meetRestaurants);
      await tester.tapText(S.meetRestaurants);
      expect(tester.cutTexts, isEmpty);
      await tester.closeSheet();
      await tester.tap(find.byTooltip(S.layers));
      await tester.settle();
      await tester.scrollTo(S.fadeHarder);
      await tester.tapText(S.fadeHarder);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('search and the way there fit on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone);
      await tester.tap(find.byTooltip(S.search));
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      for (final text in ['xylophon', 'versingbahn']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.settle();
        expect(tester.cutTexts, isEmpty);
      }
      await tester.tap(find.byType(FindMark).first);
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(RouteS.here);
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('no map, no way and no room fit on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      final world = await tester.openApp(
        speaks: l,
        textScale: 1.3,
        size: smallPhone,
        prepare: (w) => w.offlineMap.fail(storageFull: true),
      );
      expect(tester.cutTexts, isEmpty);
      tester.widget<SkiMapView>(find.byType(SkiMapView)).onLongPress!(const GeoPoint(48, 12), 20);
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(RouteS.here);
      expect(find.text(S.noWay(OutOfReach.goalOffMap)), findsOneWidget);
      expect(tester.cutTexts, isEmpty);
      final view = world.services.mapData.view as ValueNotifier<MapDataView>;
      final none = SkiMap(areas: const [], lifts: const [], pistes: const []);
      for (final (map, said) in [(none, S.mapMissing), (view.value.map, S.mapOffline)]) {
        view.value = MapDataView(status: MapDataStatus.offline, map: map);
        await tester.settle();
        expect(tester.cutTexts, isEmpty);
        final note = tester.getRect(find.text(said));
        final help = tester.getRect(find.byTooltip(S.helpTitle));
        expect(note.overlaps(help), isFalse);
        expect(note.top, greaterThanOrEqualTo(help.top), reason: 'not under the header: $said');
      }
    });

    testWidgets('a call for help fits on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      final world = await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone);
      final help = world.group.myHelp;
      final place = world.recorder.live.value.last!.geo;
      await tester.tap(find.byTooltip(S.messageTitle).hitTestable());
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(S.helpTitle);
      await tester.scrollTo(S.helpFriendsText);
      expect(tester.cutTexts, isEmpty);
      for (final (call, text) in [
        (MyHelp(at: demoNow, place: place), S.helpNotSentText),
        (MyHelp(at: demoNow, place: place, sentAt: demoNow), S.helpNoAnswer),
        (MyHelp(at: demoNow, place: place, sentAt: demoNow, lost: true), S.helpLostText),
      ]) {
        help.value = call;
        await tester.settle();
        await tester.scrollTo(text);
        expect(tester.cutTexts, isEmpty);
      }
      help.value = MyHelp(at: demoNow, sentAt: demoNow);
      await tester.settle();
      await tester.scrollTo(S.helpNoPlaceYet);
      expect(tester.cutTexts, isEmpty);

      world.recorder.runs.value = false;
      for (final (call, text) in [
        (MyHelp(at: demoNow, place: place), S.helpNotSentKeepOpen),
        (MyHelp(at: demoNow, place: place, sentAt: demoNow), S.helpMoveKeepOpen),
        (MyHelp(at: demoNow, sentAt: demoNow), S.helpNoPlaceSent),
      ]) {
        help.value = call;
        await tester.settle();
        await tester.scrollTo(text);
        expect(tester.cutTexts, isEmpty);
      }
    });

    testWidgets('a friend in need fits on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      final world = await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone);
      for (final kind in MessageKind.values) {
        await world.group.sendMessage(kind);
        await tester.settle();
        expect(tester.cutTexts, isEmpty);
      }
      world.group.needHelp('tobi');
      await tester.settle();
      expect(tester.cutTexts, isEmpty);
      await tester.tapText('Tobi');
      expect(tester.cutTexts, isEmpty);
    });

    testWidgets('backup and changing a day fit on a small phone with large text: ${l.ownName}', (
      tester,
    ) async {
      await tester.openApp(speaks: l, textScale: 1.3, size: smallPhone, onMap: false);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.gpxSaveAll);
      expect(tester.cutTexts, isEmpty);
      await tester.closeSheet();
      await tester.tapText(S.tabHistory);
      await tester.tapText('See');
      expect(tester.cutTexts, isEmpty);
      for (final change in [S.cutTitle, S.splitTitle]) {
        await tester.tap(find.byTooltip(S.more).hitTestable());
        await tester.settle();
        expect(tester.cutTexts, isEmpty);
        await tester.tapText(S.edit);
        expect(tester.cutTexts, isEmpty);
        await tester.tapText(change);
        expect(tester.cutTexts, isEmpty);
        await tester.closeSheet();
      }
      await tester.tap(find.byTooltip(S.more).hitTestable());
      await tester.settle();
      await tester.tapText(S.delete);
      await tester.pump(const Duration(seconds: 9));
      await tester.settle();
      await tester.scrollTo(S.binTitle);
      await tester.tapText(S.binTitle);
      expect(tester.cutTexts, isEmpty);
      await tester.tapText(S.deleteForGood);
      expect(tester.cutTexts, isEmpty);
    });
  }

  testWidgets('starts in the language of the phone', (tester) async {
    await tester.openApp(speaks: Language.de);
    expect(find.byTooltip('Wo treffen wir uns?').hitTestable(), findsOneWidget);
    // Changed in the settings of the phone.
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    await tester.settle();
    expect(find.byTooltip(S.whereToMeet).hitTestable(), findsOneWidget);
    expect(language, Language.fr);
  });

  testWidgets('a chosen language changes the open screens at once', (tester) async {
    final world = await tester.openApp();
    await tester.tapText('My day');
    await tester.tap(find.byTooltip('Settings').hitTestable());
    await tester.settle();
    await tester.scrollTo('Language');
    await tester.tapText('Language');
    await tester.shoot('language');
    await tester.tapText('Deutsch');
    expect(world.settings.settings.value.language, 'de');
    // Still the same page, at the same place.
    expect(find.text('Sprache').hitTestable(), findsOneWidget);
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.byTooltip('Zurück'), findsOneWidget);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.settle();
    expect(find.text('Topspeed').hitTestable(), findsOneWidget);
    await tester.tapText('Gemeinsam');
    expect(find.text('Gemeinsam').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Wo treffen wir uns?').hitTestable(), findsOneWidget);
  });
}

extension on WidgetTester {
  /// The texts that do not fit where they are.
  List<String> get cutTexts {
    final cut = <String>[];
    void look(RenderObject object) {
      if (object is RenderParagraph &&
          (object.didExceedMaxLines ||
              // A break inside a word.
              object.getMinIntrinsicWidth(double.infinity) > object.size.width + 0.5 ||
              !object.softWrap &&
                  object.getMaxIntrinsicWidth(double.infinity) > object.size.width + 0.5)) {
        cut.add(object.text.toPlainText());
      }
      object.visitChildren(look);
    }

    look(binding.rootElement!.renderObject!);
    return cut;
  }
}
