import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../strings.dart';

/// Something that keeps the recording from being reliable, with the button that fixes it.
class IssueRow extends StatelessWidget {
  const IssueRow(this.issue, {super.key, required this.onFix});

  final RecordingIssue issue;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(S.issueTitles[issue]!, style: text.titleSmall),
                Text(S.issueTexts[issue]!, style: text.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: onFix, child: Text(S.fix)),
        ],
      ),
    );
  }
}
