import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../strings.dart';

/// Runs a change to the group and says what to do when it fails. True when it worked.
Future<bool> tellErrors(BuildContext context, Future<void> Function() change) async {
  try {
    await change();
    return true;
  } on GroupException catch (e) {
    if (context.mounted) showMessage(context, S.groupError(e.code));
    return false;
  }
}
