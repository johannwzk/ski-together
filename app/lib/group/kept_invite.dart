import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../data/database.dart';

const _checked = 'clipboardChecked';
const _kept = 'copiedInvite';

/// Who has not answered by then no longer wonders about it. A new tap on the link asks again.
const _patience = Duration(days: 3);

/// Keeps the invite that waits for an answer: people close the app before they give
/// one, and Android does so by itself at any time.
void keepUntilAnswered(
  ValueNotifier<Invite?> pending,
  AppDb db, {
  DateTime Function() now = DateTime.now,
}) {
  void keep() {
    final link = pending.value?.link.toString();
    db.putJson(_kept, link == null ? null : {'link': link, 'since': now().millisecondsSinceEpoch});
  }

  switch (db.getJson(_kept)) {
    case {'link': final String link, 'since': final int since}:
      final asked = DateTime.fromMillisecondsSinceEpoch(since);
      if (now().difference(asked) < _patience) {
        pending.value = Invite.parse(link);
      } else {
        keep();
      }
    // Up to 0.4.0 without a time.
    case final String link:
      pending.value = Invite.parse(link);
      keep();
  }
  pending.addListener(keep);
  unawaited(
    _copiedInvite(db).then((copied) {
      if (copied != null) pending.value ??= copied;
    }, onError: (_) {}),
  );
}

/// Someone without the app taps an invite, installs the app and opens it. The invite
/// page has copied its link by then, so that the app can ask to join right away.
///
/// Looks into the clipboard on the very first start only, never again.
Future<Invite?> _copiedInvite(AppDb db) async {
  if (db.getJson(_checked) == true) return null;
  // Android shows the clipboard only to the app in front, which takes a moment.
  for (var i = 0; i < 20; i++) {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        await Clipboard.hasStrings()) {
      break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  db.putJson(_checked, true);
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  return text == null ? null : Invite.parse(text);
}
