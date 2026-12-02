import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/app.dart';
import 'package:mqtt_viewer/models/connection_profile.dart';
import 'package:mqtt_viewer/models/link_status.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/providers/profiles_controller.dart';
import 'package:mqtt_viewer/providers/sessions_controller.dart';
import 'package:mqtt_viewer/providers/settings_controller.dart';
import 'package:mqtt_viewer/services/connection_error.dart';
import 'package:mqtt_viewer/widgets/session_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

void main() {
  late FakeMqttService service;
  late InMemoryProfileRepository repository;
  late SessionsController sessions;
  // Every client the app created: the first is [service], later ones are new.
  late List<FakeMqttService> created;
  late ProfilesController profiles;
  late SettingsController settings;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    service = FakeMqttService();
    repository = InMemoryProfileRepository();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Built here, not in setUp: stream subscriptions and timers must be
    // created inside the test's fake-async zone for pump() to drive them.
    created = [];
    sessions = SessionsController(
      serviceFactory: () {
        final s = created.isEmpty ? service : FakeMqttService();
        created.add(s);
        return s;
      },
      messagesFlushInterval: const Duration(milliseconds: 10),
    );
    profiles = ProfilesController(repository);
    settings = SettingsController(preferences: SharedPreferencesAsync());
    await profiles.load();
    await tester.pumpWidget(
      MqttViewerApp(
        webFonts: false,
        settings: settings,
        profiles: profiles,
        sessions: sessions,
      ),
    );
  }

  // The saved-connection chip's title (the Name field also holds this text).
  final labBroker = find.byWidgetPredicate(
    (w) => w is Text && w.data == 'Lab broker',
  );

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> fillHostAndConnect(WidgetTester tester) async {
    await tester.enterText(field('Host'), 'broker.test');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
  }

  testWidgets('connection screen shows the defaults', (tester) async {
    await pumpApp(tester);

    expect(find.text('MQTT Viewer'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(field('Port')).controller!.text,
      '1883',
    );
    expect(
      tester.widget<TextFormField>(field('Topic filter')).controller!.text,
      '#',
    );
    expect(
      tester.widget<TextFormField>(field('Client ID')).controller!.text,
      startsWith('mqttv_'),
    );
    expect(
      find.text('WebSocket path'),
      findsNothing,
      reason: 'only shown when WebSocket is on',
    );

    await tester.tap(find.widgetWithText(SwitchListTile, 'Use WebSocket'));
    await tester.pump();
    expect(
      tester.widget<TextFormField>(field('WebSocket path')).controller!.text,
      '/mqtt',
    );
  });

  testWidgets('password is obscured and can be revealed', (tester) async {
    await pumpApp(tester);

    EditableText editable() => tester.widget<EditableText>(
      find.descendant(
        of: field('Password (optional)'),
        matching: find.byType(EditableText),
      ),
    );

    expect(editable().obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(editable().obscureText, isFalse);
  });

  testWidgets('validation blocks Connect without a host', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('Enter the broker host'), findsOneWidget);
    expect(service.lastProfile, isNull);
  });

  testWidgets('toggling TLS moves the default port to 8883 and back', (
    tester,
  ) async {
    await pumpApp(tester);
    String port() =>
        tester.widget<TextFormField>(field('Port')).controller!.text;

    await tester.tap(find.widgetWithText(SwitchListTile, 'Use TLS'));
    await tester.pump();
    expect(port(), '8883');
    await tester.tap(find.widgetWithText(SwitchListTile, 'Use TLS'));
    await tester.pump();
    expect(port(), '1883');
  });

  testWidgets(
    'connects, shows live messages newest first, topic tree, search',
    (tester) async {
      await pumpApp(tester);
      await tester.enterText(field('Username (optional)'), 'alice');
      await tester.enterText(field('Password (optional)'), 's3cret');
      await fillHostAndConnect(tester);

      expect(service.lastProfile!.host, 'broker.test');
      expect(service.lastProfile!.username, 'alice');
      expect(service.lastPassword, 's3cret');
      expect(find.text('Connected'), findsOneWidget);

      service.emit(MqttMessageRecord.text('home/kitchen/temp', '21.5'));
      service.emit(
        MqttMessageRecord.text(
          'home/garage/door',
          '{"open":true}',
          qos: 1,
          retained: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Messages tab: newest first, with QoS and retained badge.
      final garage = tester.getTopLeft(find.text('home/garage/door')).dy;
      final kitchen = tester.getTopLeft(find.text('home/kitchen/temp')).dy;
      expect(garage, lessThan(kitchen));
      expect(find.text('QoS 1'), findsOneWidget);
      expect(find.text('retained'), findsOneWidget);
      expect(
        find.textContaining('"open": true'),
        findsOneWidget,
        reason: 'JSON is pretty-printed',
      );

      // Search filters the list.
      await tester.enterText(
        find.widgetWithText(TextField, 'Filter by topic or payload'),
        'kitchen',
      );
      await tester.pump();
      expect(find.text('home/garage/door'), findsNothing);
      expect(find.text('home/kitchen/temp'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear filter'));
      await tester.pump();

      // Topic tree tab.
      await tester.tap(find.text('Topics'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand'));
      await tester.pump();
      expect(find.text('kitchen'), findsOneWidget);
      expect(find.text('garage'), findsOneWidget);
    },
  );

  testWidgets('pause holds messages back and resume delivers them', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    service.emit(MqttMessageRecord.text('late/topic', 'hello'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('late/topic'), findsNothing);
    expect(find.textContaining('paused · 1 waiting'), findsOneWidget);

    await tester.tap(find.byTooltip('Resume'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('late/topic'), findsOneWidget);
  });

  testWidgets('clear empties the list', (tester) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);
    service.emit(MqttMessageRecord.text('a/b', 'x'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('a/b'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear messages'));
    await tester.pump();
    expect(find.text('a/b'), findsNothing);
  });

  testWidgets('status indicator follows reconnecting / disconnected', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    service.setStatus(LinkStatus.reconnecting);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('Reconnecting'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    service.setStatus(LinkStatus.connected);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('Connected'), findsOneWidget);

    service.setStatus(LinkStatus.disconnected);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.text('Reconnect'), findsOneWidget);
  });

  testWidgets('publish tab sends topic, payload, QoS and retain', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(find.text('Enter a topic'), findsOneWidget);

    await tester.enterText(field('Topic'), 'cmd/light');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Payload (UTF-8 text)'),
      'ON',
    );
    await tester.tap(find.text('QoS 1'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Retain'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pump();

    expect(service.published, hasLength(1));
    final sent = service.published.single;
    expect(sent.topic, 'cmd/light');
    expect(sent.payload, 'ON');
    expect(sent.qos, 1);
    expect(sent.retain, isTrue);
  });

  testWidgets('wildcards are rejected when publishing', (tester) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    await tester.enterText(field('Topic'), 'a/#');
    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(find.textContaining('Wildcards'), findsOneWidget);
    expect(service.published, isEmpty);
  });

  testWidgets('subscriptions can be added and removed at runtime', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    await tester.tap(find.byTooltip('Subscriptions'));
    await tester.pumpAndSettle();
    expect(find.text('#'), findsOneWidget, reason: 'initial filter');

    await tester.enterText(
      find.widgetWithText(TextField, 'Topic filter'),
      'sensors/+/temp',
    );
    await tester.tap(find.byTooltip('Subscribe'));
    await tester.pumpAndSettle();
    expect(service.subscriptions.map((s) => s.topic), ['#', 'sensors/+/temp']);

    await tester.tap(find.byTooltip('Unsubscribe from #'));
    await tester.pumpAndSettle();
    expect(service.subscriptions.map((s) => s.topic), ['sensors/+/temp']);
  });

  testWidgets('invalid subscription filter shows an error', (tester) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);
    await tester.tap(find.byTooltip('Subscriptions'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Topic filter'),
      'a/#/b',
    );
    await tester.tap(find.byTooltip('Subscribe'));
    await tester.pump();
    expect(find.textContaining('last level'), findsOneWidget);
    expect(service.subscriptions.map((s) => s.topic), ['#']);
  });

  testWidgets('a failed connect shows the friendly error and stays put', (
    tester,
  ) async {
    await pumpApp(tester);
    service.failWith = const ConnectException(
      ConnectErrorKind.badCredentials,
      'The broker rejected the username or password. Check your credentials '
      'and try again.',
      detail: 'NoConnectionException: bad creds',
    );
    await fillHostAndConnect(tester);

    expect(
      find.textContaining('rejected the username or password'),
      findsOneWidget,
    );
    expect(find.text('Connect'), findsOneWidget, reason: 'still on the form');
    expect(find.text('Messages'), findsNothing);

    await tester.tap(find.text('Show technical details'));
    await tester.pump();
    expect(find.textContaining('bad creds'), findsOneWidget);
  });

  testWidgets(
    'save connection keeps profile, and password only in secure store',
    (tester) async {
      await pumpApp(tester);
      await tester.enterText(field('Name (optional)'), 'Lab broker');
      await tester.enterText(field('Host'), 'lab.local');
      await tester.enterText(field('Username (optional)'), 'bob');
      await tester.enterText(field('Password (optional)'), 'hunter2');
      await tester.tap(find.text('Save connection'));
      await tester.pumpAndSettle();

      final saved = repository.profiles.values.single;
      expect(saved.name, 'Lab broker');
      expect(saved.host, 'lab.local');
      expect(saved.username, 'bob');
      expect(
        saved.toJson().values.map((v) => '$v'),
        isNot(contains('hunter2')),
        reason: 'password is not part of the profile',
      );
      expect(repository.passwords[saved.id], 'hunter2');
      expect(find.text('SAVED CONNECTIONS'), findsOneWidget);
      expect(labBroker, findsOneWidget);

      // Loading it back into a fresh form restores everything, incl. password.
      await tester.tap(find.byTooltip('Delete Lab broker').first);
      await tester.pumpAndSettle();
      expect(find.text('Delete connection?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('New'));
      await tester.pump();
      expect(
        tester.widget<TextFormField>(field('Host')).controller!.text,
        isEmpty,
      );
      await tester.tap(labBroker);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(field('Host')).controller!.text,
        'lab.local',
      );
      expect(
        tester
            .widget<TextFormField>(field('Password (optional)'))
            .controller!
            .text,
        'hunter2',
      );
    },
  );

  testWidgets('deleting a saved connection removes it and its password', (
    tester,
  ) async {
    await repository.save(
      const ConnectionProfile(
        id: 'p1',
        name: 'Sample',
        host: 'sample.local',
        clientId: 'c1',
      ),
      password: 'pw',
    );
    await pumpApp(tester); // loads profiles from the repository
    await tester.pump();
    expect(find.text('Sample'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete Sample'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(repository.profiles, isEmpty);
    expect(repository.passwords, isEmpty);
    expect(find.text('Sample'), findsNothing);
  });

  Finder chip(String name) =>
      find.descendant(of: find.byType(SessionBar), matching: find.text(name));

  testWidgets('several connections stay open and can be switched', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester); // broker.test
    service.emit(MqttMessageRecord.text('from/first', 'one'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('from/first'), findsOneWidget);

    // Back to the form with "+", then add a second broker.
    await tester.tap(find.byTooltip('Add connection'));
    await tester.pumpAndSettle();
    expect(find.text('OPEN CONNECTIONS · 1 OF 5'), findsOneWidget);

    await tester.enterText(field('Host'), 'second.test');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(created, hasLength(2), reason: 'a separate client per connection');
    expect(chip('broker.test:1883'), findsOneWidget);
    expect(chip('second.test:1883'), findsOneWidget);
    expect(created[0].status, LinkStatus.connected);
    expect(created[1].status, LinkStatus.connected);

    // The new connection is shown; the first one's messages are not.
    created[1].emit(MqttMessageRecord.text('from/second', 'two'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('from/second'), findsOneWidget);
    expect(find.text('from/first'), findsNothing);

    // Switch back: the first connection's own log is there.
    await tester.tap(chip('broker.test:1883'));
    await tester.pumpAndSettle();
    expect(find.text('from/first'), findsOneWidget);
    expect(find.text('from/second'), findsNothing);

    // Closing one leaves the other connected.
    await tester.tap(find.byTooltip('Disconnect second.test:1883'));
    await tester.pumpAndSettle();
    expect(chip('second.test:1883'), findsNothing);
    expect(created[1].status, LinkStatus.disconnected);
    expect(created[0].status, LinkStatus.connected);
    expect(find.text('from/first'), findsOneWidget);
  });

  testWidgets('open connections are listed on the form and can be reopened', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    await tester.tap(find.byTooltip('Add connection'));
    await tester.pumpAndSettle();
    expect(find.text('Messages'), findsNothing, reason: 'on the form');
    expect(find.byTooltip('Disconnect broker.test:1883'), findsOneWidget);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Messages'), findsOneWidget, reason: 'viewer again');
    expect(created[0].status, LinkStatus.connected, reason: 'never dropped');
  });

  testWidgets('disconnecting the last connection returns to the form', (
    tester,
  ) async {
    await pumpApp(tester);
    await fillHostAndConnect(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect this connection'));
    await tester.pumpAndSettle();

    expect(created.single.status, LinkStatus.disconnected);
    expect(find.text('Messages'), findsNothing);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('theme button cycles system -> light -> dark', (tester) async {
    await pumpApp(tester);
    expect(settings.themeMode, ThemeMode.system);
    await tester.tap(find.byIcon(Icons.brightness_auto));
    await tester.pump();
    expect(settings.themeMode, ThemeMode.light);
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pump();
    expect(settings.themeMode, ThemeMode.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });
}
