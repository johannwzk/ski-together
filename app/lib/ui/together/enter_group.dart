import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../recording/issues.dart';
import '../recording/prepare_sheet.dart';
import 'create_group_sheet.dart';
import 'invite_sheet.dart';

/// A new group, then the invite for the others, then getting the phone ready.
Future<void> createGroup(
  BuildContext context,
  RecordingIssues issues, {
  VoidCallback? onCreated,
}) async {
  // Outlives the first screen, which is gone as soon as the group exists.
  final navigator = Navigator.of(context);
  final created = await showSkiSheet<bool>(context, (_) => const CreateGroupSheet());
  if (created != true || !navigator.mounted) return;
  onCreated?.call();
  await showSkiSheet<void>(navigator.context, (_) => const InviteSheet());
  if (navigator.mounted) await offerPrepare(navigator.context, issues);
}
