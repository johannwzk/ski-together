import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// The WebSocket to one phone or program. It costs little memory whatever the other side
/// does: messages wait here one at a time, and only pings may come in.
class LiveSocket {
  LiveSocket._(this.memberId, this.address, this._socket, this._ws, this._stuckAfter);

  /// The address in [address] is only kept to count connections.
  static Future<LiveSocket> upgrade(
    HttpRequest request, {
    required String memberId,
    required String address,
    Duration stuckAfter = const Duration(minutes: 1),
  }) async {
    final guarded = _GuardedRequest(request);
    final ws = await WebSocketTransformer.upgrade(guarded)
      ..pingInterval = const Duration(seconds: 25);
    return LiveSocket._(memberId, address, guarded.response.socket, ws, stuckAfter);
  }

  final String memberId;
  final String address;
  final Socket _socket;
  final WebSocket _ws;
  final Duration _stuckAfter;

  String? _next;
  bool _sending = false;

  /// Set once it should hang up.
  int? _endCode;
  void Function() _onDone = () {};

  /// [onDone] may be called more than once.
  void listen({required void Function() onDone}) {
    _onDone = onDone;
    _ws.listen((_) {}, onDone: onDone, onError: (_) => onDone(), cancelOnError: true);
  }

  void _drop() {
    _endCode ??= WebSocketStatus.goingAway;
    _next = null;
    _socket.destroy();
    // The WebSocket does not notice this by itself.
    _onDone();
  }

  /// Sends the whole state. A slow reader misses states in between, never the newest.
  void send(String message) {
    if (_endCode != null) return;
    _next = message;
    unawaited(_work());
  }

  /// Sends [message] as the last one, if there is one, and hangs up.
  void end([String? message, int code = WebSocketStatus.normalClosure]) {
    if (_endCode != null) return;
    _endCode = code;
    _next = message;
    // Closing politely needs the other side; this doesn't.
    Timer(const Duration(seconds: 10), _drop);
    unawaited(_work());
  }

  Future<void> _work() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_next != null) {
        final message = Stream.value(_next);
        _next = null;
        final stuck = Timer(_stuckAfter, _drop);
        // Unlike add, this waits until the network has room.
        await _ws.addStream(message).whenComplete(stuck.cancel);
      }
      if (_endCode case final code?) await _ws.close(code);
    } on Object {
      _drop();
    } finally {
      _sending = false;
    }
  }
}

/// What [WebSocketTransformer] needs of a request, to put a [_PingsOnlySocket] in between.
class _GuardedRequest implements HttpRequest {
  _GuardedRequest(this._request) : response = _GuardedResponse(_request.response);

  final HttpRequest _request;
  @override
  final _GuardedResponse response;
  @override
  String get method => _request.method;
  @override
  HttpHeaders get headers => _request.headers;
  @override
  Uri get requestedUri => _request.requestedUri;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GuardedResponse implements HttpResponse {
  _GuardedResponse(this._response);

  final HttpResponse _response;
  late final Socket socket;
  @override
  HttpHeaders get headers => _response.headers;
  @override
  int get statusCode => _response.statusCode;
  @override
  set statusCode(int value) => _response.statusCode = value;
  @override
  Future<void> close() => _response.close();
  @override
  Future<Socket> detachSocket({bool writeHeaders = true}) async =>
      socket = _PingsOnlySocket(await _response.detachSocket(writeHeaders: writeHeaders));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Hangs up on whoever sends messages, or more pings than anybody needs. Dart would collect
/// a message in memory until it is complete, however long it gets.
class _PingsOnlySocket extends StreamView<Uint8List> implements Socket {
  _PingsOnlySocket(Socket socket) : this._(socket, _PingFilter());

  _PingsOnlySocket._(this._socket, _PingFilter filter)
    : super(
        _socket.takeWhile((data) {
          if (filter.allows(data)) return true;
          Timer.run(_socket.destroy);
          return false;
        }),
      ) {
    // The system would otherwise hold megabytes for a slow reader.
    if (Platform.isLinux) {
      const sendBuffer = 7;
      _socket.setRawOption(
        RawSocketOption.fromInt(RawSocketOption.levelSocket, sendBuffer, 128 * 1024),
      );
    }
  }

  final Socket _socket;

  @override
  Future<void> addStream(Stream<List<int>> stream) => _socket.addStream(stream);
  @override
  void add(List<int> data) => _socket.add(data);
  @override
  Future<void> flush() => _socket.flush();
  @override
  Future<void> close() => _socket.close();
  @override
  void destroy() => _socket.destroy();
  @override
  Future<void> get done => _socket.done;
  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;
  @override
  int get remotePort => _socket.remotePort;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PingFilter {
  static const _bytesPerMinute = 4096;

  final _minute = Stopwatch()..start();
  int _received = 0;
  bool _inHeader = false;

  /// What is left of the current frame.
  int _skip = 0;

  bool allows(Uint8List data) {
    if (_minute.elapsed.inMinutes > 0) {
      _minute.reset();
      _received = 0;
    }
    _received += data.length;
    if (_received > _bytesPerMinute) return false;
    var i = 0;
    while (i < data.length) {
      if (_skip > 0) {
        final n = _skip < data.length - i ? _skip : data.length - i;
        _skip -= n;
        i += n;
        continue;
      }
      if (_inHeader) {
        // The second byte holds the length, at most 125 for a ping. A 4 byte mask follows.
        _skip = 4 + (data[i] & 0x7f);
      } else if (data[i] & 0x0f < 8) {
        return false; // Text, binary or a continued message; 8 to 10 are close, ping and pong.
      }
      _inHeader = !_inHeader;
      i++;
    }
    return true;
  }
}
