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
    this.appUrl =
        'https://github.com/johannwzk/ski-together/releases/latest/download/ski-together.apk',
    this.appCertificate = '84:75:2F:2C:AF:92:DD:8E:89:87:DF:A0:B1:4E:56:27:F2:59:F7:DA:3D:05:98:32:60:11:10:E9:C2:7C:B9:A1',
    this.appleTeam = '',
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

  /// SHA-256 of the certificate the app is signed with. Android asks for it before it
  /// lets invite links open the app directly. Public, not a secret.
  final String appCertificate;

  /// The ten characters of the Apple developer team that signs the iPhone app. iOS asks
  /// for it, like Android for the certificate. Empty: no iPhone app opens the links.
  final String appleTeam;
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
      appCertificate: text('SKI_APP_CERTIFICATE', defaults.appCertificate),
      appleTeam: text('SKI_APPLE_TEAM', ''),
      maxGroups: number('SKI_MAX_GROUPS', defaults.maxGroups),
      maxMembers: number('SKI_MAX_MEMBERS', defaults.maxMembers),
    );
  }
}
