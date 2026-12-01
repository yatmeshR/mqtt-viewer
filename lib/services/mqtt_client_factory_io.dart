import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import 'client_settings.dart';

const bool supportsRawTcp = true;

MqttClient createMqttClient(ClientSettings s) {
  // One attempt: failures surface quickly instead of after 3 retries. Once
  // connected, auto-reconnect retries forever on its own.
  final MqttServerClient client;
  if (s.useWebSocket) {
    client =
        MqttServerClient.withPort(
            s.webSocketUrl,
            s.clientId,
            s.port,
            maxConnectionAttempts: 1,
          )
          ..useWebSocket = true
          // The spec's one subprotocol name. The package's default offers three,
          // and Mosquitto's WebSocket listener drops such handshakes outright
          // (verified against test.mosquitto.org:8080).
          ..websocketProtocols = MqttClientConstants.protocolsSingleDefault;
  } else {
    client = MqttServerClient.withPort(
      s.host,
      s.clientId,
      s.port,
      maxConnectionAttempts: 1,
    )..secure = s.useTls;
  }
  client.connectionTimeout = 10000; // TCP + TLS handshake, ms
  if (s.allowUntrustedCertificate) {
    client.onBadCertificate = (Object certificate) => true;
  }
  return client;
}
