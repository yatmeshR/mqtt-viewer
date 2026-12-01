/// Everything a platform factory needs to build an MQTT client.
class ClientSettings {
  const ClientSettings({
    required this.host,
    required this.port,
    required this.clientId,
    required this.useTls,
    required this.useWebSocket,
    required this.webSocketPath,
    required this.allowUntrustedCertificate,
  });

  final String host;
  final int port;
  final String clientId;
  final bool useTls;
  final bool useWebSocket;
  final String webSocketPath;
  final bool allowUntrustedCertificate;

  /// `ws://host/mqtt` or `wss://host/mqtt`. The package replaces the port
  /// with [port] itself. IPv6 literals are bracketed.
  String get webSocketUrl {
    final scheme = useTls ? 'wss' : 'ws';
    final h = host.contains(':') && !host.startsWith('[') ? '[$host]' : host;
    final path = webSocketPath.trim().isEmpty
        ? ''
        : (webSocketPath.startsWith('/')
              ? webSocketPath.trim()
              : '/${webSocketPath.trim()}');
    return '$scheme://$h$path';
  }
}
