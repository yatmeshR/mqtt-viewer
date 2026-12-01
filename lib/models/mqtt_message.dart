import 'dart:convert';
import 'dart:typed_data';

import 'payload.dart';

/// One message received from the broker.
class MqttMessageRecord {
  MqttMessageRecord({
    required this.topic,
    required Uint8List payload,
    required this.qos,
    required this.retained,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now(),
       payload = decodePayload(payload);

  /// Convenience for tests: build a record from a UTF-8 string.
  factory MqttMessageRecord.text(
    String topic,
    String text, {
    int qos = 0,
    bool retained = false,
    DateTime? timestamp,
  }) => MqttMessageRecord(
    topic: topic,
    payload: Uint8List.fromList(utf8.encode(text)),
    qos: qos,
    retained: retained,
    timestamp: timestamp,
  );

  final String topic;
  final DecodedPayload payload;
  final int qos;
  final bool retained;
  final DateTime timestamp;

  /// Does this message match a user's search text? Searches the topic and the
  /// payload text (hex for binary), case-insensitively.
  /// [lowerCaseQuery] must already be lower-cased.
  bool matches(String lowerCaseQuery) {
    if (lowerCaseQuery.isEmpty) return true;
    return topic.toLowerCase().contains(lowerCaseQuery) ||
        payload.containsIgnoreCase(lowerCaseQuery);
  }
}
