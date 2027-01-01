import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../services.dart';
import '../settings/shown_page.dart';
import '../strings.dart';

/// A part of the screen that a long press can hide. Hiding it is up to whoever builds it, see
/// `context.shows`.
class Hideable extends StatelessWidget {
  const Hideable(this.part, {super.key, required this.child});

  final ShownPart part;
  final Widget child;

  Future<void> _ask(BuildContext context, Offset at) async {
    Feedback.forLongPress(context);
    final screen = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final place = screen.globalToLocal(at);
    final store = context.services.settings;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final hide = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromSize(place & Size.zero, screen.size),
      items: [
        PopupMenuItem(
          value: true,
          height: 60,
          child: _Choice(Icons.visibility_off_outlined, S.hidePart(S.shownParts[part]!)),
        ),
        PopupMenuItem(value: false, height: 60, child: _Choice(Icons.tune_rounded, S.chooseShown)),
      ],
    );
    if (hide == null) return;
    if (!hide) {
      await navigator.push(MaterialPageRoute<void>(builder: (_) => const ShownPage()));
      return;
    }
    await store.update(
      store.settings.value.copyWith(hidden: {...store.settings.value.hidden, part}),
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(S.partHidden(S.shownParts[part]!)),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: S.undo,
            onPressed: () => store.update(
              store.settings.value.copyWith(hidden: {...store.settings.value.hidden}..remove(part)),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onLongPressStart: (d) => _ask(context, d.globalPosition),
    child: child,
  );
}

class _Choice extends StatelessWidget {
  const _Choice(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon),
      const SizedBox(width: 14),
      Flexible(child: Text(text)),
    ],
  );
}
