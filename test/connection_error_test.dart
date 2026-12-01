import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' show NoConnectionException;
import 'package:mqtt_viewer/services/connection_error.dart';

const target = ConnectTarget(
  host: 'broker.example.com',
  port: 1883,
  useTls: false,
  useWebSocket: false,
);

void main() {
  ConnectErrorKind kindOf(
    Object error, {
    ConnectTarget t = target,
    BrokerReturnCode code = BrokerReturnCode.none,
  }) => classifyConnectError(error, t, returnCode: code).kind;

  group('broker return codes win', () {
    test('wrong credentials', () {
      final e = classifyConnectError(
        NoConnectionException('The return code is badUsernameOrPassword'),
        target,
        returnCode: BrokerReturnCode.badUsernameOrPassword,
      );
      expect(e.kind, ConnectErrorKind.badCredentials);
      expect(e.message.toLowerCase(), contains('username or password'));
    });

    test('not authorized', () {
      expect(
        kindOf(StateError('x'), code: BrokerReturnCode.notAuthorized),
        ConnectErrorKind.notAuthorized,
      );
    });

    test('client id rejected / protocol / unavailable', () {
      expect(
        kindOf(StateError('x'), code: BrokerReturnCode.identifierRejected),
        ConnectErrorKind.rejected,
      );
      expect(
        kindOf(
          StateError('x'),
          code: BrokerReturnCode.unacceptableProtocolVersion,
        ),
        ConnectErrorKind.rejected,
      );
      expect(
        kindOf(StateError('x'), code: BrokerReturnCode.brokerUnavailable),
        ConnectErrorKind.rejected,
      );
    });
  });

  group('host unreachable', () {
    test('DNS failure names the host', () {
      final e = classifyConnectError(
        NoConnectionException(
          "MqttNormalConnection::connect - The connection to the message "
          "broker {broker.example.com:1883} could not be made. Error is "
          "SocketException: Failed host lookup: 'broker.example.com'",
        ),
        target,
      );
      expect(e.kind, ConnectErrorKind.hostUnreachable);
      expect(e.message, contains('broker.example.com'));
      expect(e.message.toLowerCase(), contains('resolved'));
    });

    test('connection refused (Linux/macOS errno)', () {
      final e = classifyConnectError(
        const SocketException(
          'Connection refused',
          osError: OSError('Connection refused', 111),
        ),
        target,
      );
      expect(e.kind, ConnectErrorKind.hostUnreachable);
      expect(e.message.toLowerCase(), contains('refused'));
    });

    test('connection refused (Windows wording)', () {
      expect(
        kindOf(
          const SocketException(
            'The remote computer refused the network connection.',
            osError: OSError('refused', 1225),
          ),
        ),
        ConnectErrorKind.hostUnreachable,
      );
    });

    test('network unreachable', () {
      expect(
        kindOf(const SocketException('Network is unreachable')),
        ConnectErrorKind.hostUnreachable,
      );
    });
  });

  group('TLS', () {
    test('untrusted certificate suggests the opt-in switch', () {
      const tls = ConnectTarget(
        host: 'h',
        port: 8883,
        useTls: true,
        useWebSocket: false,
      );
      final e = classifyConnectError(
        const HandshakeException(
          'Handshake error in client (OS Error: CERTIFICATE_VERIFY_FAILED: '
          'self signed certificate)',
        ),
        tls,
      );
      expect(e.kind, ConnectErrorKind.tlsFailure);
      expect(e.message, contains('Allow untrusted certificate'));
    });

    test('TLS to a plain-text port hints at port 8883', () {
      const tls = ConnectTarget(
        host: 'h',
        port: 1883,
        useTls: true,
        useWebSocket: false,
      );
      final e = classifyConnectError(
        const HandshakeException('WRONG_VERSION_NUMBER'),
        tls,
      );
      expect(e.kind, ConnectErrorKind.tlsFailure);
      expect(e.message, contains('8883'));
    });

    test('a handshake error is not mistaken for a network error', () {
      expect(
        kindOf(const TlsException('Handshake failed')),
        ConnectErrorKind.tlsFailure,
      );
    });
  });

  group('timeout', () {
    test('TimeoutException', () {
      expect(kindOf(TimeoutException('too slow')), ConnectErrorKind.timeout);
    });

    test('no CONNACK from the broker', () {
      final e = classifyConnectError(
        NoConnectionException(
          'The maximum allowed connection attempts ({1}) were exceeded. '
          'The broker is not responding to the connection request message '
          '(Missing Connection Acknowledgement?',
        ),
        target,
      );
      expect(e.kind, ConnectErrorKind.timeout);
      expect(
        e.message,
        contains('Use TLS'),
        reason: 'a plain connect to a TLS port looks exactly like this',
      );
    });

    test('no TLS hint when TLS is already on', () {
      const tls = ConnectTarget(
        host: 'h',
        port: 8883,
        useTls: true,
        useWebSocket: false,
      );
      final e = classifyConnectError(TimeoutException('x'), tls);
      expect(e.message, isNot(contains('Use TLS')));
    });
  });

  group('WebSocket', () {
    test('failed upgrade', () {
      const ws = ConnectTarget(
        host: 'h',
        port: 9001,
        useTls: false,
        useWebSocket: true,
      );
      final e = classifyConnectError(
        const WebSocketException(
          "Connection to 'http://h:9001/mqtt' was not upgraded to websocket",
        ),
        ws,
      );
      expect(e.kind, ConnectErrorKind.webSocketFailure);
      expect(e.message, contains('path'));
    });
  });

  group('misc', () {
    test('unknown errors still produce a usable message and detail', () {
      final e = classifyConnectError(Exception('boom'), target);
      expect(e.kind, ConnectErrorKind.unknown);
      expect(e.message, contains('broker.example.com:1883'));
      expect(e.detail, contains('boom'));
    });

    test('an already classified error passes through unchanged', () {
      const original = ConnectException(
        ConnectErrorKind.timeout,
        'already friendly',
      );
      expect(classifyConnectError(original, target), same(original));
    });

    test('detail is a single line', () {
      final e = classifyConnectError(Exception('a\n  b\n c'), target);
      expect(e.detail, isNot(contains('\n')));
    });
  });
}
