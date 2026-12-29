import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../data/database.dart';

/// Someone without the app taps an invite, installs the app and opens it. The invite
/// page has copied its link by then, so that the app can ask to join right away.
///
/// Looks into the clipboard on the very first start only, never again.
Future<Invite?> copiedInviteOnFirstStart(AppDb db) async {
  const key = 'clipboardChecked';
  if (db.getJson(key) == true) return null;
  // Android shows the clipboard only to the app in front, which takes a moment.
  for (var i = 0; i < 20; i++) {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        await Clipboard.hasStrings()) {
      break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  db.putJson(key, true);
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  return text == null ? null : Invite.parse(text);
}
