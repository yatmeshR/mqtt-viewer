import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/connection_profile.dart';
import '../models/link_status.dart';
import '../services/connection_error.dart';
import '../services/mqtt_service.dart';

/// Owns the [MqttService] for the UI: connection status, the active profile,
/// runtime subscriptions and publishing.
class ConnectionController extends ChangeNotifier {
  ConnectionController(this._service, {VoidCallback? onSessionStart}) {
    _onSessionStart = onSessionStart;
    _status = _service.status;
    _subscriptions = _service.subscriptions;
    _statusSub = _service.statusChanges.listen((s) {
      _status = s;
      notifyListeners();
    });
    _subsSub = _service.subscriptionChanges.listen((s) {
      _subscriptions = s;
      notifyListeners();
    });
    _noticeSub = _service.notices.listen((n) {
      _notice = n;
      notifyListeners();
    });
  }

  final MqttService _service;
  VoidCallback? _onSessionStart;
  late final StreamSubscription<LinkStatus> _statusSub;
  late final StreamSubscription<List<TopicSubscription>> _subsSub;
  late final StreamSubscription<String> _noticeSub;

  LinkStatus _status = LinkStatus.disconnected;
  List<TopicSubscription> _subscriptions = const [];
  ConnectionProfile? _profile;
  String? _password; // kept in memory only, for the manual "Reconnect" button
  String? _notice;
  bool _connecting = false;

  LinkStatus get status => _status;
  List<TopicSubscription> get subscriptions => _subscriptions;
  ConnectionProfile? get profile => _profile;
  bool get isConnecting => _connecting;

  /// A pending non-fatal message for the UI (shown once, then cleared).
  String? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  /// Connects. Returns null on success, or the failure to show the user.
  ///
  /// [newSession] clears the previous session's messages first; a manual
  /// reconnect keeps them.
  Future<ConnectException?> connect(
    ConnectionProfile profile, {
    String? password,
    bool newSession = true,
  }) async {
    if (_connecting) return null;
    _connecting = true;
    _profile = profile;
    _password = password;
    notifyListeners();
    if (newSession) _onSessionStart?.call();
    try {
      await _service.connect(profile, password: password);
      return null;
    } on ConnectException catch (e) {
      _password = null;
      return e;
    } finally {
      _connecting = false;
      notifyListeners();
    }
  }

  /// Manual retry after the link was lost for good.
  Future<ConnectException?> reconnect() {
    final profile = _profile;
    if (profile == null) {
      return Future.value(
        const ConnectException(
          ConnectErrorKind.unknown,
          'There is no connection to resume.',
        ),
      );
    }
    return connect(profile, password: _password, newSession: false);
  }

  Future<void> disconnect() async {
    await _service.disconnect();
    _password = null;
  }

  /// Returns an error message, or null on success.
  String? subscribe(String topic, int qos) {
    try {
      _service.subscribe(topic, qos: qos);
      return null;
    } on StateError {
      return 'Not connected.';
    } catch (e) {
      return 'Could not subscribe: ${e.runtimeType}';
    }
  }

  void unsubscribe(String topic) => _service.unsubscribe(topic);

  /// Returns an error message, or null on success.
  String? publish(
    String topic,
    String payload, {
    required int qos,
    required bool retain,
  }) {
    try {
      _service.publish(topic, payload, qos: qos, retain: retain);
      return null;
    } on StateError {
      return 'Not connected.';
    } catch (e) {
      return 'Could not publish: ${e.runtimeType}';
    }
  }

  @override
  void dispose() {
    _statusSub.cancel();
    _subsSub.cancel();
    _noticeSub.cancel();
    _service.dispose();
    super.dispose();
  }
}
