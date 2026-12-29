import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../data/database.dart';

const _checked = 'clipboardChecked';
const _kept = 'copiedInvite';

/// Someone without the app taps an invite, installs the app and opens it. The invite
/// page has copied its link by then, so that the app can ask to join right away.
///
/// Looks into the clipboard on the very first start only, never again. The invite is
/// kept until [copiedInviteAnswered], for those who close the app before they answer.
Future<Invite?> copiedInvite(AppDb db) async {
  // The page copies nothing on an iPhone, and iOS would ask before it lets the app look.
  if (Platform.isIOS) return null;
  if (db.getJson(_checked) == true) {
    final kept = db.getJson(_kept);
    return kept is String ? Invite.parse(kept) : null;
  }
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
  final invite = text == null ? null : Invite.parse(text);
  if (invite != null) db.putJson(_kept, invite.link.toString());
  return invite;
}

/// Joined or turned down: it is not asked again.
void copiedInviteAnswered(AppDb db) {
  if (db.getJson(_kept) != null) db.putJson(_kept, null);
}
