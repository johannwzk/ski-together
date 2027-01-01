import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/help/help_page.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

Future<void> _openMessages(WidgetTester tester) async {
  await tester.tap(find.byTooltip(S.messageTitle).hitTestable());
  await tester.settle();
}

void main() {
  setUpUi();

  testWidgets('one tap tells the group, another takes it back', (tester) async {
    final world = await tester.openApp();
    GroupMessage? mine() => world.group.view.value.me!.message;
    await _openMessages(tester);
    await tester.tapText(S.messages[MessageKind.waiting]!);
    expect(find.text(S.messageTitle), findsNothing);
    expect(mine()!.kind, MessageKind.waiting);
    expect(mine()!.place, isNull);
    expect(find.text(S.youSaid(S.messages[MessageKind.waiting]!)), findsOneWidget);
    await tester.tapText(S.takeBack);
    expect(mine(), isNull);

    await _openMessages(tester);
    await tester.tapText(S.messages[MessageKind.comeToMe]!);
    expect(mine()!.place, isNotNull);
  });

  testWidgets('with poor reception a second tap changes nothing', (tester) async {
    final answer = Completer<void>();
    final world = await tester.openApp(prepare: (w) => w.group.reception = answer.future);
    await _openMessages(tester);
    await tester.tapText(S.messages[MessageKind.waiting]!);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tapText(S.messages[MessageKind.goingOn]!);
    // Help is never kept waiting, nor closed by the answer.
    await tester.tapText(S.helpTitle);
    answer.complete();
    await tester.settle();
    expect(find.byType(HelpPage), findsOneWidget);
    expect(world.group.view.value.me!.message!.kind, MessageKind.waiting);
  });

  testWidgets('nobody can come to somebody who hides', (tester) async {
    final world = await tester.openApp();
    await world.group.setSharingPaused(true);
    await tester.settle();
    await _openMessages(tester);
    expect(find.text(S.messages[MessageKind.waiting]!), findsOneWidget);
    expect(find.text(S.messages[MessageKind.comeToMe]!), findsNothing);
  });

  testWidgets('what a friend said is gone after half an hour', (tester) async {
    final world = await tester.openApp();
    world.group.say('lena', MessageKind.comeToMe);
    await tester.settle();
    await tester.pullUpPanel();
    final said = find.textContaining(S.messages[MessageKind.comeToMe]!);
    expect(said, findsOneWidget);
    uiNow = () => demoNow.add(const Duration(minutes: 31));
    await tester.pump(const Duration(seconds: 16));
    await tester.settle();
    expect(said, findsNothing);
  });

  testWidgets('moving on is gone after five minutes', (tester) async {
    final world = await tester.openApp();
    world.group.say('lena', MessageKind.goingOn);
    await world.group.sendMessage(MessageKind.goingOn);
    await tester.settle();
    await tester.pullUpPanel();
    final said = find.textContaining(S.messages[MessageKind.goingOn]!);
    expect(said, findsWidgets);
    uiNow = () => demoNow.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 16));
    await tester.settle();
    expect(said, findsNothing);
  });

  testWidgets('from the messages to the help', (tester) async {
    await tester.openApp();
    await _openMessages(tester);
    await tester.tapText(S.helpTitle);
    expect(find.byType(HelpPage), findsOneWidget);
  });
}
