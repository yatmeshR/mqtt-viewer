import 'package:mqtt_client/mqtt_browser_client.dart';
import 'package:mqtt_client/mqtt_client.dart';

import 'client_settings.dart';

const bool supportsRawTcp = false;

/// Browsers can only speak MQTT over WebSocket, so [ClientSettings.useWebSocket]
/// is always treated as true here.
MqttClient createMqttClient(ClientSettings s) {
  return MqttBrowserClient.withPort(
      s.webSocketUrl,
      s.clientId,
      s.port,
      maxConnectionAttempts: 1,
    )
    ..websocketProtocols =
        MqttClientConstants.protocolsSingleDefault; // see io factory
}
