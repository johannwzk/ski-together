import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'route_strings.dart';

/// Over the map while the way for a new route takes a moment.
class SearchSign extends StatelessWidget {
  const SearchSign({super.key, required this.isSlow});

  final ValueListenable<bool> isSlow;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: isSlow,
    builder: (context, slow, _) => !slow
        ? const SizedBox.shrink()
        : Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(RouteS.loading, style: Theme.of(context).textTheme.titleMedium),
                  ),
                ],
              ),
            ),
          ),
  );
}
