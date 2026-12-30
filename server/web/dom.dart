import 'dart:js_interop';

import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/src/texts.dart';
import 'package:web/web.dart' as web;

/// In the language that the server has chosen for this page.
final t = Texts((web.document.documentElement! as web.HTMLElement).lang);

/// Elements are built here and never from HTML text, so names stay names.
web.HTMLElement el(
  String tag, {
  String? className,
  String? text,
  List<web.Element> children = const [],
  void Function()? onClick,
}) {
  final e = web.document.createElement(tag) as web.HTMLElement;
  if (className != null) e.className = className;
  if (text != null) e.textContent = text;
  if (e.isA<web.HTMLButtonElement>()) (e as web.HTMLButtonElement).type = 'button';
  for (final child in children) {
    e.append(child);
  }
  if (onClick != null) e.addEventListener('click', ((web.Event _) => onClick()).toJS);
  return e;
}

/// For whoever looks into it later; each only once, the page draws every second.
void logError(Object error) {
  if (_logged.add('$error')) web.console.error('$error'.toJS);
}

final _logged = <String>{};

web.HTMLElement sourceLink(String text, String href) => el('a', text: text)
  ..setAttribute('href', href)
  ..setAttribute('target', '_blank')
  ..setAttribute('rel', 'noopener');

/// A 24 px picture; its paths take the text colour.
web.Element icon(String path) {
  const ns = 'http://www.w3.org/2000/svg';
  final shape = web.document.createElementNS(ns, 'path')..setAttribute('d', path);
  return web.document.createElementNS(ns, 'svg')
    ..setAttribute('viewBox', '0 0 24 24')
    ..setAttribute('aria-hidden', 'true')
    ..append(shape);
}

const closeIcon = 'M6 6L18 18M18 6L6 18';
const menuIcon = 'M5 12h.01M12 12h.01M19 12h.01';
const everybodyIcon = 'M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5';
const sosIcon = 'M12 3L22 20.5H2zM12 9.5v5M12 17.5h.01';
const shareIcon = 'M12 21s7-6.2 7-11.5a7 7 0 0 0-14 0C5 14.8 12 21 12 21zM12 9.5h.01';
const flagIcon = 'M6 21V4M6 5L18 9L6 13';
const routeIcon =
    'M6 18a2 2 0 1 0 0 .01M18 6a2 2 0 1 0 0 .01M8 18h7a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h7';

String messageIcon(MessageKind kind) => switch (kind) {
  MessageKind.waiting => 'M7 4h10M7 20h10M8 4c0 7 8 9 8 16M16 4c0 7-8 9-8 16',
  MessageKind.onBreak =>
    'M5 7h11v6a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4zM16 8.5h1.5a2.2 2.2 0 0 1 0 4.5H16M5 21h11',
  MessageKind.goingOn => 'M4 12h15M13 6l6 6-6 6',
  MessageKind.comeToMe => shareIcon,
  MessageKind.onMyWay => 'M5 6l6 6-6 6M13 6l6 6-6 6',
};

/// Writes only what changed, so that nothing moves under a finger.
void setText(web.Element e, String text) {
  if (e.textContent != text) e.textContent = text;
}

void show(web.Element e, bool visible) => e.toggleAttribute('hidden', !visible);
