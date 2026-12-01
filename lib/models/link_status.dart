/// Where the connection to the broker currently stands.
enum LinkStatus {
  disconnected,
  connecting,
  connected,

  /// The link dropped and the client is retrying on its own.
  reconnecting;

  String get label => switch (this) {
    LinkStatus.disconnected => 'Disconnected',
    LinkStatus.connecting => 'Connecting',
    LinkStatus.connected => 'Connected',
    LinkStatus.reconnecting => 'Reconnecting',
  };
}

/// A topic filter the client is subscribed to.
class TopicSubscription {
  const TopicSubscription(this.topic, this.qos);
  final String topic;
  final int qos;
}
