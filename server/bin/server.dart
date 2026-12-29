import 'dart:io';

import 'package:ski_together_server/server.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--version')) {
    stdout.writeln(serverVersion);
    return;
  }
  final config = ServerConfig.fromEnvironment();
  final server = SkiServer(config);
  await server.start();
  stdout.writeln('Ski Together $serverVersion on ${config.bind}:${server.port}, '
      'creating groups ${config.createCode.isEmpty ? 'is open to everyone' : 'needs the code'}');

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
