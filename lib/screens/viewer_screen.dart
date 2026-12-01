import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/link_status.dart';
import '../providers/connection_controller.dart';
import '../providers/messages_controller.dart';
import '../providers/settings_controller.dart';
import '../theme/nms_theme.dart';
import '../widgets/format.dart';
import '../widgets/message_detail_sheet.dart';
import '../widgets/nms_widgets.dart';
import '../widgets/message_tile.dart';
import '../widgets/publish_tab.dart';
import '../widgets/status_chip.dart';
import '../widgets/subscriptions_sheet.dart';
import '../widgets/topic_tree_view.dart';

/// Live view of a connected broker: messages, topic tree and publishing.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(_onTabChanged);
  final _search = TextEditingController();
  late final ConnectionController _connection;

  @override
  void initState() {
    super.initState();
    _connection = context.read<ConnectionController>()
      ..addListener(_onConnection);
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnection);
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!_tabs.indexIsChanging) setState(() {});
  }

  /// Surfaces non-fatal broker notices (e.g. refused subscription).
  void _onConnection() {
    final notice = _connection.takeNotice();
    if (notice == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  Future<void> _disconnectAndLeave() async {
    final navigator = Navigator.of(context);
    await _connection.disconnect();
    if (navigator.mounted && navigator.canPop()) navigator.pop();
  }

  Future<void> _reconnect() async {
    final failure = await _connection.reconnect();
    if (failure != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionController>();
    final messages = context.watch<MessagesController>();
    final settings = context.watch<SettingsController>();
    final profile = connection.profile;
    final showSearch = _tabs.index != 2;

    return PopScope(
      // Leaving the viewer always ends the session.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _connection.disconnect();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile?.displayName ?? 'MQTT Viewer',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (profile != null)
                Text(
                  '${profile.host}:${profile.port}'
                  '${profile.useTls ? '  ·  TLS' : ''}'
                  '${profile.useWebSocket ? '  ·  WebSocket' : ''}',
                  style: context.nms.mono.copyWith(
                    fontSize: 11,
                    color: context.nms.p.muted,
                  ),
                ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: messages.paused ? 'Resume' : 'Pause',
              icon: Icon(messages.paused ? Icons.play_arrow : Icons.pause),
              onPressed: messages.paused ? messages.resume : messages.pause,
            ),
            IconButton(
              tooltip: 'Clear messages',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: messages.clear,
            ),
            IconButton(
              tooltip: 'Subscriptions',
              icon: const Icon(Icons.rss_feed),
              onPressed: () => showSubscriptionsSheet(context),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) {
                switch (value) {
                  case 'theme':
                    settings.cycleThemeMode();
                  case 'disconnect':
                    _disconnectAndLeave();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'theme',
                  child: ListTile(
                    leading: const Icon(Icons.brightness_6_outlined),
                    title: Text('Theme: ${settings.themeMode.name}'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'disconnect',
                  child: ListTile(
                    leading: Icon(Icons.link_off),
                    title: Text('Disconnect'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
          bottom: TabBar(
            controller: _tabs,
            tabs: const [
              Tab(icon: Icon(Icons.list_alt), text: 'Messages'),
              Tab(icon: Icon(Icons.account_tree_outlined), text: 'Topics'),
              Tab(icon: Icon(Icons.send_outlined), text: 'Publish'),
            ],
          ),
        ),
        body: PageBody(
          child: Column(
            children: [
              _StatusStrip(onReconnect: _reconnect),
              if (showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: TextField(
                    controller: _search,
                    onChanged: messages.setQuery,
                    decoration: InputDecoration(
                      hintText: 'Filter by topic or payload',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear filter',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _search.clear();
                                messages.setQuery('');
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: const [
                    _MessagesTab(),
                    TopicTreeView(),
                    PublishTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.onReconnect});

  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final theme = Theme.of(context);
    final status = context.select<ConnectionController, LinkStatus>(
      (c) => c.status,
    );
    final connecting = context.select<ConnectionController, bool>(
      (c) => c.isConnecting,
    );
    final subs = context.select<ConnectionController, int>(
      (c) => c.subscriptions.length,
    );
    final messages = context.watch<MessagesController>();

    return Container(
      color: nms.p.panel,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NmsSpace.grid + 2,
              NmsSpace.grid,
              NmsSpace.grid + 2,
              0,
            ),
            child: Row(
              children: [
                StatusChip(status),
                const SizedBox(width: NmsSpace.grid),
                if (messages.paused)
                  NmsBadge(
                    'paused · ${messages.heldCount} waiting',
                    color: nms.p.warn,
                  ),
                const Spacer(),
                if (status == LinkStatus.disconnected)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: connecting ? null : onReconnect,
                    child: const Text('Reconnect'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(NmsSpace.grid + 2),
            child: Row(
              children: [
                Expanded(
                  child: StatCard(
                    label: 'Received',
                    value: formatCount(messages.totalReceived),
                  ),
                ),
                const SizedBox(width: NmsSpace.grid),
                Expanded(
                  child: StatCard(
                    label: 'Topics',
                    value: formatCount(messages.tree.topicCount),
                  ),
                ),
                const SizedBox(width: NmsSpace.grid),
                Expanded(
                  child: StatCard(
                    label: 'Subscribed',
                    value: '$subs',
                    color: subs == 0 ? nms.p.unknown : null,
                  ),
                ),
              ],
            ),
          ),
          if (status == LinkStatus.reconnecting)
            LinearProgressIndicator(
              minHeight: 2,
              color: nms.p.warn,
              backgroundColor: theme.colorScheme.surface,
            ),
          const Divider(),
        ],
      ),
    );
  }
}

class _MessagesTab extends StatelessWidget {
  const _MessagesTab();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MessagesController>();
    final theme = Theme.of(context);
    final items = controller.messages;

    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            controller.isFiltering
                ? 'No messages match your filter.'
                : controller.paused
                ? 'Paused.'
                : 'Waiting for messages…',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NmsSpace.stack,
            8,
            NmsSpace.stack,
            0,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              controller.isFiltering
                  ? '${items.length} of ${controller.logSize} match'
                  : 'Showing the latest ${controller.logSize} '
                        '(max ${controller.maxMessages})',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              NmsSpace.grid + 2,
              NmsSpace.tag,
              NmsSpace.grid + 2,
              NmsSpace.grid,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final message = items[i];
              return MessageTile(
                // Messages are immutable and unique per arrival.
                key: ObjectKey(message),
                message: message,
                onTap: () => showMessageDetails(context, message),
              );
            },
          ),
        ),
      ],
    );
  }
}
