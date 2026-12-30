import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'api.dart';
import 'dom.dart';
import 'follow.dart';

/// Behind the three dots.
class Menu {
  Menu({required this.link, required this.onLeave}) {
    final apple = RegExp('iPhone|iPad|Macintosh').hasMatch(web.window.navigator.userAgent);
    root = el(
      'dialog',
      children: [
        _invite,
        if (!fromHomeScreen && web.window.innerWidth < 800)
          el(
            'details',
            children: [
              el('summary', text: t.homeScreen),
              el('p', text: apple ? t.homeScreenApple : t.homeScreenOther),
            ],
          ),
        _leave,
        _error,
        el('button', className: 'item', text: t.close, onClick: () => root.close()),
        el(
          'p',
          className: 'small',
          children: [
            _source('OpenStreetMap', 'https://www.openstreetmap.org/copyright'),
            _source('OpenMapTiles', 'https://openmaptiles.org/'),
            _source('OpenSkiMap', 'https://openskimap.org/'),
            _source(t.terrain, 'https://github.com/tilezen/joerd/blob/master/docs/attribution.md'),
            _source('MapLibre', '${_base}maplibre-gl-license.txt'),
            _source('Barlow', '${_base}Barlow-license.txt'),
            _source('Ski Together', 'https://github.com/johannwzk/ski-together'),
          ],
        ),
      ],
    ) as web.HTMLDialogElement;
    root.addEventListener(
      'click',
      ((web.Event e) {
        if (e.target == root) root.close();
      }).toJS,
    );
  }

  final String Function() link;
  final Future<void> Function() onLeave;

  late final web.HTMLDialogElement root;
  late final _invite = el('button', className: 'item', text: t.inviteFriends, onClick: invite);
  late final _leave = el('button', className: 'item danger', onClick: _leaveTapped);
  final _error = el('p', className: 'error');
  bool _sure = false;

  static String get _base => (web.document.documentElement! as web.HTMLElement).dataset['base'];

  static web.HTMLElement _source(String name, String href) => sourceLink(name, href);

  void open() {
    _sure = false;
    setText(_invite, t.inviteFriends);
    setText(_leave, t.stopFollowing);
    show(_error, false);
    root.showModal();
  }

  /// The phone's own way to share, or a copied link where there is none.
  void invite() => unawaited(_share());

  Future<void> _share() async {
    final navigator = web.window.navigator;
    if (navigator.has('share')) {
      try {
        await navigator.share(web.ShareData(url: link())).toDart;
      } catch (_) {
        // Closed without choosing anybody.
      }
      return;
    }
    if (!root.open) open();
    try {
      await navigator.clipboard.writeText(link()).toDart;
      setText(_invite, t.linkCopied);
    } catch (_) {
      setText(_invite, link());
    }
  }

  void _leaveTapped() {
    if (!_sure) {
      _sure = true;
      setText(_leave, t.stopFollowingSure);
      return;
    }
    unawaited(() async {
      try {
        await onLeave();
      } on ApiFailure catch (e) {
        setText(_error, t.failure(e.code));
        show(_error, true);
      }
    }());
  }
}
