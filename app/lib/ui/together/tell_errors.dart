import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../strings.dart';

/// Runs a change to the group and says what to do when it fails. True when it worked.
/// [notFound] is the code to use when it is not the group that is gone.
Future<bool> tellErrors(
  BuildContext context,
  Future<void> Function() change, {
  String notFound = 'not_found',
}) async {
  try {
    await change();
    return true;
  } on GroupException catch (e) {
    final code = e.code == 'not_found' ? notFound : e.code;
    if (context.mounted) showMessage(context, S.groupError(code));
    return false;
  }
}
