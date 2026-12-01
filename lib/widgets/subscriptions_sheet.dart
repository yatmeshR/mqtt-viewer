import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/topic_utils.dart';
import '../providers/connection_controller.dart';
import '../theme/nms_theme.dart';

/// Add and remove topic subscriptions while connected.
Future<void> showSubscriptionsSheet(BuildContext context) {
  final connection = context.read<ConnectionController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => ChangeNotifierProvider<ConnectionController>.value(
      value: connection,
      child: const _SubscriptionsSheet(),
    ),
  );
}

class _SubscriptionsSheet extends StatefulWidget {
  const _SubscriptionsSheet();

  @override
  State<_SubscriptionsSheet> createState() => _SubscriptionsSheetState();
}

class _SubscriptionsSheetState extends State<_SubscriptionsSheet> {
  final _controller = TextEditingController();
  int _qos = 0;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final topic = _controller.text.trim();
    final invalid = validateTopicFilter(topic);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final failure = context.read<ConnectionController>().subscribe(topic, _qos);
    setState(() {
      _error = failure;
      if (failure == null) _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connection = context.watch<ConnectionController>();
    final subs = connection.subscriptions;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Subscriptions', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Changes apply to this session only. Wildcards: + (one level) '
            'and # (everything below).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    labelText: 'Topic filter',
                    hintText: 'sensors/+/temperature',
                    errorText: _error,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: _qos,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('QoS 0')),
                  DropdownMenuItem(value: 1, child: Text('QoS 1')),
                  DropdownMenuItem(value: 2, child: Text('QoS 2')),
                ],
                onChanged: (v) => setState(() => _qos = v ?? 0),
              ),
              IconButton.filled(
                tooltip: 'Subscribe',
                icon: const Icon(Icons.add),
                onPressed: _add,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (subs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Not subscribed to anything.'),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final s in subs)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.topic,
                        style: context.nms.mono.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text('QoS ${s.qos}'),
                      trailing: IconButton(
                        tooltip: 'Unsubscribe from ${s.topic}',
                        icon: const Icon(Icons.close),
                        onPressed: () => connection.unsubscribe(s.topic),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
