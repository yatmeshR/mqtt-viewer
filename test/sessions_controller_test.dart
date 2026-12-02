import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/connection_profile.dart';
import 'package:mqtt_viewer/models/link_status.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/providers/sessions_controller.dart';
import 'package:mqtt_viewer/services/connection_error.dart';

import 'fakes.dart';

ConnectionProfile profile(String name, {String? clientId}) => ConnectionProfile(
  id: name,
  name: name,
  host: '$name.local',
  clientId: clientId ?? ConnectionProfile.generateClientId(),
);

void main() {
  late List<FakeMqttService> created;
  late SessionsController sessions;

  SessionsController make({int max = 5}) => SessionsController(
    serviceFactory: () {
      final s = FakeMqttService();
      created.add(s);
      return s;
    },
    maxSessions: max,
    messagesFlushInterval: const Duration(milliseconds: 5),
  );

  setUp(() {
    created = [];
    sessions = make();
  });

  tearDown(() => sessions.dispose());

  test('opening connections adds sessions and selects the newest', () async {
    expect(await sessions.open(profile('a')), isNull);
    expect(await sessions.open(profile('b')), isNull);

    expect(sessions.sessions.map((s) => s.name), ['a', 'b']);
    expect(sessions.active!.name, 'b');
    expect(created, hasLength(2), reason: 'one client per connection');
    expect(created.every((s) => s.status == LinkStatus.connected), isTrue);
  });

  test('display names are made unique', () async {
    await sessions.open(profile('Lab'));
    await sessions.open(profile('Lab'));
    await sessions.open(profile('Lab'));
    expect(sessions.sessions.map((s) => s.name), ['Lab', 'Lab (2)', 'Lab (3)']);
  });

  test(
    'a second connection with the same client ID gets a fresh one',
    () async {
      await sessions.open(profile('a', clientId: 'same-id'));
      await sessions.open(profile('b', clientId: 'same-id'));

      expect(created[0].lastProfile!.clientId, 'same-id');
      expect(
        created[1].lastProfile!.clientId,
        isNot('same-id'),
        reason: 'identical client IDs make the broker drop the older client',
      );
    },
  );

  test('each session has its own messages, tree and subscriptions', () async {
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));

    created[0].emit(MqttMessageRecord.text('only/a', '1'));
    created[1].emit(MqttMessageRecord.text('only/b', '2'));
    created[1].emit(MqttMessageRecord.text('only/b', '3'));
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final a = sessions.sessions[0];
    final b = sessions.sessions[1];
    expect(a.messages.messages.map((m) => m.topic), ['only/a']);
    expect(b.messages.messages.map((m) => m.topic), ['only/b', 'only/b']);
    expect(a.messages.tree.topicCount, 1);
    expect(b.messages.tree.find('only/a'), isNull);

    b.connection.subscribe('extra/#', 0);
    expect(created[1].subscriptions.map((s) => s.topic), ['#', 'extra/#']);
    expect(created[0].subscriptions.map((s) => s.topic), ['#']);

    b.messages.clear();
    expect(a.messages.messages, hasLength(1), reason: 'clear is per session');
  });

  test('per-session view state is remembered', () async {
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));
    sessions.sessions[0]
      ..tabIndex = 1
      ..searchText = 'temp';
    sessions.select(sessions.sessions[1].id);
    sessions.select(sessions.sessions[0].id);
    expect(sessions.active!.tabIndex, 1);
    expect(sessions.active!.searchText, 'temp');
  });

  test('closing disconnects it and selects a neighbour', () async {
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));
    await sessions.open(profile('c'));
    sessions.select(sessions.sessions[1].id); // b

    await sessions.close(sessions.sessions[1].id);

    expect(sessions.sessions.map((s) => s.name), ['a', 'c']);
    expect(sessions.active!.name, 'c');
    expect(created[1].status, LinkStatus.disconnected);
    expect(
      created[0].status,
      LinkStatus.connected,
      reason: 'others unaffected',
    );
    expect(created[2].status, LinkStatus.connected);
  });

  test('closing the last session empties the controller', () async {
    await sessions.open(profile('a'));
    await sessions.close(sessions.active!.id);
    expect(sessions.isEmpty, isTrue);
    expect(sessions.active, isNull);
  });

  test('closing a session that is not selected keeps the selection', () async {
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));
    await sessions.close(sessions.sessions[0].id);
    expect(sessions.active!.name, 'b');
  });

  test('is capped at maxSessions', () async {
    sessions.dispose();
    sessions = make(max: 2);
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));
    expect(sessions.isFull, isTrue);

    final failure = await sessions.open(profile('c'));
    expect(failure, isNotNull);
    expect(failure!.message, contains('up to 2'));
    expect(sessions.sessions, hasLength(2));
    expect(created, hasLength(2), reason: 'no client is created when full');

    await sessions.close(sessions.sessions.first.id);
    expect(await sessions.open(profile('c')), isNull);
  });

  test('a failed connection is not added and its client is released', () async {
    // The next client created will refuse.
    sessions.dispose();
    created = [];
    sessions = SessionsController(
      serviceFactory: () {
        final s = FakeMqttService()
          ..failWith = const ConnectException(
            ConnectErrorKind.badCredentials,
            'bad login',
          );
        created.add(s);
        return s;
      },
      messagesFlushInterval: const Duration(milliseconds: 5),
    );

    final failure = await sessions.open(profile('a'));
    expect(failure!.kind, ConnectErrorKind.badCredentials);
    expect(sessions.isEmpty, isTrue);
    expect(created.single.status, isNot(LinkStatus.connected));
  });

  test('a dropped connection shows in its own session only', () async {
    await sessions.open(profile('a'));
    await sessions.open(profile('b'));
    var notified = 0;
    sessions.addListener(() => notified++);

    created[0].setStatus(LinkStatus.reconnecting);
    await Future<void>.delayed(Duration.zero);

    expect(sessions.sessions[0].connection.status, LinkStatus.reconnecting);
    expect(sessions.sessions[1].connection.status, LinkStatus.connected);
    expect(notified, greaterThan(0), reason: 'the switcher must repaint');
  });
}
