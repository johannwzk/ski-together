/// Follows a group in the browser. `lib/src/follow_page.dart` writes the page around it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'api.dart';
import 'dom.dart';
import 'follow.dart';

final _page = web.document.documentElement! as web.HTMLElement;
final _code = _page.dataset['code'];
final _base = _page.dataset['base'];

/// The colours of the app, see `memberColors` in `app/lib/ui/theme/colors.dart`.
const _colors = [
  0x7C3AED,
  0xD6249F,
  0xF26B00,
  0x008C95,
  0x8D5524,
  0xF2B705,
  0x5C7A00,
  0x1E88E5, //
];

void main() {
  // Asked for while the name is typed, so that the map is there right after.
  final parts = loadParts(_base);
  if (_stored() case (final id, final token)?) {
    try {
      _follow(parts, id, token, null);
    } catch (e) {
      _failed(e);
    }
    return;
  }
  final form = web.document.getElementById('form');
  final name = web.document.getElementById('name') as web.HTMLInputElement?;
  if (form == null || name == null) return;
  name.value = _read('ski.name') ?? '';
  var busy = false;
  form.addEventListener(
    'submit',
    ((web.Event e) {
      e.preventDefault();
      if (busy) return;
      busy = true;
      unawaited(_join(parts, name).whenComplete(() => busy = false));
    }).toJS,
  );
  // Until here `lib/src/follow_page.dart` answers.
  _page.dataset['ready'] = 'yes';
}

Future<void> _join(Future<Parts> parts, web.HTMLInputElement field) async {
  final name = field.value.trim();
  if (name.isEmpty) return _say(t.nameMissing);
  _say(null);
  try {
    final membership = Membership.fromJson(
      await callServer(
        'POST',
        '/api/join',
        body: {
          'code': _code,
          'memberName': name,
          'color': _colors[Random().nextInt(_colors.length)],
          'follower': true,
        },
      ),
    );
    _write('ski.$_code', jsonEncode({'id': membership.memberId, 'token': membership.token}));
    _write('ski.name', name);
    field.blur();
    _follow(parts, membership.memberId, membership.token, membership.group);
  } on ApiFailure catch (e) {
    _say(t.failure(e.code));
  } catch (e) {
    _failed(e);
  }
}

/// An old browser may lack something. Silence would be worse than not knowing what.
void _failed(Object error) {
  logError(error);
  web.document.querySelector('.follow')?.remove();
  _page.classList.remove('joined');
  _say(t.didNotWork);
}

void _follow(Future<Parts> parts, String id, String token, GroupState? group) {
  _page.classList.add('joined');
  Follower(
    code: _code,
    ownId: id,
    token: token,
    parts: parts,
    onEnd: (why) {
      web.window.localStorage.removeItem('ski.$_code');
      if (why == null) {
        web.window.location.reload();
        return;
      }
      _page.classList.remove('joined');
      _say(why);
    },
  ).start(group);
}

/// Under the name field, or above everything when the invite is not valid any more.
void _say(String? text) {
  var place = web.document.getElementById('error');
  if (place == null) {
    if (text == null) return;
    place = web.document.createElement('p')
      ..id = 'error'
      ..className = 'error';
    web.document.getElementById('join')?.append(place);
  }
  place
    ..textContent = text ?? ''
    ..toggleAttribute('hidden', text == null);
}

(String, String)? _stored() {
  try {
    final json = jsonDecode(_read('ski.$_code')!) as Map<String, Object?>;
    return (json['id']! as String, json['token']! as String);
  } catch (_) {
    _page.classList.remove('joined');
    return null;
  }
}

String? _read(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

/// Where nothing may be stored, following works until the page is closed.
void _write(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {}
}
