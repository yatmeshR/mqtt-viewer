import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/providers/messages_controller.dart';

MqttMessageRecord msg(String topic, String payload) =>
    MqttMessageRecord.text(topic, payload);

void main() {
  late StreamController<MqttMessageRecord> source;
  late MessagesController controller;

  setUp(() {
    source = StreamController<MqttMessageRecord>.broadcast();
    controller = MessagesController(source.stream, maxMessages: 5);
  });

  tearDown(() {
    controller.dispose();
    source.close();
  });

  void feed(Iterable<MqttMessageRecord> messages) {
    for (final m in messages) {
      controller.ingest(m);
    }
    controller.flush();
  }

  test('lists newest first', () {
    feed([msg('a', '1'), msg('a', '2'), msg('a', '3')]);
    expect(controller.messages.map((m) => m.payload.text), ['3', '2', '1']);
  });

  test('keeps only the newest maxMessages (cap)', () {
    feed([for (var i = 1; i <= 12; i++) msg('t', '$i')]);
    expect(controller.messages.map((m) => m.payload.text), [
      '12',
      '11',
      '10',
      '9',
      '8',
    ]);
    expect(controller.totalReceived, 12, reason: 'counter is not capped');
  });

  test('the default cap is 1000', () {
    final c = MessagesController(const Stream.empty());
    expect(c.maxMessages, 1000);
    c.dispose();
  });

  test('messages from the stream are batched into the next flush', () async {
    final fast = MessagesController(
      source.stream,
      flushInterval: const Duration(milliseconds: 10),
    );
    addTearDown(fast.dispose);
    var notifications = 0;
    fast.addListener(() => notifications++);

    for (var i = 0; i < 50; i++) {
      source.add(msg('t', '$i'));
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(fast.messages, hasLength(50));
    expect(
      notifications,
      lessThan(10),
      reason: '50 messages must not cause 50 rebuilds',
    );
  });

  test('tree gets the latest value per topic', () {
    feed([msg('a/b', '1'), msg('a/b', '2'), msg('a/c', 'x')]);
    expect(controller.tree.find('a/b')!.latest!.payload.text, '2');
    expect(controller.tree.topicCount, 2);
  });

  group('pause / resume', () {
    test('paused: nothing changes until resumed, then nothing is lost', () {
      feed([msg('t', '1')]);
      controller.pause();
      feed([msg('t', '2'), msg('t', '3')]);

      expect(controller.paused, isTrue);
      expect(controller.messages.map((m) => m.payload.text), ['1']);
      expect(controller.tree.find('t')!.latest!.payload.text, '1');
      expect(controller.heldCount, 2);

      controller.resume();
      expect(controller.paused, isFalse);
      expect(controller.heldCount, 0);
      expect(controller.messages.map((m) => m.payload.text), ['3', '2', '1']);
      expect(controller.tree.find('t')!.latest!.payload.text, '3');
    });

    test('held messages are capped too', () {
      controller.pause();
      feed([for (var i = 1; i <= 20; i++) msg('t', '$i')]);
      expect(controller.heldCount, 5);
      controller.resume();
      expect(controller.messages.first.payload.text, '20');
    });
  });

  test('clear empties log, tree and counters', () {
    feed([msg('a/b', '1'), msg('c', '2')]);
    controller.clear();
    expect(controller.messages, isEmpty);
    expect(controller.tree.topicCount, 0);
    expect(controller.topicRows, isEmpty);
    expect(controller.totalReceived, 0);

    feed([msg('a/b', '9')]);
    expect(controller.messages, hasLength(1));
  });

  test('clear while paused also drops held messages', () {
    controller.pause();
    feed([msg('t', '1')]);
    controller.clear();
    controller.resume();
    expect(controller.messages, isEmpty);
  });

  group('search filter', () {
    setUp(() {
      feed([
        msg('home/kitchen/temp', '21'),
        msg('home/garage/door', 'OPEN'),
        msg('office/temp', '{"value": 19}'),
      ]);
    });

    test('filters by topic text, case-insensitively', () {
      controller.setQuery('  KITCHEN ');
      expect(controller.messages.map((m) => m.topic), ['home/kitchen/temp']);
      expect(controller.isFiltering, isTrue);
    });

    test('filters by payload text', () {
      controller.setQuery('open');
      expect(controller.messages.map((m) => m.topic), ['home/garage/door']);
      controller.setQuery('"value"');
      expect(controller.messages.map((m) => m.topic), ['office/temp']);
    });

    test('also filters the topic tree', () {
      controller.setQuery('garage');
      expect(controller.topicRows.map((r) => r.node.path), [
        'home',
        'home/garage',
        'home/garage/door',
      ]);
    });

    test('clearing the query restores everything', () {
      controller.setQuery('garage');
      controller.setQuery('');
      expect(controller.messages, hasLength(3));
      expect(controller.isFiltering, isFalse);
    });

    test('new messages that match appear, others do not', () {
      controller.setQuery('temp');
      feed([msg('office/temp', '20'), msg('garage/light', 'on')]);
      expect(controller.messages.map((m) => m.payload.text), [
        '20',
        '{"value": 19}',
        '21',
      ]);
    });
  });

  group('topic tree expansion', () {
    test('toggle, expandAll, collapseAll', () {
      feed([msg('a/b/c', '1'), msg('a/d', '2')]);
      expect(controller.topicRows.map((r) => r.node.path), ['a']);

      controller.toggleExpanded('a');
      expect(controller.topicRows.map((r) => r.node.path), ['a', 'a/b', 'a/d']);

      controller.collapseAll();
      expect(controller.topicRows.map((r) => r.node.path), ['a']);

      controller.expandAll();
      expect(controller.topicRows.map((r) => r.node.path), [
        'a',
        'a/b',
        'a/b/c',
        'a/d',
      ]);
    });
  });

  test('reset clears everything including pause, query and expansion', () {
    feed([msg('a/b', '1')]);
    controller
      ..pause()
      ..setQuery('x')
      ..toggleExpanded('a');
    controller.reset();
    expect(controller.paused, isFalse);
    expect(controller.query, isEmpty);
    expect(controller.expanded, isEmpty);
    expect(controller.messages, isEmpty);
  });

  test('numeric series is available for charts', () {
    feed([msg('t', '1'), msg('t', '2'), msg('t', '4')]);
    expect(controller.seriesFor('t').map((p) => p.value), [1, 2, 4]);
    expect(controller.seriesFor('unknown'), isEmpty);
  });
}
