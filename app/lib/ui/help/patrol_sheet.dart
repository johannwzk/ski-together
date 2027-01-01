import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/labeled.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';

/// Takes the number of a ski patrol as it stands on a sign. [area] has the one that was typed
/// in before, if any.
class PatrolSheet extends StatefulWidget {
  const PatrolSheet(this.area, {super.key});

  final SkiPatrol area;

  @override
  State<PatrolSheet> createState() => _PatrolSheetState();
}

class _PatrolSheetState extends State<PatrolSheet> {
  late final _number = TextEditingController(text: widget.area.number);

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final typed = _number.text.trim();
    if (!looksLikePatrolNumber(typed)) return;
    final SkiPatrol(:id, :name, :areas, :points) = widget.area;
    context.services.patrols.save(
      SkiPatrol(id: id, name: name, areas: areas, points: points, number: typed),
    );
    Navigator.pop(context);
  }

  void _remove() {
    context.services.patrols.remove(widget.area.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.skiPatrol(widget.area.name)),
      Labeled(
        S.patrolNumber,
        child: TextField(
          controller: _number,
          autofocus: true,
          maxLength: 30,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: InputDecoration(hintText: S.patrolHint, counterText: ''),
        ),
      ),
      const SizedBox(height: 12),
      Text(S.patrolNote),
      const SizedBox(height: 22),
      ListenableBuilder(
        listenable: _number,
        builder: (context, _) => FilledButton(
          onPressed: looksLikePatrolNumber(_number.text.trim()) ? _save : null,
          child: Text(S.save),
        ),
      ),
      if (widget.area.number != null) ...[
        const SizedBox(height: 10),
        OutlinedButton(onPressed: _remove, child: Text(S.remove)),
      ],
    ],
  );
}
