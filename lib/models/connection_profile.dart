import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// A saved broker connection.
///
/// The password is deliberately NOT part of this class: it is stored in
/// secure storage (see `ProfileRepository`) and handed to the MQTT service
/// separately, so it can never end up in a log line, a `toString()` or the
/// plain-text preferences file by accident.
class ConnectionProfile {
  const ConnectionProfile({
    required this.id,
    required this.name,
    required this.host,
    this.port = defaultPort,
    this.username = '',
    required this.clientId,
    this.useTls = false,
    this.useWebSocket = false,
    this.webSocketPath = defaultWebSocketPath,
    this.topicFilter = defaultTopicFilter,
    this.allowUntrustedCertificate = false,
  });

  static const defaultPort = 1883;
  static const defaultTlsPort = 8883;
  static const defaultWebSocketPath = '/mqtt';
  static const defaultTopicFilter = '#';

  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String clientId;
  final bool useTls;
  final bool useWebSocket;
  final String webSocketPath;

  /// One or more topic filters, separated by commas.
  final String topicFilter;

  /// Skip certificate validation (self-signed brokers). Ignored on web, where
  /// the browser decides. Off by default.
  final bool allowUntrustedCertificate;

  static String newId() => _uuid.v4();

  /// A fresh, collision-resistant MQTT client id (max 23 chars, which every
  /// broker accepts).
  static String generateClientId() =>
      'mqttv_${_uuid.v4().replaceAll('-', '').substring(0, 12)}';

  String get displayName => name.trim().isEmpty ? '$host:$port' : name.trim();

  /// Individual topic filters parsed from [topicFilter].
  List<String> get topicFilters => splitTopicFilters(topicFilter);

  ConnectionProfile copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? username,
    String? clientId,
    bool? useTls,
    bool? useWebSocket,
    String? webSocketPath,
    String? topicFilter,
    bool? allowUntrustedCertificate,
  }) {
    return ConnectionProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      clientId: clientId ?? this.clientId,
      useTls: useTls ?? this.useTls,
      useWebSocket: useWebSocket ?? this.useWebSocket,
      webSocketPath: webSocketPath ?? this.webSocketPath,
      topicFilter: topicFilter ?? this.topicFilter,
      allowUntrustedCertificate:
          allowUntrustedCertificate ?? this.allowUntrustedCertificate,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'host': host,
    'port': port,
    'username': username,
    'clientId': clientId,
    'useTls': useTls,
    'useWebSocket': useWebSocket,
    'webSocketPath': webSocketPath,
    'topicFilter': topicFilter,
    'allowUntrustedCertificate': allowUntrustedCertificate,
  };

  factory ConnectionProfile.fromJson(Map<String, Object?> json) {
    return ConnectionProfile(
      id: json['id'] as String? ?? newId(),
      name: json['name'] as String? ?? '',
      host: json['host'] as String? ?? '',
      port: json['port'] as int? ?? defaultPort,
      username: json['username'] as String? ?? '',
      clientId: json['clientId'] as String? ?? generateClientId(),
      useTls: json['useTls'] as bool? ?? false,
      useWebSocket: json['useWebSocket'] as bool? ?? false,
      webSocketPath: json['webSocketPath'] as String? ?? defaultWebSocketPath,
      topicFilter: json['topicFilter'] as String? ?? defaultTopicFilter,
      allowUntrustedCertificate:
          json['allowUntrustedCertificate'] as bool? ?? false,
    );
  }

  @override
  String toString() =>
      'ConnectionProfile($displayName, tls=$useTls, ws=$useWebSocket)';
}

/// Splits `"a/b, c/#"` into `['a/b', 'c/#']`, dropping blanks.
List<String> splitTopicFilters(String raw) => raw
    .split(',')
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList(growable: false);
