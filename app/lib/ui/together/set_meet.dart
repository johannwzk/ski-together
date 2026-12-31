import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../../group/group_notices.dart';
import '../clock.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'meet_title.dart';

/// Makes a place the meeting point and closes the sheet of [context]. Asks
/// first when it would take the place of another one. Returns what went wrong.
Future<String?> setMeet(BuildContext context, GeoPoint at, String label) async {
  final group = context.services.group;
  final old = currentMeet(group.view.value.group, uiNow());
  if (old != null && old.geo != at) {
    final sure = await confirm(
      context,
      title: S.meetReplaceTitle(meetTitle(old.label)),
      text: S.meetReplaceText(meetTitle(label)),
      action: S.meetReplace,
      keep: S.meetKeep,
    );
    if (!sure) return null;
  }
  try {
    await group.setMeet(at, label);
  } on GroupException catch (e) {
    return S.groupError(e.code);
  }
  if (!context.mounted) return null;
  Navigator.pop(context);
  showMessage(context, S.meetMoved);
  return null;
}
