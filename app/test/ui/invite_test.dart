import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/kept_invite.dart';
import 'package:skitogether/ui/common/sheets.dart';
import 'package:skitogether/ui/services.dart';
import 'package:skitogether/ui/shell.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/join_invite.dart';

import '../services/helpers.dart';
import 'harness.dart';

final _invite = Invite(server: Uri.parse('https://ski.example.org'), code: 'ABCD2345');

class _Over implements GroupController {
  @override
  final view = ValueNotifier(const GroupView());

  @override
  Future<InvitePreview> preview(Invite invite) async => throw const GroupException('not_found');

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpUi();

  int tab(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('the link of the own group leads to the friends', (tester) async {
    final world = await tester.openApp();
    await tester.tapText(S.tabHistory);
    expect(tab(tester), 2);
    world.group.pendingInvite.value = world.group.invite;
    await tester.settle();
    expect(find.byType(JoinInvite), findsNothing);
    expect(tab(tester), 0);
    expect(world.group.pendingInvite.value, isNull);
  });

  testWidgets('joining leads to the friends, "Not now" leaves everything as it was', (
    tester,
  ) async {
    final world = await tester.openApp();
    await tester.tapText(S.tabHistory);
    world.group.pendingInvite.value = _invite;
    await tester.settle();
    await tester.tapText(S.notNow);
    expect(tab(tester), 2);

    world.group.pendingInvite.value = _invite;
    await tester.settle();
    await tester.tapText(S.join);
    expect(tab(tester), 0);
  });

  testWidgets('another link replaces the question on the screen', (tester) async {
    final world = await tester.openApp();
    world.group.pendingInvite.value = _invite;
    await tester.settle();
    final newer = Invite(server: _invite.server, code: 'WXYZ6789');
    world.group.pendingInvite.value = newer;
    await tester.settle();
    expect(tester.widget<JoinInvite>(find.byType(JoinInvite)).invite, newer);
    world.group.pendingInvite.value = world.group.invite;
    await tester.settle();
    expect(find.byType(JoinInvite), findsNothing);
    expect(world.group.pendingInvite.value, isNull);
  });

  testWidgets('an invite that is over offers nothing to try', (tester) async {
    final world = await tester.openApp();
    bool? joined;
    showSkiSheet<void>(
      tester.element(find.byType(Shell)),
      (_) => Services(
        services: AppServices(
          recorder: world.services.recorder,
          sessions: world.services.sessions,
          group: _Over(),
          mapData: world.services.mapData,
          settings: world.services.settings,
          routes: world.services.routes,
        ),
        demo: false,
        toggleDemo: () {},
        child: JoinInvite(invite: _invite, onDone: (yes) => joined = yes),
      ),
    );
    await tester.settle();
    expect(find.text(S.inviteOver), findsOneWidget);
    expect(find.text(S.tryAgain), findsNothing);
    await tester.shoot('invite-over');
    await tester.tapText(S.close);
    expect(joined, isFalse);
  });

  testWidgets('an invite is asked for until it is answered, then never again', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      return switch (call.method) {
        'Clipboard.hasStrings' => {'value': copied != null},
        'Clipboard.getData' => copied == null ? null : {'text': copied},
        _ => null,
      };
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // Every start of the app, also the one after Android has closed it.
    Future<ValueNotifier<Invite?>> start(AppDb db) async {
      final pending = ValueNotifier<Invite?>(null);
      keepUntilAnswered(pending, db);
      await tester.pump(const Duration(seconds: 5));
      return pending;
    }

    final opened = openDb('${tempDir().path}/opened.db');
    (await start(opened)).value = _invite;
    final again = await start(opened);
    expect(again.value?.link, _invite.link);
    again.value = null;
    copied = _invite.link.toString();
    expect((await start(opened)).value, isNull);

    final installed = openDb('${tempDir().path}/installed.db');
    expect((await start(installed)).value?.link, _invite.link);
    copied = 'something else';
    final later = await start(installed);
    expect(later.value?.link, _invite.link);
    later.value = null;
    copied = _invite.link.toString();
    expect((await start(installed)).value, isNull);
  });

  testWidgets('without an answer an invite is asked for three days, then only on a new tap', (
    tester,
  ) async {
    final db = openDb('${tempDir().path}/ski.db')..putJson('clipboardChecked', true);
    var now = DateTime(2026, 12, 20, 10);
    ValueNotifier<Invite?> start() {
      final pending = ValueNotifier<Invite?>(null);
      keepUntilAnswered(pending, db, now: () => now);
      return pending;
    }

    start().value = _invite;
    // Asking again does not begin the three days anew.
    for (final day in [21, 22]) {
      now = DateTime(2026, 12, day, 10);
      expect(start().value?.link, _invite.link);
    }
    now = DateTime(2026, 12, 23, 10);
    expect(start().value, isNull);
    expect(db.getJson('copiedInvite'), isNull, reason: 'nothing of it stays behind');

    start().value = _invite;
    now = DateTime(2026, 12, 25, 10);
    final again = start();
    expect(again.value?.link, _invite.link);
    // The same link once more, while it is still asked for.
    again.value = Invite.parse(_invite.link.toString());
    now = DateTime(2026, 12, 28, 9);
    expect(start().value?.link, _invite.link);

    // As 0.4.0 left it.
    db.putJson('copiedInvite', _invite.link.toString());
    expect(start().value?.link, _invite.link);
    now = DateTime(2026, 12, 31, 10);
    expect(start().value, isNull);
  });
}
