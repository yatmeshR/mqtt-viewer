import 'package:flutter/foundation.dart';

import '../models/connection_profile.dart';
import '../services/connection_error.dart';
import '../services/mqtt_service.dart';
import 'connection_controller.dart';
import 'messages_controller.dart';

/// One live connection: its own client, message log, topic tree and
/// subscriptions, plus the little view state the UI keeps per connection.
class MqttSession {
  MqttSession({
    required this.id,
    required this.name,
    required this.connection,
    required this.messages,
  });

  final String id;

  /// Unique display name among the open sessions.
  final String name;
  final ConnectionController connection;
  final MessagesController messages;

  /// Selected tab (0 messages, 1 topics, 2 publish) when the user left.
  int tabIndex = 0;

  /// Search box text when the user left.
  String searchText = '';

  ConnectionProfile? get profile => connection.profile;

  Future<void> dispose() async {
    await connection.disconnect();
    // The message controller listens to the service's stream: stop it first.
    messages.dispose();
    connection.dispose();
  }
}

/// All open connections and which one is shown.
class SessionsController extends ChangeNotifier {
  SessionsController({
    MqttService Function()? serviceFactory,
    this.maxSessions = 5,
    this.messagesFlushInterval = const Duration(milliseconds: 100),
  }) : _serviceFactory = serviceFactory ?? MqttClientService.new;

  final MqttService Function() _serviceFactory;

  /// Each session keeps up to 1000 messages and a topic tree in memory.
  final int maxSessions;
  final Duration messagesFlushInterval;

  final List<MqttSession> _sessions = [];
  String? _activeId;

  List<MqttSession> get sessions => List.unmodifiable(_sessions);
  bool get isFull => _sessions.length >= maxSessions;
  bool get isEmpty => _sessions.isEmpty;

  MqttSession? get active {
    for (final s in _sessions) {
      if (s.id == _activeId) return s;
    }
    return _sessions.isEmpty ? null : _sessions.first;
  }

  /// Opens a new connection. Returns null on success (the new session becomes
  /// the active one), or the failure to show the user.
  Future<ConnectException?> open(
    ConnectionProfile profile, {
    String? password,
  }) async {
    if (isFull) {
      return ConnectException(
        ConnectErrorKind.unknown,
        'You can have up to $maxSessions connections open at once. '
        'Disconnect one first.',
      );
    }

    // Two clients with the same client ID kick each other off the broker.
    final clash = _sessions.any((s) => s.profile?.clientId == profile.clientId);
    final effective = clash
        ? profile.copyWith(clientId: ConnectionProfile.generateClientId())
        : profile;

    final service = _serviceFactory();
    final messages = MessagesController(
      service.messages,
      flushInterval: messagesFlushInterval,
    );
    final connection = ConnectionController(
      service,
      onSessionStart: messages.reset,
    );
    final session = MqttSession(
      id: ConnectionProfile.newId(),
      name: _uniqueName(effective.displayName),
      connection: connection,
      messages: messages,
    );

    final failure = await connection.connect(effective, password: password);
    if (failure != null) {
      await session.dispose();
      return failure;
    }

    connection.addListener(notifyListeners); // status dots in the switcher
    _sessions.add(session);
    _activeId = session.id;
    notifyListeners();
    return null;
  }

  void select(String id) {
    if (_activeId == id || !_sessions.any((s) => s.id == id)) return;
    _activeId = id;
    notifyListeners();
  }

  /// Disconnects and removes a session. The neighbour becomes active.
  Future<void> close(String id) async {
    final index = _sessions.indexWhere((s) => s.id == id);
    if (index < 0) return;
    final session = _sessions.removeAt(index);
    if (_activeId == id) {
      _activeId = _sessions.isEmpty
          ? null
          : _sessions[index.clamp(0, _sessions.length - 1)].id;
    }
    session.connection.removeListener(notifyListeners);
    notifyListeners();
    await session.dispose();
  }

  String _uniqueName(String base) {
    final taken = _sessions.map((s) => s.name).toSet();
    if (!taken.contains(base)) return base;
    for (var n = 2; ; n++) {
      final candidate = '$base ($n)';
      if (!taken.contains(candidate)) return candidate;
    }
  }

  @override
  void dispose() {
    for (final s in _sessions) {
      s.connection.removeListener(notifyListeners);
      s.dispose();
    }
    _sessions.clear();
    super.dispose();
  }
}
