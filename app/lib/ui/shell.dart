import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../app_api.dart';
import 'day/day_tab.dart';
import 'help/help_page.dart';
import 'history/history_tab.dart';
import 'recording/issues.dart';
import 'services.dart';
import 'strings.dart';
import 'together/together_tab.dart';

/// The three tabs, next to each other like pages. The app opens on "My day".
class Shell extends StatefulWidget {
  const Shell({super.key, required this.issues, this.withFriends = false});

  final RecordingIssues issues;

  /// Starts with the friends instead, for somebody who has just joined them.
  final bool withFriends;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  static const _together = 0, _day = 1;

  late int _tab = widget.withFriends ? _together : _day;
  late final _pages = PageController(initialPage: _tab);
  // The same for the whole life of the shell; the app builds a new one for others.
  late final _services = context.getInheritedWidgetOfExactType<Services>()!.services;
  late RecorderStatus _status;

  /// Something in the group that is to be shown on the map.
  late final Listenable _onMap;

  /// On the way to a tapped tab, the pages in between do not count.
  bool _travelling = false;
  Drag? _drag;

  /// The panel with the friends is all the way down.
  late bool _mapOnly = _services.settings.settings.value.panelLow;

  /// How many touch the pages. Two zoom the map, and one of them often starts on the panel.
  int _fingers = 0;

  /// Whether no page or sheet lies on top.
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _status = _services.recorder.live.value.status;
    _services.recorder.live.addListener(_onRecorder);
    _onMap = Listenable.merge([_services.group.showMeet, _services.group.showMember])
      ..addListener(_onMapWanted);
    _services.skiTimes?.showDay.addListener(_onShowDay);
    _services.group.showHelp.addListener(_onShowHelp);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onMapWanted();
      _onShowDay();
      _onShowHelp();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _open = ModalRoute.isCurrentOf(context) ?? true;
    _tellWatched();
  }

  @override
  void dispose() {
    _services.group.watched.value = false;
    _services.recorder.live.removeListener(_onRecorder);
    _onMap.removeListener(_onMapWanted);
    _services.skiTimes?.showDay.removeListener(_onShowDay);
    _services.group.showHelp.removeListener(_onShowHelp);
    _pages.dispose();
    super.dispose();
  }

  void showGroup() => _show(_together);

  /// Who sees what the friends say in the panel needs no notifications about it.
  void _tellWatched() => _services.group.watched.value = _open && _tab == _together && !_mapOnly;

  void _onMapOnly(bool mapOnly) {
    _mapOnly = mapOnly;
    _tellWatched();
  }

  void _onFinger(int change) {
    final zoomed = _zooms;
    _fingers += change;
    if (_zooms != zoomed) setState(() {});
  }

  bool get _zooms => _fingers > 1 && _tab == _together;

  void _setTab(int tab) {
    setState(() => _tab = tab);
    _tellWatched();
  }

  /// The notification about the meeting point or a friend was tapped; the map does the rest.
  void _onMapWanted() {
    final group = _services.group;
    if (!mounted || (!group.showMeet.value && group.showMember.value == null)) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    showGroup();
  }

  /// The notification about a recording that started by itself was tapped.
  void _onShowDay() {
    final showDay = _services.skiTimes?.showDay;
    if (!mounted || showDay == null || !showDay.value) return;
    showDay.value = false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _show(_day);
  }

  /// The notification about my own call for help was tapped.
  void _onShowHelp() {
    final group = _services.group;
    if (!mounted || !group.showHelp.value) return;
    group.showHelp.value = false;
    if (!(group.myHelp.value?.ended ?? true)) returnToHelp(context);
  }

  /// Whoever starts a day alone wants to see its numbers. With friends or a
  /// route on the map, the map stays.
  void _onRecorder() {
    final before = _status;
    _status = _services.recorder.live.value.status;
    if (before != RecorderStatus.idle || _status != RecorderStatus.recording) return;
    final needsMap =
        _services.group.view.value.inGroup || _services.routes.book.value.following != null;
    if (_tab == _together && !needsMap) _show(_day);
  }

  Future<void> _show(int tab) async {
    if (tab == _tab) return;
    _setTab(tab);
    _travelling = true;
    await _pages.animateToPage(
      tab,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
    // Another tap may have changed the way, or a finger stopped the pages.
    if (!mounted || _tab != tab) return;
    _travelling = false;
    _setTab(_pages.page!.round());
  }

  void _onPage(int page) {
    if (!_travelling) _setTab(page);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == _day,
    onPopInvokedWithResult: (popped, _) {
      // The map first lets go of a friend; see [TogetherTab.onBack].
      if (!popped && _tab != _together) _show(_day);
    },
    child: Scaffold(
      body: Listener(
        onPointerDown: (_) => _onFinger(1),
        onPointerUp: (_) => _onFinger(-1),
        onPointerCancel: (_) => _onFinger(-1),
        child: PageView(
          controller: _pages,
          onPageChanged: _onPage,
          physics: _zooms ? const NeverScrollableScrollPhysics() : null,
          // Has the pages next door ready, so that a swipe never shows an empty one.
          allowImplicitScrolling: true,
          children: [
            for (final (i, tab) in [
              TogetherTab(issues: widget.issues, onBack: () => _show(_day), onMapOnly: _onMapOnly),
              DayTab(issues: widget.issues),
              const HistoryTab(),
            ].indexed)
              _Page(active: i == _tab, child: tab),
          ],
        ),
      ),
      // The bar moves the pages too: on the map it is the easiest place to swipe.
      bottomNavigationBar: GestureDetector(
        onHorizontalDragStart: (d) => _drag = _pages.position.drag(d, () => _drag = null),
        onHorizontalDragUpdate: (d) => _drag?.update(d),
        onHorizontalDragEnd: (d) => _drag?.end(d),
        onHorizontalDragCancel: () => _drag?.cancel(),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _show,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.map_outlined),
              selectedIcon: const Icon(Icons.map_rounded),
              label: S.tabTogether,
            ),
            NavigationDestination(
              icon: const Icon(Icons.speed_outlined),
              selectedIcon: const Icon(Icons.speed_rounded),
              label: S.tabDay,
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month_rounded),
              label: S.tabHistory,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Stays alive off screen, so that the map keeps its place and is never loaded twice.
class _Page extends StatefulWidget {
  const _Page({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(enabled: widget.active, child: widget.child);
  }
}
