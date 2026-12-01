import 'dart:async';
import 'dart:typed_data';

import 'package:mqtt_client/mqtt_client.dart' as mqtt;

import '../models/connection_profile.dart';
import '../models/link_status.dart';
import '../models/mqtt_message.dart';
import 'client_settings.dart';
import 'connection_error.dart';
import 'mqtt_client_factory.dart';

typedef MqttClientFactory = mqtt.MqttClient Function(ClientSettings settings);

/// The app's view of an MQTT connection. Screens and providers depend on this
/// interface, never on the `mqtt_client` package directly.
abstract interface class MqttService {
  LinkStatus get status;
  Stream<LinkStatus> get statusChanges;

  /// Every message received, across (re)connections.
  Stream<MqttMessageRecord> get messages;

  /// Human-readable, non-fatal problems (e.g. a subscription the broker
  /// refused). Safe to show to the user.
  Stream<String> get notices;

  List<TopicSubscription> get subscriptions;
  Stream<List<TopicSubscription>> get subscriptionChanges;

  /// Connects and subscribes to the profile's topic filters.
  /// Throws [ConnectException] with a friendly message on failure.
  Future<void> connect(ConnectionProfile profile, {String? password});

  Future<void> disconnect();

  void subscribe(String topic, {int qos = 0});
  void unsubscribe(String topic);

  void publish(
    String topic,
    String payload, {
    int qos = 0,
    bool retain = false,
  });

  void dispose();
}

/// [MqttService] backed by the `mqtt_client` package.
///
/// SECURITY: the password is only ever passed straight to
/// `MqttClient.connect()`. It is never stored in a field, logged, put in an
/// exception or included in `toString()` output, and the package's own
/// logging stays switched off.
class MqttClientService implements MqttService {
  MqttClientService({
    MqttClientFactory? clientFactory,
    this.keepAliveSeconds = 30,
    this.pingResponseTimeoutSeconds = 10,
  }) : _clientFactory = clientFactory ?? createMqttClient;

  final MqttClientFactory _clientFactory;

  /// MQTT keep-alive interval. The broker drops silent clients after 1.5x.
  final int keepAliveSeconds;

  /// Force a reconnect if a ping goes unanswered this long (0 = never).
  /// Catches half-open connections (e.g. Wi-Fi switched off) quickly.
  final int pingResponseTimeoutSeconds;

  mqtt.MqttClient? _client;
  StreamSubscription<List<mqtt.MqttReceivedMessage<mqtt.MqttMessage>>>?
  _updatesSub;

  LinkStatus _status = LinkStatus.disconnected;
  final _statusController = StreamController<LinkStatus>.broadcast();
  final _messageController = StreamController<MqttMessageRecord>.broadcast();
  final _noticeController = StreamController<String>.broadcast();
  final _subsController = StreamController<List<TopicSubscription>>.broadcast();

  final Map<String, int> _subs = {};

  @override
  LinkStatus get status => _status;

  @override
  Stream<LinkStatus> get statusChanges => _statusController.stream;

  @override
  Stream<MqttMessageRecord> get messages => _messageController.stream;

  @override
  Stream<String> get notices => _noticeController.stream;

  @override
  List<TopicSubscription> get subscriptions => List.unmodifiable(
    _subs.entries.map((e) => TopicSubscription(e.key, e.value)),
  );

  @override
  Stream<List<TopicSubscription>> get subscriptionChanges =>
      _subsController.stream;

  @override
  Future<void> connect(ConnectionProfile profile, {String? password}) async {
    await disconnect();
    _setStatus(LinkStatus.connecting);

    final target = ConnectTarget(
      host: profile.host,
      port: profile.port,
      useTls: profile.useTls,
      useWebSocket: profile.useWebSocket,
    );

    final client = _clientFactory(
      ClientSettings(
        host: profile.host,
        port: profile.port,
        clientId: profile.clientId,
        useTls: profile.useTls,
        useWebSocket: profile.useWebSocket,
        webSocketPath: profile.webSocketPath,
        allowUntrustedCertificate: profile.allowUntrustedCertificate,
      ),
    );
    _client = client;

    client
      ..logging(on: false) // keep it off: verbose logs can expose credentials
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..keepAlivePeriod = keepAliveSeconds
      ..disconnectOnNoResponsePeriod = pingResponseTimeoutSeconds
      ..connectTimeoutPeriod = 8000
      ..onConnected = _onConnected
      ..onDisconnected = _onDisconnected
      ..onAutoReconnect = _onAutoReconnect
      ..onAutoReconnected = _onAutoReconnected
      ..onSubscribeFail = _onSubscribeFail;

    // MQTT 3.1.1 does not allow a password without a username.
    final username = profile.username.isEmpty ? null : profile.username;
    final secret = (username == null || (password ?? '').isEmpty)
        ? null
        : password;

    try {
      await client
          .connect(username, secret)
          // Last-resort guard; the client has its own, shorter timeouts.
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      final code = _returnCodeOf(client);
      _discard(client);
      _setStatus(LinkStatus.disconnected);
      throw classifyConnectError(error, target, returnCode: code);
    }

    if (client.connectionStatus?.state != mqtt.MqttConnectionState.connected) {
      final code = _returnCodeOf(client);
      _discard(client);
      _setStatus(LinkStatus.disconnected);
      throw classifyConnectError(
        StateError('connection was not accepted'),
        target,
        returnCode: code,
      );
    }

    _updatesSub = client.updates?.listen(_onUpdates);
    _setStatus(LinkStatus.connected);
    for (final filter in profile.topicFilters) {
      subscribe(filter);
    }
  }

  @override
  Future<void> disconnect() async {
    final client = _client;
    if (client == null) return;
    _discard(client);
    _setStatus(LinkStatus.disconnected);
  }

  @override
  void subscribe(String topic, {int qos = 0}) {
    final client = _client;
    if (client == null || _status == LinkStatus.disconnected) {
      throw StateError('Not connected');
    }
    if (_subs.containsKey(topic)) return;
    _subs[topic] = qos;
    _subsController.add(subscriptions);
    client.subscribe(topic, _qos(qos));
  }

  @override
  void unsubscribe(String topic) {
    if (_subs.remove(topic) == null) return;
    _subsController.add(subscriptions);
    try {
      _client?.unsubscribe(topic);
    } catch (_) {
      // Link is down; the subscription is gone locally and, on reconnect,
      // will not be restored.
    }
  }

  @override
  void publish(
    String topic,
    String payload, {
    int qos = 0,
    bool retain = false,
  }) {
    final client = _client;
    if (client == null || _status != LinkStatus.connected) {
      throw StateError('Not connected');
    }
    final builder = mqtt.MqttClientPayloadBuilder()..addUTF8String(payload);
    client.publishMessage(topic, _qos(qos), builder.payload!, retain: retain);
  }

  @override
  void dispose() {
    final client = _client;
    if (client != null) _discard(client);
    _statusController.close();
    _messageController.close();
    _noticeController.close();
    _subsController.close();
  }

  // ---- callbacks ---------------------------------------------------------

  void _onConnected() {
    if (_client != null) _setStatus(LinkStatus.connected);
  }

  void _onDisconnected() {
    // Fires for an unsolicited drop only when auto-reconnect is not running.
    if (_client != null && _status != LinkStatus.connecting) {
      _setStatus(LinkStatus.disconnected);
    }
  }

  void _onAutoReconnect() => _setStatus(LinkStatus.reconnecting);

  void _onAutoReconnected() => _setStatus(LinkStatus.connected);

  void _onSubscribeFail(String topic) {
    if (_subs.remove(topic) != null) _subsController.add(subscriptions);
    _noticeController.add('The broker refused the subscription to "$topic".');
  }

  void _onUpdates(List<mqtt.MqttReceivedMessage<mqtt.MqttMessage>> events) {
    for (final event in events) {
      final message = event.payload;
      if (message is! mqtt.MqttPublishMessage) continue;
      _messageController.add(
        MqttMessageRecord(
          topic: message.variableHeader?.topicName ?? event.topic,
          // Copy: the package may reuse the underlying buffer.
          payload: Uint8List.fromList(message.payload.message),
          qos: message.header?.qos.index ?? 0,
          retained: message.header?.retain ?? false,
        ),
      );
    }
  }

  // ---- helpers -----------------------------------------------------------

  void _setStatus(LinkStatus next) {
    if (_status == next) return;
    _status = next;
    if (!_statusController.isClosed) _statusController.add(next);
  }

  /// Detaches callbacks, then disconnects. Detaching first stops the
  /// resulting `onDisconnected` from being mistaken for a dropped link.
  void _discard(mqtt.MqttClient client) {
    if (identical(_client, client)) _client = null;
    _updatesSub?.cancel();
    _updatesSub = null;
    client
      ..onConnected = null
      ..onDisconnected = null
      ..onAutoReconnect = null
      ..onAutoReconnected = null
      ..onSubscribeFail = null;
    try {
      client.disconnect();
    } catch (_) {
      // Never connected, or already torn down.
    }
    _subs.clear();
    if (!_subsController.isClosed) _subsController.add(const []);
  }

  mqtt.MqttQos _qos(int qos) => switch (qos) {
    1 => mqtt.MqttQos.atLeastOnce,
    2 => mqtt.MqttQos.exactlyOnce,
    _ => mqtt.MqttQos.atMostOnce,
  };

  BrokerReturnCode _returnCodeOf(mqtt.MqttClient client) {
    return switch (client.connectionStatus?.returnCode) {
      mqtt.MqttConnectReturnCode.connectionAccepted =>
        BrokerReturnCode.accepted,
      mqtt.MqttConnectReturnCode.unacceptedProtocolVersion =>
        BrokerReturnCode.unacceptableProtocolVersion,
      mqtt.MqttConnectReturnCode.identifierRejected =>
        BrokerReturnCode.identifierRejected,
      mqtt.MqttConnectReturnCode.brokerUnavailable =>
        BrokerReturnCode.brokerUnavailable,
      mqtt.MqttConnectReturnCode.badUsernameOrPassword =>
        BrokerReturnCode.badUsernameOrPassword,
      mqtt.MqttConnectReturnCode.notAuthorized =>
        BrokerReturnCode.notAuthorized,
      _ => BrokerReturnCode.none,
    };
  }
}
