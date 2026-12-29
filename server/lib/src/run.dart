import 'dart:async';
import 'dart:io';

import 'config.dart';
import 'server.dart';
import 'web_files.dart';

/// The program. [web] are the files for following in the browser, if they were built in.
Future<void> runServer(List<String> args, {WebFiles? web}) async {
  if (args.contains('--version')) {
    stdout.writeln(serverVersion);
    return;
  }
  final config = ServerConfig.fromEnvironment();
  final server = SkiServer(config, web: web);
  // An unexpected error must not end the server for all groups.
  final started = Completer<void>();
  runZonedGuarded(
    () => server.start().then(started.complete, onError: started.completeError),
    (e, stack) => stderr.writeln('Unexpected error: ${e.runtimeType}\n$stack'),
  );
  await started.future;
  stdout.writeln(
    'Ski Together $serverVersion on ${config.bind}:${server.port}, '
    'creating groups ${config.createCode.isEmpty ? 'is open to everyone' : 'needs the code'}',
  );

  var stopping = false;
  Future<void> stop(ProcessSignal _) async {
    if (stopping) return;
    stopping = true;
    await server.stop();
    exit(0);
  }

  ProcessSignal.sigterm.watch().listen(stop);
  ProcessSignal.sigint.watch().listen(stop);
}
