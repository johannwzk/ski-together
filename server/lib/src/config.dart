import 'dart:io';

/// Settings, read from environment variables. See server/README.md.
class ServerConfig {
  const ServerConfig({
    this.name = 'Ski Together',
    this.bind = '127.0.0.1',
    this.port = 8770,
    this.dataDir = 'data',
    this.createCode = '',
    this.publicUrl,
    this.appUrl = 'https://github.com/johannwzk/ski-together/releases/latest',
    this.maxGroups = 500,
    this.maxMembers = 40,
  });

  final String name;
  final String bind;
  final int port;
  final String dataDir;

  /// Needed to create groups. Empty: everyone may.
  final String createCode;

  /// Address the outside world uses. Without it, it is taken from the request.
  final Uri? publicUrl;

  /// Where the invite page sends people who do not have the app.
  final String appUrl;
  final int maxGroups;
  final int maxMembers;

  static ServerConfig fromEnvironment([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    const defaults = ServerConfig();
    String text(String key, String fallback) {
      final v = env[key]?.trim();
      return v == null || v.isEmpty ? fallback : v;
    }

    int number(String key, int fallback) {
      final v = text(key, '$fallback');
      return int.tryParse(v) ?? (throw FormatException('$key is not a number: $v'));
    }

    final public = text('SKI_PUBLIC_URL', '');
    return ServerConfig(
      name: text('SKI_NAME', defaults.name),
      bind: text('SKI_BIND', defaults.bind),
      port: number('SKI_PORT', defaults.port),
      dataDir: text('SKI_DATA_DIR', defaults.dataDir),
      createCode: text('SKI_CREATE_CODE', ''),
      publicUrl: public.isEmpty ? null : Uri.parse(public),
      appUrl: text('SKI_APP_URL', defaults.appUrl),
      maxGroups: number('SKI_MAX_GROUPS', defaults.maxGroups),
      maxMembers: number('SKI_MAX_MEMBERS', defaults.maxMembers),
    );
  }
}
