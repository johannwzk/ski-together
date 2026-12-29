import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../services.dart';
import 'ski_plan.dart';

/// Builds with the plan for today and keeps it right while the time goes by. The
/// plan is null while the ski times are off.
class SkiPlanBuilder extends StatefulWidget {
  const SkiPlanBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, SkiPlan? plan) builder;

  @override
  State<SkiPlanBuilder> createState() => _SkiPlanBuilderState();
}

class _SkiPlanBuilderState extends State<SkiPlanBuilder> {
  // The same for the whole life of the shell.
  late final SkiTimesController? _controller = context
      .getInheritedWidgetOfExactType<Services>()!
      .services
      .skiTimes;
  late final AppLifecycleListener _lifecycle;
  late final Timer _clock;
  List<RecordingIssue> _missing = const [];

  @override
  void initState() {
    super.initState();
    // Permissions are given in the settings of the phone.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
    _controller?.times.addListener(_check);
    _controller?.skipped.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    _controller?.times.removeListener(_check);
    _controller?.skipped.removeListener(_check);
    _clock.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_controller?.times.value == null) return setState(() {});
    final missing = await _controller!.missing();
    if (mounted) setState(() => _missing = missing);
  }

  @override
  Widget build(BuildContext context) {
    final times = _controller?.times.value;
    return widget.builder(
      context,
      times == null
          ? null
          : SkiPlan(times, now: uiNow(), skipped: _controller!.skipped.value, missing: _missing),
    );
  }
}
