import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// A white block on the grey page with an optional title. Sections run the full
/// width and are separated by the page colour, not by floating cards.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 20),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 10),
    color: context.colors.surface,
    padding: padding,
    child: title == null
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  bottom: 14,
                  left: padding.left == 0 ? 20 : 0,
                  right: padding.right == 0 ? 20 : 0,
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
          ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium));
}
