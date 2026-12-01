/// Picks the right `mqtt_client` implementation for the platform:
///  * `MqttServerClient` (dart:io) for Android, iOS, Windows, macOS, Linux,
///  * `MqttBrowserClient` (WebSocket only) for web.
library;

export 'mqtt_client_factory_stub.dart'
    if (dart.library.io) 'mqtt_client_factory_io.dart'
    if (dart.library.js_interop) 'mqtt_client_factory_web.dart';
