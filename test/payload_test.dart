import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/models/mqtt_message.dart';
import 'package:mqtt_viewer/models/payload.dart';

DecodedPayload decodeText(String s) =>
    decodePayload(Uint8List.fromList(utf8.encode(s)));

void main() {
  group('decodePayload classification', () {
    test('empty payload', () {
      final p = decodePayload(Uint8List(0));
      expect(p.kind, PayloadKind.empty);
      expect(p.pretty, '(empty payload)');
      expect(p.isNumeric, isFalse);
    });

    test('plain text', () {
      final p = decodeText('hello world');
      expect(p.kind, PayloadKind.text);
      expect(p.text, 'hello world');
      expect(p.pretty, 'hello world');
      expect(p.copyText, 'hello world');
    });

    test('unicode text round-trips', () {
      final p = decodeText('temperature: 21°C ✓');
      expect(p.kind, PayloadKind.text);
      expect(p.text, 'temperature: 21°C ✓');
    });

    test('multi-line text keeps tabs and newlines', () {
      expect(decodeText('a\tb\r\nc').kind, PayloadKind.text);
    });

    test('invalid UTF-8 is binary', () {
      final p = decodePayload(Uint8List.fromList([0xFF, 0xFE, 0x00, 0x41]));
      expect(p.kind, PayloadKind.binary);
      expect(p.text, isNull);
      expect(p.isBinary, isTrue);
    });

    test('valid UTF-8 with control bytes is still binary', () {
      final p = decodePayload(Uint8List.fromList([0x01, 0x02, 0x03, 0x41]));
      expect(p.kind, PayloadKind.binary);
    });

    test('NUL bytes are binary', () {
      expect(
        decodePayload(Uint8List.fromList([0x41, 0x00])).kind,
        PayloadKind.binary,
      );
    });
  });

  group('numbers', () {
    for (final entry in {
      '23': 23.0,
      '23.5': 23.5,
      '-4.25': -4.25,
      '+7': 7.0,
      '.5': 0.5,
      '5.': 5.0,
      '1e3': 1000.0,
      '-2.5E-2': -0.025,
      '  42  ': 42.0,
      '42\n': 42.0,
    }.entries) {
      test('"${entry.key.replaceAll('\n', r'\n')}" is numeric', () {
        final p = decodeText(entry.key);
        expect(p.kind, PayloadKind.number);
        expect(p.number, entry.value);
        expect(p.isNumeric, isTrue);
      });
    }

    for (final text in [
      'NaN',
      'Infinity',
      '-Infinity',
      '0x1A',
      '12abc',
      '1,5',
      '1 2',
      '--1',
      '1e',
      'true',
      '',
    ]) {
      test('"$text" is not numeric', () {
        final p = decodeText(text);
        expect(p.number, isNull);
        expect(p.kind, isNot(PayloadKind.number));
      });
    }

    test('overflowing literal is not treated as a number', () {
      // double.parse('1e999') is Infinity: must not reach the chart.
      expect(decodeText('1e999').number, isNull);
    });
  });

  group('JSON', () {
    test('object is detected and pretty-printed', () {
      final p = decodeText('{"temp":21.5,"tags":["a","b"],"ok":true}');
      expect(p.kind, PayloadKind.json);
      expect(p.pretty, '''{
  "temp": 21.5,
  "tags": [
    "a",
    "b"
  ],
  "ok": true
}''');
    });

    test('array is detected', () {
      final p = decodeText('[1, 2, 3]');
      expect(p.kind, PayloadKind.json);
      expect(p.pretty, '[\n  1,\n  2,\n  3\n]');
    });

    test('leading whitespace is fine', () {
      expect(decodeText('  \n {"a":1}').kind, PayloadKind.json);
    });

    test('copy keeps the original, un-reformatted text', () {
      const raw = '{"a":1,"b":2}';
      expect(decodeText(raw).copyText, raw);
    });

    test('broken JSON falls back to text', () {
      final p = decodeText('{"temp": 21.5');
      expect(p.kind, PayloadKind.text);
      expect(p.pretty, '{"temp": 21.5');
    });

    test('JSON scalar string stays text', () {
      expect(decodeText('"hello"').kind, PayloadKind.text);
    });

    test('a bare number is a number, not JSON', () {
      expect(decodeText('12').kind, PayloadKind.number);
    });
  });

  group('hex', () {
    test('bytesToHex', () {
      expect(bytesToHex([0, 15, 255]), '000fff');
      expect(bytesToHex([0, 15, 255], separator: ' '), '00 0f ff');
      expect(bytesToHex([]), '');
    });

    test('hexDump formats offset, bytes and ASCII gutter', () {
      final dump = hexDump(utf8.encode('Hello, MQTT!\n\u0001'));
      expect(
        dump,
        startsWith('00000000  48 65 6c 6c 6f 2c 20 4d  51 54 54 21 0a 01'),
      );
      expect(dump, endsWith('|Hello, MQTT!..|'));
    });

    test('hexDump wraps at 16 bytes per line', () {
      final dump = hexDump(List<int>.generate(20, (i) => i));
      final lines = dump.split('\n');
      expect(lines, hasLength(2));
      expect(lines[1], startsWith('00000010  10 11 12 13'));
    });

    test('hexDump caps very large payloads', () {
      final dump = hexDump(List<int>.filled(100, 0xAB), maxBytes: 32);
      expect(dump, contains('… 68 more bytes not shown'));
      expect(dump.split('\n'), hasLength(3));
    });

    test('binary payload pretty-prints as hex and copies as compact hex', () {
      final p = decodePayload(Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF]));
      expect(p.kind, PayloadKind.binary);
      expect(p.pretty, contains('de ad be ef'));
      expect(p.copyText, 'deadbeef');
    });
  });

  group('preview', () {
    test('collapses whitespace and truncates', () {
      final p = decodeText('line one\n   line two');
      expect(p.preview(), 'line one line two');
      expect(decodeText('x' * 300).preview(maxChars: 10), 'xxxxxxxxxx…');
    });

    test('binary preview is hex', () {
      final p = decodePayload(Uint8List.fromList([1, 2, 255, 254]));
      expect(p.preview(), '01 02 ff fe');
    });
  });

  group('MqttMessageRecord.matches', () {
    final record = MqttMessageRecord.text('Home/Kitchen/Temp', '{"Value": 21}');

    test('empty query matches everything', () {
      expect(record.matches(''), isTrue);
    });

    test('matches topic case-insensitively', () {
      expect(record.matches('kitchen'), isTrue);
    });

    test('matches payload case-insensitively', () {
      expect(record.matches('"value"'), isTrue);
    });

    test('does not match unrelated text', () {
      expect(record.matches('garage'), isFalse);
    });

    test('binary payloads are searchable by hex', () {
      final bin = MqttMessageRecord(
        topic: 't',
        payload: Uint8List.fromList([0xDE, 0xAD, 0xFF]),
        qos: 0,
        retained: false,
      );
      expect(bin.matches('de ad'), isTrue);
    });
  });
}
