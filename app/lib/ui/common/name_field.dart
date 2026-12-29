import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// The one thing friends need to know. Asked only where it is needed.
class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    this.error,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? error;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    maxLength: 30,
    textCapitalization: TextCapitalization.words,
    autofillHints: const [AutofillHints.givenName],
    onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
    decoration: InputDecoration(labelText: S.yourName, errorText: error, counterText: ''),
  );
}

/// Saves the name. A first name also gets a colour, so that a group does not
/// start with five blue circles.
Future<void> saveName(SettingsStore store, String name) {
  final old = store.settings.value;
  return store.update(
    old.copyWith(
      name: name.trim(),
      color: old.name.isEmpty ? memberColors[math.Random().nextInt(memberColors.length)] : null,
    ),
  );
}
