import 'mqtt_message.dart';

/// One numeric reading of a topic, used by the live chart.
class SeriesPoint {
  const SeriesPoint(this.time, this.value);
  final DateTime time;
  final double value;
}

/// A node in the topic hierarchy (`home/kitchen/temp` -> home > kitchen > temp).
class TopicNode {
  TopicNode._(this.name, this.path, this.parent);

  /// The last level of the topic, e.g. `temp`. Empty levels (a leading `/`)
  /// have an empty name.
  final String name;

  /// The full topic, e.g. `home/kitchen/temp`.
  final String path;
  final TopicNode? parent;
  final Map<String, TopicNode> children = {};

  /// The latest message published exactly on this topic, if any. Intermediate
  /// nodes (`home`) may have no value of their own.
  MqttMessageRecord? latest;

  /// Messages seen on exactly this topic.
  int messageCount = 0;

  /// Number of topics with a value in this node's subtree (including itself).
  int subtreeTopicCount = 0;

  /// Recent numeric values, oldest first. Empty for non-numeric topics.
  final List<SeriesPoint> series = [];

  bool get hasChildren => children.isNotEmpty;

  /// Whether the latest value is a number that can be charted.
  bool get isNumeric => latest?.payload.isNumeric ?? false;

  String get label => name.isEmpty ? '(empty)' : name;
}

/// A node as it should be drawn: with its depth and expansion state.
class TopicRow {
  const TopicRow(this.node, this.depth, this.expanded);
  final TopicNode node;
  final int depth;
  final bool expanded;
}

/// Latest value per topic, organised as a tree.
class TopicTree {
  TopicTree({this.maxTopics = 5000, this.maxSeriesPoints = 300});

  /// Safety cap: a broker with unbounded topic ids (e.g. one topic per
  /// request) must not grow the tree forever. Messages for topics beyond the
  /// cap are still shown in the message list; they just do not get a node.
  final int maxTopics;
  final int maxSeriesPoints;

  final TopicNode root = TopicNode._('', '', null);

  int _topicCount = 0;

  /// Number of distinct topics (nodes that have a value).
  int get topicCount => _topicCount;

  /// True once [maxTopics] was hit and a new topic was turned away.
  bool truncated = false;

  /// Records [message] as the latest value for its topic.
  /// Returns false if the topic was rejected because the tree is full.
  bool update(MqttMessageRecord message) {
    final node = _nodeFor(message.topic, create: true);
    if (node == null) {
      truncated = true;
      return false;
    }

    if (node.latest == null) {
      _topicCount++;
      for (TopicNode? n = node; n != null; n = n.parent) {
        n.subtreeTopicCount++;
      }
    }
    node.latest = message;
    node.messageCount++;

    final number = message.payload.number;
    if (number != null) {
      node.series.add(SeriesPoint(message.timestamp, number));
      if (node.series.length > maxSeriesPoints) {
        node.series.removeRange(0, node.series.length - maxSeriesPoints);
      }
    } else {
      // The topic stopped being numeric; a stale chart would mislead.
      node.series.clear();
    }
    return true;
  }

  /// The node for [topic], or null if never seen.
  TopicNode? find(String topic) => _nodeFor(topic, create: false);

  void clear() {
    root.children.clear();
    root.latest = null;
    root.subtreeTopicCount = 0;
    _topicCount = 0;
    truncated = false;
  }

  TopicNode? _nodeFor(String topic, {required bool create}) {
    var node = root;
    var path = '';
    for (final level in topic.split('/')) {
      path = path.isEmpty && node == root ? level : '$path/$level';
      var child = node.children[level];
      if (child == null) {
        if (!create) return null;
        // Count prospective new nodes against the cap using topicCount as a
        // proxy: intermediate nodes are cheap, values are what we bound.
        if (_topicCount >= maxTopics) return null;
        child = TopicNode._(level, path, node);
        node.children[level] = child;
      }
      node = child;
    }
    return node;
  }

  /// All paths of nodes that have children (for "expand all").
  Set<String> get branchPaths {
    final result = <String>{};
    void visit(TopicNode n) {
      if (n.hasChildren) {
        if (n != root) result.add(n.path);
        n.children.values.forEach(visit);
      }
    }

    visit(root);
    return result;
  }

  /// Flattens the tree into the rows to draw.
  ///
  /// With an empty [query], only children of [expanded] nodes are listed.
  /// With a query, every node that matches (topic or latest payload), plus its
  /// ancestors, is listed and the matching branches are shown expanded.
  List<TopicRow> visibleRows({
    required Set<String> expanded,
    String lowerCaseQuery = '',
  }) {
    final rows = <TopicRow>[];
    final filtering = lowerCaseQuery.isNotEmpty;
    final keep = filtering ? _matchingNodes(lowerCaseQuery) : null;

    void visit(TopicNode node, int depth) {
      final children = node.children.values.toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      for (final child in children) {
        if (keep != null && !keep.contains(child)) continue;
        final isExpanded = filtering || expanded.contains(child.path);
        rows.add(TopicRow(child, depth, child.hasChildren && isExpanded));
        if (child.hasChildren && isExpanded) visit(child, depth + 1);
      }
    }

    visit(root, 0);
    return rows;
  }

  /// Nodes that match [query] plus all of their ancestors.
  Set<TopicNode> _matchingNodes(String query) {
    final keep = <TopicNode>{};
    bool visit(TopicNode node) {
      var any = false;
      for (final child in node.children.values) {
        if (visit(child)) any = true;
      }
      final selfMatches =
          node != root &&
          (node.path.toLowerCase().contains(query) ||
              (node.latest?.payload.containsIgnoreCase(query) ?? false));
      if (selfMatches || any) {
        keep.add(node);
        return true;
      }
      return false;
    }

    visit(root);
    return keep;
  }
}
