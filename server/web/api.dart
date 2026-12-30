import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'status.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.status, this.code);

  /// 0 when the server could not be reached.
  final int status;

  /// What went wrong, in the words of the server's protocol; see `Texts.failure`.
  final String code;
}

const _unreachable = ApiFailure(0, 'offline');

var _gap = Duration.zero;

/// The time by the server's clock. The one of a phone may be wrong, and then the others would
/// not see its place, and everybody's would look newer or older than it is.
DateTime serverNow() => DateTime.now().add(_gap);

void _setClock(String? millis) {
  if (int.tryParse(millis ?? '') case final time?) {
    _gap = clockGap(DateTime.fromMillisecondsSinceEpoch(time), DateTime.now(), _gap);
  }
}

/// Calls the server this page came from.
Future<Map<String, Object?>> callServer(
  String method,
  String path, {
  Map<String, Object?>? body,
  String? token,
}) async {
  final headers = web.Headers();
  if (token != null) headers.set('authorization', 'Bearer $token');
  if (body != null) headers.set('content-type', 'application/json');
  // `AbortSignal.timeout` is missing before iOS 16.
  final control = web.AbortController();
  final late = Timer(const Duration(seconds: 15), () => control.abort());
  final int status;
  final String text;
  final String? time;
  try {
    (status, text, time) = await _fetch(
      path,
      web.RequestInit(
        method: method,
        headers: headers,
        body: body == null ? null : jsonEncode(body).toJS,
        signal: control.signal,
      ),
    );
  } finally {
    late.cancel();
  }
  _setClock(time);
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw _unreachable;
  }
  if (json is! Map<String, Object?>) throw _unreachable;
  if (status != 200) throw ApiFailure(status, '${json['error']}');
  return json;
}

/// The content at [url], null when there is none.
Future<Object?> loadJson(String url) async {
  final (status, text, _) = await _fetch(url, web.RequestInit());
  if (status == 404) return null;
  if (status != 200) throw ApiFailure(status, 'internal');
  return jsonDecode(text);
}

Future<(int, String, String?)> _fetch(String url, web.RequestInit init) async {
  try {
    final response = await web.window.fetch(url.toJS, init).toDart;
    return (
      response.status,
      (await response.text().toDart).toDart,
      response.headers.get('server-time'),
    );
  } catch (_) {
    throw _unreachable;
  }
}
