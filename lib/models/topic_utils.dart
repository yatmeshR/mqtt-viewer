// Validation helpers for MQTT topic names and filters.

/// Returns an error message, or `null` if [filter] is a valid subscription
/// filter (`+` and `#` wildcards allowed, `#` only as the last level).
String? validateTopicFilter(String filter) {
  if (filter.isEmpty) return 'Enter a topic filter';
  if (filter.contains('\u0000')) {
    return 'Topic must not contain null characters';
  }
  if (filter.length > 65535) return 'Topic is too long';
  final levels = filter.split('/');
  for (var i = 0; i < levels.length; i++) {
    final level = levels[i];
    if (level.contains('#')) {
      if (level != '#') return '"#" must be a whole level (e.g. sensors/#)';
      if (i != levels.length - 1) {
        return '"#" is only allowed as the last level';
      }
    }
    if (level.contains('+') && level != '+') {
      return '"+" must be a whole level (e.g. sensors/+/temp)';
    }
  }
  return null;
}

/// Returns an error message, or `null` if [topic] is valid for publishing
/// (no wildcards).
String? validatePublishTopic(String topic) {
  if (topic.isEmpty) return 'Enter a topic';
  if (topic.contains('+') || topic.contains('#')) {
    return 'Wildcards (+ and #) are not allowed when publishing';
  }
  if (topic.contains('\u0000')) return 'Topic must not contain null characters';
  if (topic.length > 65535) return 'Topic is too long';
  return null;
}

/// Validates a comma-separated list of filters. Returns the first error.
String? validateTopicFilterList(String raw) {
  final parts = raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'Enter at least one topic filter';
  for (final part in parts) {
    final error = validateTopicFilter(part);
    if (error != null) return error;
  }
  return null;
}
