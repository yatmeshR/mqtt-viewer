import 'package:flutter/material.dart';

import '../models/mqtt_message.dart';
import '../models/payload.dart';
import '../theme/nms_theme.dart';
import 'format.dart';
import 'nms_widgets.dart';

/// One message as a card: topic + time, payload in a code block, badges.
class MessageTile extends StatelessWidget {
  const MessageTile({super.key, required this.message, required this.onTap});

  final MqttMessageRecord message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final p = nms.p;
    final payload = message.payload;
    var body = payload.isBinary ? payload.hex(maxBytes: 48) : payload.pretty;
    if (body.length > 600) body = '${body.substring(0, 600)}…';

    return Padding(
      padding: const EdgeInsets.only(bottom: NmsSpace.grid),
      child: Material(
        color: p.panel,
        borderRadius: BorderRadius.circular(NmsRadius.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(NmsRadius.card),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NmsRadius.card),
              border: Border.all(color: p.border),
            ),
            padding: const EdgeInsets.fromLTRB(
              NmsSpace.inner,
              NmsSpace.grid + 2,
              6,
              NmsSpace.grid,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        message.topic.isEmpty ? '(empty topic)' : message.topic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nms.mono.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: NmsSpace.grid),
                    Text(
                      formatTimeMillis(message.timestamp),
                      style: nms.mono.copyWith(fontSize: 11, color: p.muted),
                    ),
                  ],
                ),
                const SizedBox(height: NmsSpace.grid),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: NmsSpace.grid,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: p.panel2,
                    borderRadius: BorderRadius.circular(NmsRadius.control),
                  ),
                  child: Text(
                    body,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: nms.mono.copyWith(
                      fontSize: 12,
                      color: payload.isNumeric ? p.accent : p.text,
                      fontWeight: payload.isNumeric
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(height: NmsSpace.tag),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: NmsSpace.tag,
                        runSpacing: 4,
                        children: [
                          NmsBadge('QoS ${message.qos}'),
                          if (message.retained)
                            NmsBadge('retained', color: p.warn),
                          _kindBadge(payload, p),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy payload',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.copy_rounded, size: 17, color: p.muted),
                      onPressed: () =>
                          copyToClipboard(context, payload.copyText),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _kindBadge(DecodedPayload d, NmsPalette p) => switch (d.kind) {
    PayloadKind.empty => const NmsBadge('empty'),
    PayloadKind.number => NmsBadge('number', color: p.accent),
    PayloadKind.json => NmsBadge('JSON', color: p.core),
    PayloadKind.text => NmsBadge('text · ${d.bytes.length} B'),
    PayloadKind.binary => NmsBadge(
      'hex · ${d.bytes.length} B',
      color: p.orange,
    ),
  };
}
