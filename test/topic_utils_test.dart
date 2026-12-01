import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/connection_profile.dart';
import 'package:mqtt_viewer/models/topic_utils.dart';
import 'package:mqtt_viewer/services/client_settings.dart';

void main() {
  group('validateTopicFilter', () {
    for (final ok in [
      '#',
      '+',
      'a',
      'a/b',
      'a/+/c',
      'a/#',
      '+/+/#',
      '/a',
      r'$SYS/#',
    ]) {
      test('accepts "$ok"', () => expect(validateTopicFilter(ok), isNull));
    }
    for (final bad in ['', 'a/#/b', 'a#', '#a', 'a/b+', '+a', 'a\u0000b']) {
      test(
        'rejects "${bad.replaceAll('\u0000', r'\0')}"',
        () => expect(validateTopicFilter(bad), isNotNull),
      );
    }
  });

  group('validatePublishTopic', () {
    test('accepts concrete topics', () {
      expect(validatePublishTopic('home/kitchen/light'), isNull);
    });
    test('rejects empty and wildcard topics', () {
      expect(validatePublishTopic(''), isNotNull);
      expect(validatePublishTopic('home/+'), isNotNull);
      expect(validatePublishTopic('home/#'), isNotNull);
    });
  });

  group('validateTopicFilterList / splitTopicFilters', () {
    test('splits on commas and trims', () {
      expect(splitTopicFilters(' a/b , c/# ,, '), ['a/b', 'c/#']);
    });
    test('validates every entry', () {
      expect(validateTopicFilterList('a/b, c/#'), isNull);
      expect(validateTopicFilterList('a/b, c/#/d'), isNotNull);
      expect(validateTopicFilterList(' , '), isNotNull);
    });
  });

  group('ConnectionProfile', () {
    const profile = ConnectionProfile(
      id: 'id-1',
      name: 'Home',
      host: 'broker.local',
      port: 8883,
      username: 'alice',
      clientId: 'client-1',
      useTls: true,
      useWebSocket: true,
      webSocketPath: '/ws',
      topicFilter: 'a/#, b/+',
      allowUntrustedCertificate: true,
    );

    test('JSON round-trip', () {
      final copy = ConnectionProfile.fromJson(profile.toJson());
      expect(copy.toJson(), profile.toJson());
      expect(copy.topicFilters, ['a/#', 'b/+']);
    });

    test('defaults: port 1883 and topic filter #', () {
      final p = ConnectionProfile.fromJson({'id': 'x', 'host': 'h'});
      expect(p.port, 1883);
      expect(p.topicFilter, '#');
      expect(p.webSocketPath, '/mqtt');
      expect(p.useTls, isFalse);
      expect(p.allowUntrustedCertificate, isFalse);
    });

    test('never serialises or prints a password', () {
      expect(profile.toJson().keys, isNot(contains('password')));
      expect(profile.toString().toLowerCase(), isNot(contains('password')));
    });

    test('generated client ids are unique and short enough for any broker', () {
      final ids = {
        for (var i = 0; i < 50; i++) ConnectionProfile.generateClientId(),
      };
      expect(ids, hasLength(50));
      expect(ids.every((id) => id.length <= 23), isTrue);
    });

    test('displayName falls back to host:port', () {
      expect(profile.copyWith(name: '  ').displayName, 'broker.local:8883');
      expect(profile.displayName, 'Home');
    });
  });

  group('ClientSettings.webSocketUrl', () {
    ClientSettings settings({
      String host = 'broker.local',
      bool tls = false,
      String path = '/mqtt',
    }) => ClientSettings(
      host: host,
      port: 9001,
      clientId: 'c',
      useTls: tls,
      useWebSocket: true,
      webSocketPath: path,
      allowUntrustedCertificate: false,
    );

    test('ws and wss schemes', () {
      expect(settings().webSocketUrl, 'ws://broker.local/mqtt');
      expect(settings(tls: true).webSocketUrl, 'wss://broker.local/mqtt');
    });

    test('adds a missing leading slash and handles empty path', () {
      expect(settings(path: 'mqtt').webSocketUrl, 'ws://broker.local/mqtt');
      expect(settings(path: '').webSocketUrl, 'ws://broker.local');
    });

    test('brackets IPv6 literals', () {
      expect(settings(host: '::1').webSocketUrl, 'ws://[::1]/mqtt');
      expect(settings(host: '[::1]').webSocketUrl, 'ws://[::1]/mqtt');
    });
  });
}
