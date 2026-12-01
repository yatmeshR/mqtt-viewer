import 'package:flutter/material.dart';

import '../models/link_status.dart';
import '../theme/nms_theme.dart';
import 'nms_widgets.dart';

/// Colour for each link state, from the status palette:
/// connected = up, reconnecting = warn, connecting = accent, disconnected = down.
Color statusColor(LinkStatus status, NmsPalette p) => switch (status) {
  LinkStatus.connected => p.up,
  LinkStatus.reconnecting => p.warn,
  LinkStatus.connecting => p.accent,
  LinkStatus.disconnected => p.down,
};

/// "● Connected" / spinner + "Reconnecting" / "● Disconnected".
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final LinkStatus status;

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: status.label,
      color: statusColor(status, context.nms.p),
      busy:
          status == LinkStatus.reconnecting || status == LinkStatus.connecting,
    );
  }
}
