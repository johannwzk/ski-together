import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../data/database.dart';

const _checked = 'clipboardChecked';
const _kept = 'copiedInvite';

/// Keeps the invite that waits for an answer: people close the app before they give
/// one, and Android does so by itself at any time.
void keepUntilAnswered(ValueNotifier<Invite?> pending, AppDb db) {
  final kept = db.getJson(_kept);
  if (kept is String) pending.value = Invite.parse(kept);
  pending.addListener(() => db.putJson(_kept, pending.value?.link.toString()));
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
