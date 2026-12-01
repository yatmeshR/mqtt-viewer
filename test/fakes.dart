import 'dart:async';

import 'package:mqtt_viewer/models/connection_profile.dart';
import 'package:mqtt_viewer/models/link_status.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/services/connection_error.dart';
import 'package:mqtt_viewer/services/mqtt_service.dart';
import 'package:mqtt_viewer/services/profile_repository.dart';

/// In-memory [ProfileRepository] so tests never touch real secure storage.
class InMemoryProfileRepository implements ProfileRepository {
  final profiles = <String, ConnectionProfile>{};
  final passwords = <String, String>{};

  @override
  Future<List<ConnectionProfile>> loadAll() async => profiles.values.toList();

  @override
  Future<void> save(ConnectionProfile profile, {String? password}) async {
    profiles[profile.id] = profile;
    if (password == null || password.isEmpty) {
      passwords.remove(profile.id);
    } else {
      passwords[profile.id] = password;
    }
  }

  @override
  Future<void> delete(String id) async {
    profiles.remove(id);
    passwords.remove(id);
  }

  @override
  Future<String?> readPassword(String id) async => passwords[id];
}

/// A scriptable [MqttService]: no network.
class FakeMqttService implements MqttService {
  final _status = StreamController<LinkStatus>.broadcast();
  final _messages = StreamController<MqttMessageRecord>.broadcast();
  final _notices = StreamController<String>.broadcast();
  final _subs = StreamController<List<TopicSubscription>>.broadcast();

  LinkStatus _current = LinkStatus.disconnected;
  final List<TopicSubscription> _subscriptions = [];

  /// Set to make the next [connect] fail.
  ConnectException? failWith;
  ConnectionProfile? lastProfile;
  String? lastPassword;
  final published = <({String topic, String payload, int qos, bool retain})>[];

  void setStatus(LinkStatus s) {
    _current = s;
    _status.add(s);
  }

  void emit(MqttMessageRecord m) => _messages.add(m);

  @override
  LinkStatus get status => _current;
  @override
  Stream<LinkStatus> get statusChanges => _status.stream;
  @override
  Stream<MqttMessageRecord> get messages => _messages.stream;
  @override
  Stream<String> get notices => _notices.stream;
  @override
  List<TopicSubscription> get subscriptions =>
      List.unmodifiable(_subscriptions);
  @override
  Stream<List<TopicSubscription>> get subscriptionChanges => _subs.stream;

  @override
  Future<void> connect(ConnectionProfile profile, {String? password}) async {
    lastProfile = profile;
    lastPassword = password;
    final failure = failWith;
    if (failure != null) {
      failWith = null;
      throw failure;
    }
    setStatus(LinkStatus.connected);
    for (final f in profile.topicFilters) {
      subscribe(f);
    }
  }

  @override
  Future<void> disconnect() async {
    _subscriptions.clear();
    setStatus(LinkStatus.disconnected);
  }

  @override
  void subscribe(String topic, {int qos = 0}) {
    _subscriptions.add(TopicSubscription(topic, qos));
    _subs.add(subscriptions);
  }

  @override
  void unsubscribe(String topic) {
    _subscriptions.removeWhere((s) => s.topic == topic);
    _subs.add(subscriptions);
  }

  @override
  void publish(
    String topic,
    String payload, {
    int qos = 0,
    bool retain = false,
  }) {
    published.add((topic: topic, payload: payload, qos: qos, retain: retain));
  }

  @override
  void dispose() {
    _status.close();
    _messages.close();
    _notices.close();
    _subs.close();
  }
}
