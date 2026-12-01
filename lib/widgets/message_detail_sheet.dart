import 'package:flutter/material.dart';

import '../models/mqtt_message.dart';
import '../models/payload.dart';
import '../theme/nms_theme.dart';
import 'format.dart';
import 'live_chart_sheet.dart';
import 'nms_widgets.dart';

/// Bottom sheet with the full payload: formatted (pretty JSON / text) or hex.
Future<void> showMessageDetails(BuildContext context, MqttMessageRecord m) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (_) => _MessageDetails(message: m),
  );
}

class _MessageDetails extends StatefulWidget {
  const _MessageDetails({required this.message});

  final MqttMessageRecord message;

  @override
  State<_MessageDetails> createState() => _MessageDetailsState();
}

class _MessageDetailsState extends State<_MessageDetails> {
  late bool _showHex = widget.message.payload.isBinary;

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final payload = m.payload;
    final body = _showHex ? payload.hex(maxBytes: 64 * 1024) : payload.pretty;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          SelectableText(
            m.topic.isEmpty ? '(empty topic)' : m.topic,
            style: context.nms.mono.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: NmsSpace.tag + 2),
          Wrap(
            spacing: NmsSpace.tag,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formatTimeMillis(m.timestamp),
                style: context.nms.mono.copyWith(
                  fontSize: 11.5,
                  color: context.nms.p.muted,
                ),
              ),
              NmsBadge('QoS ${m.qos}'),
              if (m.retained) NmsBadge('retained', color: context.nms.p.warn),
              NmsBadge('${payload.bytes.length} bytes'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(
                      payload.kind == PayloadKind.json ? 'JSON' : 'Text',
                    ),
                    enabled: !payload.isBinary,
                  ),
                  const ButtonSegment(value: true, label: Text('Hex')),
                ],
                selected: {_showHex},
                onSelectionChanged: (s) => setState(() => _showHex = s.first),
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy payload'),
                onPressed: () => copyToClipboard(context, payload.copyText),
              ),
              if (payload.kind == PayloadKind.json)
                OutlinedButton.icon(
                  icon: const Icon(Icons.data_object, size: 18),
                  label: const Text('Copy formatted'),
                  onPressed: () => copyToClipboard(
                    context,
                    payload.pretty,
                    what: 'Formatted JSON',
                  ),
                ),
              if (payload.isNumeric)
                OutlinedButton.icon(
                  icon: const Icon(Icons.show_chart, size: 18),
                  label: const Text('Chart'),
                  onPressed: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    showLiveChart(navigator.context, m.topic);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(NmsSpace.inner),
            decoration: BoxDecoration(
              color: context.nms.p.panel2,
              borderRadius: BorderRadius.circular(NmsRadius.control),
              border: Border.all(color: context.nms.p.border),
            ),
            child: SelectableText(body, style: context.nms.mono),
          ),
        ],
      ),
    );
  }
}
