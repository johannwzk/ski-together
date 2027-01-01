import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app_api.dart';
import '../../services.dart';
import '../../strings.dart';
import 'day_notes.dart';

/// Shows the photos of [day] large, beginning with number [first].
void openPhotos(BuildContext context, {required String day, required int first}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoPage(day: day, first: first),
      ),
    );

/// Deletes a photo and offers to undo that. Returns whether it was still there.
Future<bool> deletePhoto(BuildContext context, int photo) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = await context.services.sessions.deletePhoto(photo);
  if (undo == null) return false;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(S.photoDeleted),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: S.undo, onPressed: undo),
      ),
    );
  return true;
}

class PhotoPage extends StatefulWidget {
  const PhotoPage({super.key, required this.day, required this.first});

  final String day;
  final int first;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  late final _pages = PageController(initialPage: widget.first);
  late int _shown = widget.first;

  /// Enlarged, a photo is moved with the finger instead of changing to the next one.
  bool _enlarged = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _delete(List<int> photos) async {
    final navigator = Navigator.of(context);
    if (await deletePhoto(context, photos[_shown]) && photos.length == 1) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<SessionSummary>>(
    valueListenable: context.services.sessions.sessions,
    builder: (context, all, _) {
      final photos = all.where((d) => d.id == widget.day).firstOrNull?.photos ?? const [];
      if (_shown >= photos.length && photos.isNotEmpty) _shown = photos.length - 1;
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          actionsIconTheme: const IconThemeData(color: Colors.white),
          systemOverlayStyle: SystemUiOverlayStyle.light,
          title: Text(
            photos.length < 2 ? '' : S.photo(_shown + 1, photos.length),
            style: Theme.of(context).textTheme.titleMedium!.copyWith(color: Colors.white),
          ),
          actions: [
            if (photos.isNotEmpty)
              IconButton(
                tooltip: S.photoDelete,
                onPressed: () => _delete(photos),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
          ],
        ),
        body: PageView.builder(
          controller: _pages,
          physics: _enlarged ? const NeverScrollableScrollPhysics() : null,
          onPageChanged: (i) => setState(() => _shown = i),
          itemCount: photos.length,
          itemBuilder: (context, i) => _Zoom(
            key: ValueKey(photos[i]),
            onEnlarged: (enlarged) {
              if (enlarged != _enlarged) setState(() => _enlarged = enlarged);
            },
            child: DayPhoto(photos[i], fit: BoxFit.contain),
          ),
        ),
      );
    },
  );
}

class _Zoom extends StatefulWidget {
  const _Zoom({super.key, required this.child, required this.onEnlarged});

  final Widget child;
  final ValueChanged<bool> onEnlarged;

  @override
  State<_Zoom> createState() => _ZoomState();
}

class _ZoomState extends State<_Zoom> {
  final _view = TransformationController();

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: _view,
    maxScale: 5,
    onInteractionEnd: (_) => widget.onEnlarged(_view.value.getMaxScaleOnAxis() > 1.01),
    child: SizedBox.expand(child: widget.child),
  );
}
