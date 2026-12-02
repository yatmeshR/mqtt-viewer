import 'package:flutter/material.dart';

import '../providers/sessions_controller.dart';
import '../theme/nms_theme.dart';
import 'status_chip.dart';

/// Switcher for the open connections: one chip per session (status dot, name,
/// close button) and a "+" button to add another connection.
class SessionBar extends StatelessWidget {
  const SessionBar({super.key, required this.sessions, required this.onAdd});

  final SessionsController sessions;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.nms.p;
    final active = sessions.active;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: p.panel,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: NmsSpace.grid,
                vertical: 7,
              ),
              children: [
                for (final s in sessions.sessions)
                  Padding(
                    padding: const EdgeInsets.only(right: NmsSpace.tag),
                    child: _SessionChip(
                      session: s,
                      selected: s.id == active?.id,
                      onTap: () => sessions.select(s.id),
                      onClose: () => sessions.close(s.id),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: sessions.isFull
                ? 'Up to ${sessions.maxSessions} connections'
                : 'Add connection',
            icon: const Icon(Icons.add),
            onPressed: sessions.isFull ? null : onAdd,
          ),
        ],
      ),
    );
  }
}

class _SessionChip extends StatelessWidget {
  const _SessionChip({
    required this.session,
    required this.selected,
    required this.onTap,
    required this.onClose,
  });

  final MqttSession session;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final status = session.connection.status;
    final dot = statusColor(status, nms.p);
    return Semantics(
      selected: selected,
      label: '${session.name}, ${status.label}',
      child: Material(
        color: selected ? tint(nms.p.accent, 0.08) : nms.p.canvas,
        borderRadius: BorderRadius.circular(NmsRadius.pill),
        child: InkWell(
          borderRadius: BorderRadius.circular(NmsRadius.pill),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.only(left: 10, right: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NmsRadius.pill),
              border: Border.all(
                color: selected ? nms.p.accent : nms.p.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: NmsSpace.tag),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    session.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nms.mono.copyWith(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Disconnect ${session.name}',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.close, size: 15, color: nms.p.muted),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
