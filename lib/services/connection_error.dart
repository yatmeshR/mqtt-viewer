/// Turns the many exceptions a failed MQTT connect can throw into one
/// user-facing error with a clear message.
///
/// This file deliberately avoids `dart:io` so it also compiles for web; the
/// error types are recognised by name/message instead.
library;

enum ConnectErrorKind {
  /// The broker rejected the username/password.
  badCredentials,

  /// Credentials were fine but the user may not connect.
  notAuthorized,

  /// DNS failure, refused connection, no route, ...
  hostUnreachable,

  /// Certificate or protocol problem during the TLS handshake.
  tlsFailure,

  /// The broker never answered.
  timeout,

  /// The broker answered but refused for another reason (client id, protocol).
  rejected,

  /// WebSocket upgrade failed (wrong path/port, broker without WS listener).
  webSocketFailure,

  unknown,
}

/// Broker CONNACK return codes we care about. Mirrors the mqtt_client enum so
/// this file does not depend on the package.
enum BrokerReturnCode {
  accepted,
  unacceptableProtocolVersion,
  identifierRejected,
  brokerUnavailable,
  badUsernameOrPassword,
  notAuthorized,
  none,
}

class ConnectException implements Exception {
  const ConnectException(this.kind, this.message, {this.detail});

  final ConnectErrorKind kind;

  /// Friendly, actionable text for the UI.
  final String message;

  /// The underlying error text, for a "details" expander. Never contains the
  /// password (none of the underlying errors include it).
  final String? detail;

  @override
  String toString() => message;
}

/// Describes where the failed attempt was aimed, to tailor the advice.
class ConnectTarget {
  const ConnectTarget({
    required this.host,
    required this.port,
    required this.useTls,
    required this.useWebSocket,
  });

  final String host;
  final int port;
  final bool useTls;
  final bool useWebSocket;
}

ConnectException classifyConnectError(
  Object error,
  ConnectTarget target, {
  BrokerReturnCode returnCode = BrokerReturnCode.none,
}) {
  if (error is ConnectException) return error;

  final detail = _singleLine('${error.runtimeType}: $error');
  final text = '${error.runtimeType} $error'.toLowerCase();
  final where = '${target.host}:${target.port}';

  // 1. The broker told us why (most reliable signal).
  switch (returnCode) {
    case BrokerReturnCode.badUsernameOrPassword:
      return ConnectException(
        ConnectErrorKind.badCredentials,
        'The broker rejected the username or password. '
        'Check your credentials and try again.',
        detail: detail,
      );
    case BrokerReturnCode.notAuthorized:
      return ConnectException(
        ConnectErrorKind.notAuthorized,
        'Not authorized: the broker does not allow this user (or client ID) '
        'to connect.',
        detail: detail,
      );
    case BrokerReturnCode.identifierRejected:
      return ConnectException(
        ConnectErrorKind.rejected,
        'The broker rejected the client ID. Try generating a new one.',
        detail: detail,
      );
    case BrokerReturnCode.unacceptableProtocolVersion:
      return ConnectException(
        ConnectErrorKind.rejected,
        'The broker does not support MQTT 3.1.1, which this app uses.',
        detail: detail,
      );
    case BrokerReturnCode.brokerUnavailable:
      return ConnectException(
        ConnectErrorKind.rejected,
        'The broker is currently unavailable. Try again in a moment.',
        detail: detail,
      );
    case BrokerReturnCode.accepted:
    case BrokerReturnCode.none:
      break;
  }

  // 2. TLS problems.
  if (text.contains('handshakeexception') ||
      text.contains('tlsexception') ||
      text.contains('certificate') ||
      text.contains('wrong_version_number') ||
      text.contains('ssl')) {
    final selfSigned =
        text.contains('self signed') ||
        text.contains('self-signed') ||
        text.contains('certificate_verify_failed') ||
        text.contains('unable to get local issuer') ||
        text.contains('badcertificate');
    final wrongPort =
        text.contains('wrong_version_number') ||
        text.contains('record_overflow');
    final hint = selfSigned
        ? 'The broker\'s certificate could not be verified. If it is '
              'self-signed, enable "Allow untrusted certificate" (insecure) or '
              'use a certificate from a trusted authority.'
        : wrongPort
        ? 'Port ${target.port} does not seem to speak TLS. '
              'MQTT over TLS usually uses port 8883.'
        : 'The secure connection could not be established.';
    return ConnectException(
      ConnectErrorKind.tlsFailure,
      'TLS failure: $hint',
      detail: detail,
    );
  }

  // 3. Timeouts.
  if (text.contains('timeout') ||
      text.contains('timed out') ||
      text.contains('not responding to the connection request') ||
      text.contains('missing connection acknowledgement') ||
      text.contains('maximum allowed connection attempts')) {
    final tlsHint = !target.useTls
        ? ' If this port expects TLS (usually 8883), turn on "Use TLS".'
        : '';
    return ConnectException(
      ConnectErrorKind.timeout,
      'Timed out: $where did not complete the MQTT handshake in time.'
      '$tlsHint',
      detail: detail,
    );
  }

  // 4. WebSocket upgrade problems.
  if (text.contains('websocket') ||
      text.contains('not upgraded') ||
      text.contains('status code') && target.useWebSocket) {
    return ConnectException(
      ConnectErrorKind.webSocketFailure,
      'WebSocket connection to $where failed. Check the port and the '
      'WebSocket path (often /mqtt), and that the broker has a WebSocket '
      'listener.',
      detail: detail,
    );
  }

  // 5. Network level.
  if (text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('connection refused') ||
      text.contains('network is unreachable') ||
      text.contains('no route to host') ||
      text.contains('nodename nor servname') ||
      text.contains('connection reset') ||
      text.contains('connection closed') ||
      text.contains('semaphore') ||
      text.contains('errno')) {
    final dns =
        text.contains('failed host lookup') ||
        text.contains('nodename nor servname') ||
        text.contains('no address associated');
    final refused =
        text.contains('refused') ||
        text.contains('errno = 111') ||
        text.contains('errno = 10061') ||
        text.contains('errno = 61');
    final advice = dns
        ? 'The host name "${target.host}" could not be resolved. '
              'Check the spelling and your internet connection.'
        : refused
        ? 'Connection refused by $where. Nothing is listening on that '
              'port, or a firewall is blocking it. Check the host and port.'
        : 'Could not reach $where. Check the host, the port and your '
              'network connection.';
    return ConnectException(
      ConnectErrorKind.hostUnreachable,
      'Host unreachable: $advice',
      detail: detail,
    );
  }

  // Browser WebSockets give no detail at all when they fail.
  if (target.useWebSocket && text.contains('noconnection')) {
    return ConnectException(
      ConnectErrorKind.webSocketFailure,
      'Could not open a WebSocket to $where. Check the host, port and path, '
      'and use TLS (wss) if this page is served over HTTPS.',
      detail: detail,
    );
  }

  return ConnectException(
    ConnectErrorKind.unknown,
    'Could not connect to $where.',
    detail: detail,
  );
}

String _singleLine(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
