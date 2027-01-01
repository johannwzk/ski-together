import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_api.dart';
import '../../common/busy_button.dart';
import '../../common/menu_at.dart';
import '../../common/section.dart';
import '../../common/sheets.dart';
import '../../services.dart';
import '../../strings.dart';
import '../../theme/colors.dart';
import 'photo_page.dart';

/// What the person adds to a day: a few words and photos.
class DayNotes extends StatelessWidget {
  const DayNotes({super.key, required this.day});

  final SessionSummary day;

  Future<void> _write(BuildContext context) => showSkiSheet<void>(
    context,
    (_) => _NoteSheet(
      note: day.note,
      onSave: (note) => context.services.sessions.setNote(day.id, note),
    ),
  );

  Future<void> _addPhotos(BuildContext context) async {
    try {
      await context.services.sessions.addPhotos(day.id);
    } on Exception {
      if (context.mounted) showMessage(context, S.photosFailed);
    }
  }

  Future<void> _holdPhoto(BuildContext context, int photo, Offset at) async {
    final delete = await showMenuAt(context, at, [
      PopupMenuItem(value: true, height: 56, child: Text(S.photoDelete)),
    ]);
    if (delete == null || !context.mounted) return;
    await deletePhoto(context, photo);
  }

  @override
  Widget build(BuildContext context) {
    final photos = day.photos;
    return Section(
      title: S.notesTitle,
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (day.note.isNotEmpty) ...[
            InkWell(
              onTap: () => _write(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(day.note, style: Theme.of(context).textTheme.bodyLarge)),
                    const SizedBox(width: 12),
                    Icon(
                      Icons.edit_outlined,
                      color: context.colors.soft,
                      semanticLabel: S.noteEdit,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (photos.isNotEmpty) ...[
            SizedBox(
              height: 148,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => Semantics(
                  button: true,
                  label: S.photo(i + 1, photos.length),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox.square(
                      dimension: 148,
                      child: GestureDetector(
                        onTap: () => openPhotos(context, day: day.id, first: i),
                        onLongPressStart: (d) => _holdPhoto(context, photos[i], d.globalPosition),
                        child: DayPhoto(photos[i], key: ValueKey(photos[i]), height: 148),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _SideBySide([
              if (day.note.isEmpty) _Add(Icons.edit_outlined, S.noteAdd, () => _write(context)),
              _Add(Icons.add_photo_alternate_outlined, S.photosAdd, () => _addPhotos(context)),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Buttons next to each other, or below each other if a language or large text needs it.
class _SideBySide extends StatelessWidget {
  const _SideBySide(this.buttons);

  final List<_Add> buttons;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final width = (room.maxWidth - _gap * (buttons.length - 1)) / buttons.length;
      final row = buttons.every((b) => b.widthIn(context) <= width);
      return Flex(
        direction: row ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: row ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: _gap,
        children: [for (final b in buttons) row ? Expanded(child: b) : b],
      );
    },
  );
}

class _Add extends StatelessWidget {
  const _Add(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  static const _side = 12.0, _gap = 8.0, _icon = 24.0;

  /// What it needs to show its text in one line.
  double widthIn(BuildContext context) {
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: Theme.of(context).outlinedButtonTheme.style?.textStyle?.resolve(const {}),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = text.width;
    text.dispose();
    return width + 2 * _side + _gap + _icon + 4;
  }

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: _side)),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: _icon),
        const SizedBox(width: _gap),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}

/// A photo of a day from the phone's database.
class DayPhoto extends StatefulWidget {
  const DayPhoto(this.id, {super.key, this.height, this.fit = BoxFit.cover});

  final int id;

  /// Decoded only as large as it is shown.
  final double? height;
  final BoxFit fit;

  @override
  State<DayPhoto> createState() => _DayPhotoState();
}

class _DayPhotoState extends State<DayPhoto> {
  Future<Uint8List?>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= context.services.sessions.photo(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    // A photo shown in a square may be much wider than high, or the other way round.
    final pixels = height == null ? null : (height * MediaQuery.devicePixelRatioOf(context)).ceil();
    return FutureBuilder(
      future: _data,
      builder: (context, loaded) => switch (loaded.data) {
        final data? => Image(
          image: pixels == null
              ? MemoryImage(data)
              : ResizeImage(
                  MemoryImage(data),
                  width: pixels * 2,
                  height: pixels * 2,
                  policy: ResizeImagePolicy.fit,
                ) as ImageProvider,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const _NoPhoto(),
        ),
        _ => ColoredBox(color: context.colors.sunken),
      },
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.sunken,
    child: Icon(Icons.broken_image_outlined, color: context.colors.soft),
  );
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.note, required this.onSave});

  final String note;
  final Future<void> Function(String note) onSave;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.onSave(_note.text.trim());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.noteTitle),
      TextField(
        controller: _note,
        autofocus: true,
        minLines: 4,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: S.noteHint),
      ),
      const SizedBox(height: 18),
      BusyButton(label: S.save, onPressed: _save),
    ],
  );
}
