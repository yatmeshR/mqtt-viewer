import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/link_status.dart';
import '../models/topic_utils.dart';
import '../providers/connection_controller.dart';
import '../theme/nms_theme.dart';
import 'nms_widgets.dart';

/// Publish a message: topic, payload, QoS, retain.
class PublishTab extends StatefulWidget {
  const PublishTab({super.key});

  @override
  State<PublishTab> createState() => _PublishTabState();
}

class _PublishTabState extends State<PublishTab>
    with AutomaticKeepAliveClientMixin {
  final _formKey = GlobalKey<FormState>();
  final _topic = TextEditingController();
  final _payload = TextEditingController();
  int _qos = 0;
  bool _retain = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _topic.dispose();
    _payload.dispose();
    super.dispose();
  }

  void _send() {
    if (!_formKey.currentState!.validate()) return;
    final topic = _topic.text.trim();
    final error = context.read<ConnectionController>().publish(
      topic,
      _payload.text,
      qos: _qos,
      retain: _retain,
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error ?? 'Published to $topic'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final connected = context.select<ConnectionController, bool>(
      (c) => c.status == LinkStatus.connected,
    );

    return PageBody(
      maxWidth: 640,
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(NmsSpace.stack),
          children: [
            NmsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Overline('Message'),
                  const SizedBox(height: NmsSpace.grid),
                  TextFormField(
                    controller: _topic,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: context.nms.mono,
                    decoration: const InputDecoration(
                      labelText: 'Topic',
                      hintText: 'home/livingroom/light',
                    ),
                    validator: (v) => validatePublishTopic((v ?? '').trim()),
                  ),
                  const SizedBox(height: NmsSpace.inner),
                  TextFormField(
                    controller: _payload,
                    minLines: 5,
                    maxLines: 12,
                    style: context.nms.mono,
                    keyboardType: TextInputType.multiline,
                    decoration: const InputDecoration(
                      labelText: 'Payload (UTF-8 text)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: NmsSpace.page),
                  const Overline('Delivery'),
                  const SizedBox(height: NmsSpace.grid),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('QoS 0')),
                      ButtonSegment(value: 1, label: Text('QoS 1')),
                      ButtonSegment(value: 2, label: Text('QoS 2')),
                    ],
                    selected: {_qos},
                    onSelectionChanged: (s) => setState(() => _qos = s.first),
                  ),
                  const SizedBox(height: NmsSpace.tag),
                  Text(
                    const [
                      'At most once: fire and forget.',
                      'At least once: may arrive twice.',
                      'Exactly once: slowest, no duplicates.',
                    ][_qos],
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Retain'),
                    subtitle: const Text(
                      'The broker keeps this message and delivers it to '
                      'future subscribers.',
                    ),
                    value: _retain,
                    onChanged: (v) => setState(() => _retain = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: NmsSpace.stack),
            FilledButton.icon(
              icon: const Icon(Icons.send, size: 18),
              label: Text(connected ? 'Send' : 'Not connected'),
              onPressed: connected ? _send : null,
            ),
          ],
        ),
      ),
    );
  }
}
