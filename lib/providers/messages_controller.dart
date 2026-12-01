import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/mqtt_message.dart';
import '../models/topic_tree.dart';

/// Everything the viewer shows: the capped message log, the topic tree,
/// numeric history for charts, pause state and the search filter.
///
/// Messages can arrive hundreds of times per second, so they are queued and
/// applied in batches ([flushInterval]) to keep the UI at a steady frame rate.
class MessagesController extends ChangeNotifier {
  MessagesController(
    Stream<MqttMessageRecord> source, {
    this.maxMessages = 1000,
    this.flushInterval = const Duration(milliseconds: 100),
    TopicTree? tree,
  }) : tree = tree ?? TopicTree() {
    _sub = source.listen(ingest);
  }

  /// The log keeps only the newest [maxMessages].
  final int maxMessages;
  final Duration flushInterval;
  final TopicTree tree;

  late final StreamSubscription<MqttMessageRecord> _sub;
  Timer? _flushTimer;

  /// Oldest first; displayed newest first.
  final List<MqttMessageRecord> _log = [];
  final List<MqttMessageRecord> _incoming = [];
  final List<MqttMessageRecord> _heldWhilePaused = [];

  bool _paused = false;
  String _query = '';
  final Set<String> _expanded = {};
  int _totalReceived = 0;

  List<MqttMessageRecord>? _messagesCache;
  List<TopicRow>? _rowsCache;

  bool get paused => _paused;
  String get query => _query;
  Set<String> get expanded => _expanded;

  /// Messages received this session (not capped).
  int get totalReceived => _totalReceived;

  /// Messages received while paused, waiting for resume (itself capped).
  int get heldCount => _heldWhilePaused.length;

  /// Messages kept in the log, before filtering.
  int get logSize => _log.length;

  bool get isFiltering => _query.isNotEmpty;

  /// The log filtered by the search text, newest first.
  List<MqttMessageRecord> get messages =>
      _messagesCache ??= _filteredNewestFirst();

  /// Visible topic tree rows for the current expansion/filter state.
  List<TopicRow> get topicRows => _rowsCache ??= tree.visibleRows(
    expanded: _expanded,
    lowerCaseQuery: _query,
  );

  List<SeriesPoint> seriesFor(String topic) =>
      tree.find(topic)?.series ?? const [];

  /// Queues one message. While paused it is held back instead.
  void ingest(MqttMessageRecord message) {
    if (_paused) {
      _heldWhilePaused.add(message);
      if (_heldWhilePaused.length > maxMessages) {
        _heldWhilePaused.removeRange(0, _heldWhilePaused.length - maxMessages);
      }
    } else {
      _incoming.add(message);
    }
    _flushTimer ??= Timer(flushInterval, flush);
  }

  /// Applies queued messages and notifies listeners. Called by the timer;
  /// public so tests can drive it without waiting.
  void flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_incoming.isNotEmpty) {
      for (final message in _incoming) {
        _apply(message);
      }
      _incoming.clear();
      final overflow = _log.length - maxMessages;
      if (overflow > 0) _log.removeRange(0, overflow);
      _messagesCache = null;
      _rowsCache = null;
    }
    notifyListeners();
  }

  void _apply(MqttMessageRecord message) {
    _totalReceived++;
    _log.add(message);
    tree.update(message);
  }

  void pause() {
    if (_paused) return;
    _paused = true;
    notifyListeners();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    _incoming.addAll(_heldWhilePaused);
    _heldWhilePaused.clear();
    flush();
  }

  /// Empties the log, topic tree and charts.
  void clear() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _log.clear();
    _incoming.clear();
    _heldWhilePaused.clear();
    _totalReceived = 0;
    tree.clear();
    _messagesCache = null;
    _rowsCache = null;
    notifyListeners();
  }

  /// Start-of-session reset: [clear] plus pause, search and tree state.
  void reset() {
    _paused = false;
    _query = '';
    _expanded.clear();
    clear();
  }

  void setQuery(String value) {
    final next = value.trim().toLowerCase();
    if (next == _query) return;
    _query = next;
    _messagesCache = null;
    _rowsCache = null;
    notifyListeners();
  }

  void toggleExpanded(String path) {
    if (!_expanded.remove(path)) _expanded.add(path);
    _rowsCache = null;
    notifyListeners();
  }

  void expandAll() {
    _expanded
      ..clear()
      ..addAll(tree.branchPaths);
    _rowsCache = null;
    notifyListeners();
  }

  void collapseAll() {
    _expanded.clear();
    _rowsCache = null;
    notifyListeners();
  }

  List<MqttMessageRecord> _filteredNewestFirst() {
    final result = <MqttMessageRecord>[];
    for (var i = _log.length - 1; i >= 0; i--) {
      final message = _log[i];
      if (_query.isEmpty || message.matches(_query)) result.add(message);
    }
    return result;
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    _sub.cancel();
    super.dispose();
  }
}
