import 'package:material_ui/material_ui.dart';

import 'day/day_tab.dart';
import 'history/history_tab.dart';
import 'recording/issues.dart';
import 'strings.dart';
import 'together/together_tab.dart';

/// The three tabs. All stay alive, so that the map keeps its place.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.issues, this.initialTab = 0});

  final RecordingIssues issues;
  final int initialTab;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => _tab = 0);
    },
    child: Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          TogetherTab(issues: widget.issues),
          DayTab(issues: widget.issues),
          const HistoryTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: S.tabTogether,
          ),
          NavigationDestination(
            icon: Icon(Icons.speed_outlined),
            selectedIcon: Icon(Icons.speed_rounded),
            label: S.tabDay,
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: S.tabHistory,
          ),
        ],
      ),
    ),
  );
}
