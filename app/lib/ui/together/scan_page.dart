import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ski_core/ski_core.dart';

import '../strings.dart';

/// Camera view that returns the first [Invite] it sees.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _found = false;
  bool _wrong = false;

  void _onDetect(BarcodeCapture capture) {
    if (_found) return;
    for (final code in capture.barcodes) {
      final invite = Invite.parse(code.rawValue ?? '');
      if (invite != null) {
        _found = true;
        Navigator.pop(context, invite);
        return;
      }
    }
    if (!_wrong) setState(() => _wrong = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(S.joinScan)),
    body: Column(
      children: [
        Expanded(
          child: MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(S.scanDenied, textAlign: TextAlign.center),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _wrong ? S.joinInvalid : S.scanText,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ],
    ),
  );
}
