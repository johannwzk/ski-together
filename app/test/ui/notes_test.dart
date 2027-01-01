import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/history/notes/day_notes.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

/// A made-up photo: sky, mountains and snow.
Future<Uint8List> photo(Size size, Color sky) async {
  final recorder = ui.PictureRecorder();
  final w = size.width, h = size.height;
  final snow = Paint()..color = const Color(0xFFF4F8FB);
  Canvas(recorder)
    ..drawRect(Offset.zero & size, Paint()..color = sky)
    ..drawPath(
      Path()
        ..moveTo(0, h * .7)
        ..lineTo(w * .3, h * .25)
        ..lineTo(w * .5, h * .55)
        ..lineTo(w * .75, h * .3)
        ..lineTo(w, h * .65)
        ..lineTo(w, h)
        ..lineTo(0, h),
      Paint()..color = const Color(0xFF6B8299),
    )
    ..drawPath(
      Path()
        ..moveTo(0, h * .75)
        ..quadraticBezierTo(w * .5, h * .55, w, h * .8)
        ..lineTo(w, h)
        ..lineTo(0, h),
      snow,
    )
    ..drawCircle(Offset(w * .8, h * .15), h * .06, snow);
  final image = await recorder.endRecording().toImage(size.width.toInt(), size.height.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  setUpUi();

  SessionSummary day(DemoSessions all) =>
      all.sessions.value.singleWhere((s) => s.name == 'Fresh snow');

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('a note and photos are added to a day, $suffix', (tester) async {
      final pictures = (await tester.runAsync(
        () async => [
          await photo(const Size(800, 600), const Color(0xFF3D8BD4)),
          await photo(const Size(600, 800), const Color(0xFF7FB6E8)),
          await photo(const Size(800, 600), const Color(0xFFE8A06B)),
        ],
      ))!;
      final world = await tester.openApp(dark: dark, recording: false);
      final sessions = world.sessions..pick = () async => pictures;

      /// Pictures are only decoded in real time.
      Future<void> decode() async {
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.settle();
      }

      await tester.tapText(S.tabHistory);
      await tester.tapText('Fresh snow');
      await tester.scrollTo(S.photosAdd);
      await tester.shoot('notes-empty-$suffix');

      await tester.tapText(S.noteAdd);
      const note = 'Powder up to the knees. Lunch with Mia at the hut, best Kaiserschmarrn.';
      await tester.enterText(find.byType(TextField), '$note\n');
      await tester.shoot('notes-write-$suffix');
      await tester.tapText(S.save);
      expect(day(sessions).note, note);
      expect(find.text(S.noteAdd), findsNothing);

      await tester.tapText(S.photosAdd);
      expect(find.byType(DayPhoto), findsNWidgets(3));
      await decode();
      await tester.shoot('notes-$suffix');

      await tester.tap(find.byType(DayPhoto).at(1));
      await tester.settle();
      expect(find.text(S.photo(2, 3)), findsOneWidget);
      await decode();
      await tester.shoot('notes-photo-$suffix');
      final before = day(sessions).photos;
      await tester.tap(find.byTooltip(S.photoDelete));
      await tester.settle();
      expect(day(sessions).photos, [before[0], before[2]]);
      await tester.tapText(S.undo);
      expect(day(sessions).photos, before);
      await tester.pageBack();
      await tester.settle();

      // The same with a finger that stays on a photo of the day.
      await tester.longPress(find.byType(DayPhoto).first);
      await tester.settle();
      await tester.shoot('notes-hold-$suffix');
      await tester.tapText(S.photoDelete);
      expect(day(sessions).photos, before.sublist(1));
      await tester.tapText(S.undo);
      expect(day(sessions).photos, before);

      // An empty note is none.
      await tester.tapText(note);
      await tester.enterText(find.byType(TextField), ' ');
      await tester.tapText(S.save);
      expect(find.text(S.noteAdd), findsOneWidget);
    });
  }

  testWidgets('says when photos could not be added, and none is no failure', (tester) async {
    final world = await tester.openApp(recording: false, textScale: 1.3);
    await tester.tapText(S.tabHistory);
    await tester.tapText('Fresh snow');
    await tester.scrollTo(S.photosAdd);
    world.sessions.pick = () async => const [];
    await tester.tapText(S.photosAdd);
    expect(find.text(S.photosFailed), findsNothing);
    world.sessions.pick = () async => throw const FormatException();
    await tester.tapText(S.photosAdd);
    expect(find.text(S.photosFailed), findsOneWidget);
    await tester.shoot('notes-failed-large');
  });
}
