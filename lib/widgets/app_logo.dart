import 'package:flutter/material.dart';

import '../theme/nms_theme.dart';
import 'nms_widgets.dart';

/// The app mark (also the launcher icon): a broker hub with three clients.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MQTT Viewer logo',
      image: true,
      child: Image.asset(
        'assets/logo/logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// Header banner for the first screen: logo, title and one-line description.
class AppBanner extends StatelessWidget {
  const AppBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.nms.p;
    return NmsCard(
      padding: const EdgeInsets.all(NmsSpace.inner + 2),
      child: Row(
        children: [
          const AppLogo(size: 56),
          const SizedBox(width: NmsSpace.inner + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Live MQTT monitoring',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Connect to a broker, watch messages and topics as they '
                  'arrive, and publish.',
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
