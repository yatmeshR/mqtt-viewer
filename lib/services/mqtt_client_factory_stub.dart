import 'package:mqtt_client/mqtt_client.dart';

import 'client_settings.dart';

MqttClient createMqttClient(ClientSettings settings) =>
    throw UnsupportedError('MQTT is not supported on this platform.');

/// Whether this platform can open raw TCP sockets (false on web).
const bool supportsRawTcp = false;
