import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'dom.dart';
import 'icons.dart';
import 'map.dart';
import 'status.dart';

/// How far the list is pulled up.
enum Pull { low, half, full }

/// The list over the map: pulled up on a phone, at the side on a computer.
class Panel {
  Panel({
    required this.onPerson,
    required this.onMeet,
    required this.onRoute,
    required this.onShare,
    required this.onMenu,
    required this.onInvite,
    required this.onMoved,
  }) {
    _head = el(
      'header',
      children: [
        el('div', className: 'grip'),
        _title,
        el('button', className: 'round flat', children: [icon(menuIcon)], onClick: onMenu)
          ..setAttribute('aria-label', 'More'),
      ],
    );
    _list = el(
      'div',
      className: 'list',
      children: [_meet, _route, _rows, _alone, _share, _watchers],
    );
    root = el('section', className: 'panel', children: [_head, _list]);
    _pullable();
    web.window.addEventListener('resize', ((web.Event _) => pull(_at)).toJS);
  }

  final void Function(String memberId) onPerson;
  final void Function() onMeet, onRoute, onShare, onMenu, onInvite;

  /// Called with the height that covers the map from below.
  final void Function(double height) onMoved;

  late final web.HTMLElement root, _head, _list;
  final _title = el('h1');
  final _rows = el('div');
  final _watchers = el('p', className: 'small');
  final _people = <String, _Row>{};
  var _order = '';
  String? _followed;

  final _meetTitle = el('b'), _meetNote = el('span');
  late final _meet = _tile(flagIcon, [_meetTitle, _meetNote], () => onMeet());
  final _routeTitle = el('b'), _routeNote = el('span');
  late final _route = _tile(routeIcon, [_routeTitle, _routeNote], () => onRoute());
  final _shareTitle = el('b'), _shareNote = el('span');
  late final _share = _tile(shareIcon, [_shareTitle, _shareNote], () => onShare());
  late final _alone = el(
    'div',
    className: 'alone',
    children: [
      el('p', text: 'Nobody else is here yet.'),
      el('button', className: 'main', text: 'Invite friends', onClick: () => onInvite()),
    ],
  );

  static web.HTMLElement _tile(String path, List<web.Element> text, void Function() onClick) => el(
    'button',
    className: 'row tile',
    children: [
      el('span', className: 'dot sign', children: [icon(path)]),
      el('span', className: 'text', children: text),
    ],
    onClick: onClick,
  );

  void sharing(bool on, String? trouble) {
    setText(_shareTitle, on ? 'Sharing your location' : 'Share my location');
    setText(
      _shareNote,
      trouble ??
          (on
              ? 'Stops when your phone locks. Tap to stop now.'
              : 'Only while this page is open. It stops when your phone locks.'),
    );
    _share.setAttribute('aria-pressed', '$on');
  }

  void update(GroupState group, String ownId, List<FriendView> friends, String? followed) {
    setText(_title, group.name);
    String by(String id) {
      if (id == ownId) return ', set by you';
      final names = [
        for (final m in group.members)
          if (m.id == id) m.name,
      ];
      return names.isEmpty ? '' : ', set by ${names.first}';
    }

    final meet = group.meet;
    show(_meet, meet != null);
    if (meet != null) {
      setText(_meetTitle, meet.label.isEmpty ? 'Meeting point' : meet.label);
      final at = meet.at;
      setText(_meetNote, 'Meet here${at == null ? '' : ' at ${clock(at)}'}${by(meet.byMemberId)}');
    }
    final route = group.route;
    show(_route, route != null);
    if (route != null) {
      setText(_routeTitle, route.name.isEmpty ? 'Route' : route.name);
      setText(_routeNote, _stepsOf(route));
    }

    _people.removeWhere((id, row) {
      final gone = friends.every((f) => f.member.id != id);
      if (gone) row.root.remove();
      return gone;
    });
    for (final f in friends) {
      final id = f.member.id;
      (_people[id] ??= _Row(() => onPerson(id))).update(f, followed: followed == id);
    }
    final order = friends.map((f) => f.member.id).join(' ');
    if (order != _order) {
      for (final f in friends) {
        _rows.append(_people[f.member.id]!.root);
      }
      _order = order;
    }

    final others = [
      for (final m in group.members)
        if (m.id != ownId) m,
    ];
    show(_alone, others.isEmpty);
    final watching = [
      for (final m in others)
        if (watches(m)) m.name,
    ];
    show(_watchers, watching.isNotEmpty);
    setText(_watchers, 'Also following in the browser: ${watching.join(', ')}');
    if (!_moving && (_followed != followed || _at == Pull.half || _covered == 0)) {
      _followed = followed;
      pull(_at);
    }
  }

  /// The lifts and pistes in their order. The first stop is only where the route begins.
  static String _stepsOf(SharedRoute route) => [
    for (final s in route.stops.skip(1))
      if (s.label.isNotEmpty) s.label,
  ].join(' \u203a ');

  // Pulling the list up and down.

  Pull _at = Pull.half;
  double _covered = 0;
  var _moving = false;

  /// How much of the map is covered from below.
  double get covered => _covered;

  double _height(Pull at) {
    final screen = web.window.innerHeight.toDouble();
    final head = _head.offsetHeight.toDouble();
    final content = head + _list.scrollHeight;
    return switch (at) {
      Pull.low => math.min(content, head + 84),
      Pull.half => math.min(content, screen * 0.44),
      Pull.full => math.min(content, screen * 0.88),
    };
  }

  void pull(Pull at) {
    _at = at;
    root.classList.toggle('full', at == Pull.full);
    // The little that shows when pulled down is whoever is followed.
    if (at != Pull.full) {
      _list.scrollTop = at == Pull.low ? _people[_followed]?.root.offsetTop ?? 0 : 0;
    }
    _setHeight(_height(at));
  }

  void _setHeight(double height) {
    if ((height - _covered).abs() < 0.5) return;
    _covered = height;
    root.style.setProperty('--up', '${height}px');
    onMoved(height);
  }

  /// Fully pulled up the list scrolls, and only its head moves it down again.
  void _pullable() {
    double? startY;
    var startHeight = 0.0, lastY = 0.0, speed = 0.0, lastT = 0.0, pulled = false;
    root.addEventListener(
      'pointerdown',
      ((web.PointerEvent e) {
        pulled = false;
        final onHead = _head.contains(e.target as web.Node?);
        if (!e.isPrimary || _at == Pull.full && !onHead) return;
        startY = lastY = _y(e);
        lastT = e.timeStamp;
        startHeight = _covered;
        speed = 0;
        _moving = false;
      }).toJS,
    );
    // On the window, because a quick mouse is outside the list before it is caught.
    web.window.addEventListener(
      'pointermove',
      ((web.PointerEvent e) {
        final from = startY;
        if (from == null) return;
        final y = _y(e);
        if (!_moving) {
          if ((y - from).abs() < 6) return;
          _moving = true;
          root.setPointerCapture(e.pointerId);
          root.classList.add('moving');
        }
        final dt = e.timeStamp - lastT;
        if (dt > 0) speed = 0.6 * speed + 0.4 * (lastY - y) / dt;
        lastY = y;
        lastT = e.timeStamp;
        _setHeight((startHeight + from - y).clamp(_height(Pull.low), _height(Pull.full)));
      }).toJS,
    );
    void end(web.PointerEvent e) {
      startY = null;
      if (!_moving) return;
      _moving = false;
      pulled = true;
      root.classList.remove('moving');
      // Where a flick would come to rest.
      final aim = _covered + (e.timeStamp - lastT > 80 ? 0 : speed * 220);
      double off(Pull p) => (_height(p) - aim).abs();
      pull(Pull.values.reduce((a, b) => off(b) < off(a) ? b : a));
    }

    web.window.addEventListener('pointerup', end.toJS);
    web.window.addEventListener('pointercancel', end.toJS);
    // Letting go after a pull is no tap on what is under the finger.
    root.addEventListener(
      'click',
      ((web.Event e) {
        if (pulled) e.stopPropagation();
        pulled = false;
      }).toJS,
      true.toJS,
    );
    _head.addEventListener(
      'click',
      ((web.Event e) {
        if ((e.target as web.Element).closest('button') != null) return;
        pull(_at == Pull.low ? Pull.half : Pull.low);
      }).toJS,
    );
  }
}

/// Phones report parts of a pixel, which `clientY` of package:web does not expect.
double _y(web.PointerEvent e) => e.getProperty<JSNumber>('clientY'.toJS).toDartDouble;

/// People in the browser without a position are named in one line, not in the list.
bool watches(Member m) => m.follower && m.position == null;

class _Row {
  _Row(void Function() onClick) {
    root = el(
      'button',
      className: 'row',
      children: [
        _dot,
        el('span', className: 'text', children: [_name, _status, _note]),
      ],
      onClick: onClick,
    );
  }

  late final web.HTMLElement root;
  final _dot = el('span', className: 'dot');
  final _name = el('b'), _status = el('span'), _note = el('small');

  void update(FriendView f, {required bool followed}) {
    final color = f.member.color;
    setText(_dot, initialsOf(f.member.name));
    _dot.style
      ..setProperty('--own', cssColor(color))
      ..setProperty('--on-own', inkOn(color));
    setText(_name, f.member.name);
    setText(_status, f.status);
    setText(_note, f.note ?? '');
    show(_note, f.note != null);
    root.classList
      ..toggle('old', f.old)
      ..toggle('away', f.member.away);
    root.setAttribute('aria-pressed', '$followed');
  }
}

/// Space around the free part of the map, given the panel and the screen.
Covered coveredBy(Panel panel) => web.window.innerWidth >= 800
    ? (left: 384, top: 0, right: 0, bottom: 0)
    : (left: 0, top: 40, right: 0, bottom: panel.covered);
