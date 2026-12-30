import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// Samsung puts apps to sleep in a list of its own, which no app can ask about.
/// Other phones do not have it, so nothing is said there.
class SamsungHint extends StatefulWidget {
  const SamsungHint({super.key});

  @override
  State<SamsungHint> createState() => _SamsungHintState();
}

class _SamsungHintState extends State<SamsungHint> {
  late final Future<bool> _samsung = _ask();

  static Future<bool> _ask() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final phone = await DeviceInfoPlugin().androidInfo;
      return phone.manufacturer.toLowerCase() == 'samsung';
    } on Exception {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FutureBuilder(
      future: _samsung,
      builder: (context, samsung) => !(samsung.data ?? false)
          ? const SizedBox()
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(S.samsungTitle, style: text.titleSmall),
                  Text(S.samsungText, style: text.bodySmall),
                ],
              ),
            ),
    );
  }
}
