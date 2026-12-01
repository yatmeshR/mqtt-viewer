import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/models/topic_tree.dart';

MqttMessageRecord msg(String topic, String payload, {DateTime? at}) =>
    MqttMessageRecord.text(topic, payload, timestamp: at);

List<String> paths(List<TopicRow> rows) => [for (final r in rows) r.node.path];

void main() {
  group('TopicTree.update', () {
    test('builds the hierarchy from topic levels', () {
      final tree = TopicTree()
        ..update(msg('home/kitchen/temp', '21'))
        ..update(msg('home/kitchen/humidity', '40'))
        ..update(msg('home/garage/door', 'open'));

      expect(tree.topicCount, 3);
      expect(tree.root.children.keys, ['home']);
      final home = tree.find('home')!;
      expect(home.children.keys, unorderedEquals(['kitchen', 'garage']));
      expect(home.latest, isNull, reason: 'intermediate nodes have no value');
      expect(home.subtreeTopicCount, 3);
      expect(tree.find('home/kitchen')!.subtreeTopicCount, 2);
      expect(tree.find('home/kitchen/temp')!.path, 'home/kitchen/temp');
    });

    test('keeps only the latest value per topic and counts messages', () {
      final tree = TopicTree()
        ..update(msg('a/b', 'one'))
        ..update(msg('a/b', 'two'))
        ..update(msg('a/b', 'three'));

      final node = tree.find('a/b')!;
      expect(node.latest!.payload.text, 'three');
      expect(node.messageCount, 3);
      expect(tree.topicCount, 1, reason: 'repeat values are not new topics');
    });

    test('a topic can be both a value and a parent', () {
      final tree = TopicTree()
        ..update(msg('a', 'parent value'))
        ..update(msg('a/b', 'child value'));

      final a = tree.find('a')!;
      expect(a.latest!.payload.text, 'parent value');
      expect(a.hasChildren, isTrue);
      expect(a.subtreeTopicCount, 2);
      expect(tree.topicCount, 2);
    });

    test('a value arriving later on an existing parent counts once', () {
      final tree = TopicTree()
        ..update(msg('a/b', '1'))
        ..update(msg('a', 'now has a value'));
      expect(tree.find('a')!.subtreeTopicCount, 2);
      expect(tree.topicCount, 2);
    });

    test('leading slash and empty levels are distinct topics', () {
      final tree = TopicTree()
        ..update(msg('/a', 'x'))
        ..update(msg('a', 'y'))
        ..update(msg(r'$SYS/broker/uptime', '5'));

      expect(tree.find('/a')!.latest!.payload.text, 'x');
      expect(tree.find('a')!.latest!.payload.text, 'y');
      expect(tree.find('/a')!.path, '/a');
      expect(tree.find(r'$SYS/broker/uptime'), isNotNull);
      expect(tree.find('')!.label, '(empty)');
    });

    test('find returns null for unknown topics and does not create them', () {
      final tree = TopicTree()..update(msg('a/b', '1'));
      expect(tree.find('a/c'), isNull);
      expect(tree.find('x'), isNull);
      expect(tree.find('a')!.children.keys, ['b']);
    });

    test('clear empties the tree', () {
      final tree = TopicTree()
        ..update(msg('a/b', '1'))
        ..clear();
      expect(tree.topicCount, 0);
      expect(tree.root.children, isEmpty);
      expect(tree.visibleRows(expanded: {}), isEmpty);
    });
  });

  group('numeric series', () {
    test('records numeric values oldest first', () {
      final t0 = DateTime(2026, 1, 1, 12);
      final tree = TopicTree()
        ..update(msg('t', '1', at: t0))
        ..update(msg('t', '2.5', at: t0.add(const Duration(seconds: 1))))
        ..update(msg('t', '3', at: t0.add(const Duration(seconds: 2))));

      final node = tree.find('t')!;
      expect(node.isNumeric, isTrue);
      expect(node.series.map((p) => p.value), [1, 2.5, 3]);
      expect(node.series.first.time, t0);
    });

    test('series is capped to the most recent points', () {
      final tree = TopicTree(maxSeriesPoints: 5);
      for (var i = 1; i <= 12; i++) {
        tree.update(msg('t', '$i'));
      }
      expect(tree.find('t')!.series.map((p) => p.value), [8, 9, 10, 11, 12]);
    });

    test('non-numeric topics have no series', () {
      final tree = TopicTree()
        ..update(msg('t', 'hello'))
        ..update(msg('j', '{"a":1}'));
      expect(tree.find('t')!.series, isEmpty);
      expect(tree.find('t')!.isNumeric, isFalse);
      expect(tree.find('j')!.isNumeric, isFalse);
    });

    test('series is dropped when a topic stops being numeric', () {
      final tree = TopicTree()
        ..update(msg('t', '1'))
        ..update(msg('t', '2'))
        ..update(msg('t', 'offline'));
      expect(tree.find('t')!.series, isEmpty);
      expect(tree.find('t')!.isNumeric, isFalse);
    });
  });

  group('limits', () {
    test(
      'new topics beyond maxTopics are rejected, existing ones still update',
      () {
        final tree = TopicTree(maxTopics: 2);
        expect(tree.update(msg('a', '1')), isTrue);
        expect(tree.update(msg('b', '1')), isTrue);
        expect(tree.update(msg('c', '1')), isFalse);
        expect(tree.truncated, isTrue);
        expect(tree.topicCount, 2);
        expect(tree.find('c'), isNull);

        expect(tree.update(msg('a', '2')), isTrue);
        expect(tree.find('a')!.latest!.payload.text, '2');
      },
    );

    test('clear resets the truncated flag', () {
      final tree = TopicTree(maxTopics: 1)
        ..update(msg('a', '1'))
        ..update(msg('b', '1'));
      expect(tree.truncated, isTrue);
      tree.clear();
      expect(tree.truncated, isFalse);
      expect(tree.update(msg('b', '1')), isTrue);
    });
  });

  group('visibleRows', () {
    TopicTree sample() => TopicTree()
      ..update(msg('home/kitchen/temp', '21'))
      ..update(msg('home/kitchen/humidity', '40'))
      ..update(msg('home/garage/door', 'open'))
      ..update(msg('office/temp', '19'));

    test('collapsed by default: only top-level topics', () {
      final rows = sample().visibleRows(expanded: {});
      expect(paths(rows), ['home', 'office']);
      expect(rows.every((r) => r.depth == 0), isTrue);
      expect(rows.every((r) => !r.expanded), isTrue);
    });

    test('expanding a node reveals its children, sorted, with depth', () {
      final rows = sample().visibleRows(expanded: {'home'});
      expect(paths(rows), ['home', 'home/garage', 'home/kitchen', 'office']);
      expect(rows[0].expanded, isTrue);
      expect(rows[1].depth, 1);
    });

    test('nested expansion', () {
      final rows = sample().visibleRows(expanded: {'home', 'home/kitchen'});
      expect(paths(rows), [
        'home',
        'home/garage',
        'home/kitchen',
        'home/kitchen/humidity',
        'home/kitchen/temp',
        'office',
      ]);
      expect(rows[4].depth, 2);
    });

    test('collapsed parent hides expanded descendants', () {
      final rows = sample().visibleRows(expanded: {'home/kitchen'});
      expect(paths(rows), ['home', 'office']);
    });

    test('branchPaths lists every node with children', () {
      expect(sample().branchPaths, {
        'home',
        'home/kitchen',
        'home/garage',
        'office',
      });
    });

    test('filter by topic keeps matches and their ancestors, expanded', () {
      final rows = sample().visibleRows(
        expanded: {},
        lowerCaseQuery: 'kitchen',
      );
      expect(paths(rows), [
        'home',
        'home/kitchen',
        'home/kitchen/humidity',
        'home/kitchen/temp',
      ]);
    });

    test('filter by payload text', () {
      final rows = sample().visibleRows(expanded: {}, lowerCaseQuery: 'open');
      expect(paths(rows), ['home', 'home/garage', 'home/garage/door']);
    });

    test('filter with no match yields nothing', () {
      expect(
        sample().visibleRows(expanded: {}, lowerCaseQuery: 'zzz'),
        isEmpty,
      );
    });
  });
}
