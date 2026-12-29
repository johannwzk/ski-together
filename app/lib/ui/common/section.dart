import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// A block of content on the page, with an optional title.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 18),
  });

  static const margin = EdgeInsets.fromLTRB(12, 12, 12, 0);
  static const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16)));

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Material(
      color: context.colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: SizedBox(width: double.infinity, child: title == null ? child : _titled()),
      ),
    ),
  );

  Widget _titled() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsets.only(
          bottom: 10,
          left: padding.left == 0 ? 16 : 0,
          right: padding.right == 0 ? 16 : 0,
        ),
        child: Row(
          children: [
            Expanded(child: SectionTitle(title!)),
            ?trailing,
          ],
        ),
      ),
      child,
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium));
}
