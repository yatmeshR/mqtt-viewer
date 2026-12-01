import 'package:flutter/material.dart';

import '../theme/nms_theme.dart';

/// "SAVED CONNECTIONS": 11px / 600 / caps / 0.5px, muted.
class Overline extends StatelessWidget {
  const Overline(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: context.nms.overline);
}

/// Small status / info badge: status colour at 10% with solid text.
class NmsBadge extends StatelessWidget {
  const NmsBadge(
    this.label, {
    super.key,
    this.color,
    this.mono = false,
    this.neutral = false,
  });

  final String label;

  /// Status colour; null = neutral chip on the canvas colour.
  final Color? color;
  final bool mono;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final c = color ?? nms.p.muted;
    final base = mono ? nms.mono : Theme.of(context).textTheme.labelLarge!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color == null ? nms.p.canvas : tint(c),
        borderRadius: BorderRadius.circular(NmsRadius.pill),
        border: color == null ? Border.all(color: nms.p.border) : null,
      ),
      child: Text(
        label,
        style: base.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: c,
          height: 1.3,
        ),
      ),
    );
  }
}

/// Status dot + label inside a tinted pill (Up / Down / Unknown pattern).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.busy = false,
  });

  final String label;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Connection status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: tint(color),
          borderRadius: BorderRadius.circular(NmsRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            const SizedBox(width: NmsSpace.tag),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stat card: overline label above a bold mono number.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: nms.p.panel,
        borderRadius: BorderRadius.circular(NmsRadius.card),
        border: Border.all(color: nms.p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Overline(label),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: nms.mono.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: color ?? nms.p.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// White card with the 1px hairline and the spec's card shadow.
class NmsCard extends StatelessWidget {
  const NmsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(NmsSpace.stack),
    this.color,
    this.borderColor,
    this.radius = NmsRadius.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.nms.p;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.panel,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.border),
        boxShadow: p.brightness == Brightness.light
            ? const [
                BoxShadow(
                  color: Color(0x08000000), // 3%
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// Alert banner: tinted background, coloured icon, normal text.
class NmsAlert extends StatelessWidget {
  const NmsAlert({
    super.key,
    required this.color,
    required this.message,
    this.icon = Icons.error_outline,
    this.footer,
  });

  final Color color;
  final String message;
  final IconData icon;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.nms.p;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(NmsSpace.inner),
        decoration: BoxDecoration(
          color: tint(color, 0.08),
          borderRadius: BorderRadius.circular(NmsRadius.card),
          border: Border.all(color: tint(color, 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: NmsSpace.grid),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: p.text),
                  ),
                ),
              ],
            ),
            ?footer,
          ],
        ),
      ),
    );
  }
}

/// Centres content and caps it at the spec's 1200px main width.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 1200});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
