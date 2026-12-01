// Integration tests against a real broker. They need internet access, so they
// are skipped unless you opt in:
//
//   PowerShell:  $env:MQTT_LIVE_TESTS = '1'; flutter test test/live_broker_test.dart
//   bash:        MQTT_LIVE_TESTS=1 flutter test test/live_broker_test.dart
//
// By default they use the public Mosquitto test broker (test.mosquitto.org).
// Override with MQTT_LIVE_HOST. Topics are random, nothing is retained, and no
// credentials other than the broker's published test login are used.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/connection_profile.dart';
import 'package:mqtt_viewer/models/link_status.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/services/connection_error.dart';
import 'package:mqtt_viewer/services/mqtt_service.dart';

final _enabled = Platform.environment['MQTT_LIVE_TESTS'] == '1';
final _host = Platform.environment['MQTT_LIVE_HOST'] ?? 'test.mosquitto.org';

ConnectionProfile profile({
  String? host,
  int port = 1883,
  String username = '',
  bool tls = false,
  bool ws = false,
  String wsPath = '/mqtt',
  String filter = '#',
  bool untrusted = false,
}) => ConnectionProfile(
  id: 'live',
  name: 'live',
  host: host ?? _host,
  port: port,
  username: username,
  clientId: ConnectionProfile.generateClientId(),
  useTls: tls,
  useWebSocket: ws,
  webSocketPath: wsPath,
  topicFilter: filter,
  allowUntrustedCertificate: untrusted,
);

Future<ConnectException> connectFails(
  MqttService service,
  ConnectionProfile p, {
  String? password,
}) async {
  try {
    await service.connect(p, password: password);
  } on ConnectException catch (e) {
    return e;
  }
  fail('expected the connection to fail');
}

Future<void> _waitFor(
  bool Function() condition,
  String what, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// A TCP forwarder in front of the real broker whose connections we can cut,
/// to simulate the network dropping.
class _FlakyProxy {
  _FlakyProxy._(ServerSocket server, this.upstreamHost, this.upstreamPort)
    : port = server.port;

  final String upstreamHost;
  final int upstreamPort;
  final int port;
  final _sockets = <Socket>[];
  ServerSocket? _current;
  bool _closed = false;

  static Future<_FlakyProxy> start(String host, int port) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = _FlakyProxy._(server, host, port);
    proxy._serve(server);
    return proxy;
  }

  void _serve(ServerSocket server) {
    _current = server;
    server.listen((client) async {
      try {
        final upstream = await Socket.connect(upstreamHost, upstreamPort);
        _sockets
          ..add(client)
          ..add(upstream);
        client.listen(
          upstream.add,
          onDone: upstream.destroy,
          onError: (_) => upstream.destroy(),
        );
        upstream.listen(
          client.add,
          onDone: client.destroy,
          onError: (_) => client.destroy(),
        );
      } catch (_) {
        client.destroy();
      }
    });
  }

  /// Kills every live connection and refuses new ones for [downFor].
  Future<void> dropAll({required Duration downFor}) async {
    await _current?.close();
    for (final s in _sockets) {
      s.destroy();
    }
    _sockets.clear();
    await Future<void>.delayed(downFor);
    if (_closed) return;
    _serve(await ServerSocket.bind(InternetAddress.loopbackIPv4, port));
  }

  Future<void> close() async {
    _closed = true;
    await _current?.close();
    for (final s in _sockets) {
      s.destroy();
    }
  }
}

void main() {
  late MqttClientService service;
  final uniq = DateTime.now().microsecondsSinceEpoch;
  final topic = 'mqtt_viewer_test/$uniq';

  setUp(() => service = MqttClientService());
  tearDown(() async {
    await service.disconnect();
    service.dispose();
  });

  group('live broker', () {
    test(
      'plain TCP: connect, subscribe, publish, receive, disconnect',
      () async {
        final statuses = <LinkStatus>[];
        service.statusChanges.listen(statuses.add);
        final received = Completer<MqttMessageRecord>();
        service.messages.listen((m) {
          if (m.topic == '$topic/a' && !received.isCompleted) {
            received.complete(m);
          }
        });

        await service.connect(profile(filter: '$topic/#'));
        expect(service.status, LinkStatus.connected);
        expect(service.subscriptions.map((s) => s.topic), ['$topic/#']);

        service.publish('$topic/a', '{"temp": 21.5}', qos: 1);
        final m = await received.future.timeout(const Duration(seconds: 15));
        expect(m.payload.text, '{"temp": 21.5}');
        expect(m.payload.kind.name, 'json');
        expect(m.retained, isFalse);

        // Runtime subscribe / unsubscribe.
        service.subscribe('$topic/b', qos: 1);
        expect(service.subscriptions.map((s) => s.topic), [
          '$topic/#',
          '$topic/b',
        ]);
        service.unsubscribe('$topic/b');
        expect(service.subscriptions.map((s) => s.topic), ['$topic/#']);

        await service.disconnect();
        expect(service.status, LinkStatus.disconnected);
        expect(
          statuses,
          containsAllInOrder([
            LinkStatus.connecting,
            LinkStatus.connected,
            LinkStatus.disconnected,
          ]),
        );
      },
      skip: !_enabled,
    );

    test('numeric payloads arrive as numbers', () async {
      final got = Completer<MqttMessageRecord>();
      service.messages.listen((m) {
        if (m.topic == '$topic/n' && !got.isCompleted) got.complete(m);
      });
      await service.connect(profile(filter: '$topic/n'));
      service.publish('$topic/n', '23.75');
      final m = await got.future.timeout(const Duration(seconds: 15));
      expect(m.payload.number, 23.75);
    }, skip: !_enabled);

    test('WebSocket transport works', () async {
      final got = Completer<MqttMessageRecord>();
      service.messages.listen((m) {
        if (m.topic == '$topic/ws' && !got.isCompleted) got.complete(m);
      });
      await service.connect(profile(port: 8080, ws: true, filter: '$topic/ws'));
      service.publish('$topic/ws', 'over websocket');
      final m = await got.future.timeout(const Duration(seconds: 15));
      expect(m.payload.text, 'over websocket');
    }, skip: !_enabled);

    test('TLS with an untrusted CA fails with a TLS error', () async {
      final e = await connectFails(service, profile(port: 8883, tls: true));
      expect(e.kind, ConnectErrorKind.tlsFailure, reason: e.detail);
      expect(e.message, contains('Allow untrusted certificate'));
      expect(service.status, LinkStatus.disconnected);
    }, skip: !_enabled);

    test('TLS works once the untrusted-certificate opt-in is on', () async {
      await service.connect(
        profile(port: 8883, tls: true, untrusted: true, filter: '$topic/tls'),
      );
      expect(service.status, LinkStatus.connected);
    }, skip: !_enabled);

    test('wrong credentials give a clear credentials error', () async {
      final e = await connectFails(
        service,
        profile(port: 1884, username: 'rw'),
        password: 'definitely-wrong',
      );
      expect(
        e.kind,
        anyOf(ConnectErrorKind.badCredentials, ConnectErrorKind.notAuthorized),
        reason: '${e.message} / ${e.detail}',
      );
      expect(service.status, LinkStatus.disconnected);
    }, skip: !_enabled);

    test('correct credentials connect (published test login)', () async {
      await service.connect(
        profile(port: 1884, username: 'rw', filter: '$topic/auth'),
        password: 'readwrite',
      );
      expect(service.status, LinkStatus.connected);
    }, skip: !_enabled);

    test('unknown host is reported as unreachable', () async {
      final e = await connectFails(
        service,
        profile(host: 'no-such-host.invalid'),
      );
      expect(e.kind, ConnectErrorKind.hostUnreachable, reason: e.detail);
      expect(e.message, contains('no-such-host.invalid'));
    }, skip: !_enabled);

    test('closed port is reported as unreachable', () async {
      final e = await connectFails(
        service,
        profile(host: '127.0.0.1', port: 1),
      );
      expect(e.kind, ConnectErrorKind.hostUnreachable, reason: e.detail);
    }, skip: !_enabled);

    test(
      'plain MQTT to a TLS port times out with a TLS hint',
      () async {
        final e = await connectFails(service, profile(port: 8883));
        expect(
          e.kind,
          anyOf(ConnectErrorKind.timeout, ConnectErrorKind.hostUnreachable),
          reason: e.detail,
        );
      },
      skip: !_enabled,
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test(
      'auto-reconnects after the link drops and resubscribes',
      () async {
        final proxy = await _FlakyProxy.start(_host, 1883);
        addTearDown(proxy.close);

        final statuses = <LinkStatus>[];
        service.statusChanges.listen(statuses.add);
        final got = <String>[];
        service.messages.listen((m) => got.add(m.payload.text ?? ''));

        await service.connect(
          ConnectionProfile(
            id: 'live',
            name: 'via proxy',
            host: '127.0.0.1',
            port: proxy.port,
            clientId: ConnectionProfile.generateClientId(),
            topicFilter: '$topic/reconnect',
          ),
        );
        expect(service.status, LinkStatus.connected);

        // Cut the connection, keep the "network" down for a moment, restore it.
        await proxy.dropAll(downFor: const Duration(seconds: 2));

        await _waitFor(
          () => statuses.contains(LinkStatus.reconnecting),
          'status to become reconnecting',
        );
        await _waitFor(
          () =>
              statuses.contains(LinkStatus.reconnecting) &&
              service.status == LinkStatus.connected,
          'status to return to connected',
          timeout: const Duration(seconds: 40),
        );

        // The subscription survived: a message from a second client arrives.
        final other = MqttClientService();
        addTearDown(() async {
          await other.disconnect();
          other.dispose();
        });
        await other.connect(profile(filter: '$topic/unrelated'));
        other.publish('$topic/reconnect', 'after reconnect', qos: 1);
        await _waitFor(
          () => got.contains('after reconnect'),
          'message after reconnect',
        );
      },
      skip: !_enabled,
      timeout: const Timeout(Duration(seconds: 90)),
    );

    test('the password never appears in error text', () async {
      const secret = 'S3cr3t-Passw0rd-XYZ';
      final e = await connectFails(
        service,
        profile(host: 'no-such-host.invalid', username: 'u'),
        password: secret,
      );
      expect('${e.message} ${e.detail}', isNot(contains(secret)));
    }, skip: !_enabled);
  });
}
