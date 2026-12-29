import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Tells how high [child] has become, so that something else can make room for it.
class HeightReporter extends SingleChildRenderObjectWidget {
  const HeightReporter({super.key, required this.onHeight, required super.child});

  /// Called after the frame in which the height changed.
  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderHeightReporter).onHeight = onHeight;
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _told;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _told) return;
    final height = _told = size.height;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached && height == _told) onHeight(height);
    });
  }
}
