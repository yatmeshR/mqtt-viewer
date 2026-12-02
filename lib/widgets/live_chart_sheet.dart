import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/topic_tree.dart';
import '../providers/messages_controller.dart';
import '../theme/nms_theme.dart';
import 'format.dart';
import 'message_detail_sheet.dart';

/// Opens a small live line chart for a numeric topic. The chart updates as new
/// values arrive.
Future<void> showLiveChart(BuildContext context, String topic) =>
    openLiveChart(context, context.read<MessagesController>(), topic);

/// Same, with the session's [messages] passed explicitly. The sheet lives in
/// its own route subtree, so it cannot look the controller up from the screen.
Future<void> openLiveChart(
  BuildContext context,
  MessagesController messages,
  String topic,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (_) => ChangeNotifierProvider<MessagesController>.value(
      value: messages,
      child: LiveChartSheet(topic: topic),
    ),
  );
}

class LiveChartSheet extends StatelessWidget {
  const LiveChartSheet({super.key, required this.topic});

  final String topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = context.watch<MessagesController>();
    final node = controller.tree.find(topic);
    final points = node?.series ?? const <SeriesPoint>[];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              topic,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.nms.mono.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            if (points.isEmpty)
              Text(
                'This topic has no numeric values to chart.',
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatNumber(points.last.value),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: context.nms.p.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'at ${formatTime(points.last.time)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _Stats(points),
              const SizedBox(height: 16),
              SizedBox(height: 220, child: LiveLineChart(points: points)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  paused(controller),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (node?.latest != null)
                  TextButton.icon(
                    icon: const Icon(Icons.notes, size: 18),
                    label: const Text('Details'),
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      final message = node!.latest!;
                      navigator.pop();
                      openMessageDetails(
                        navigator.context,
                        controller,
                        message,
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String paused(MessagesController c) => c.paused
      ? 'Paused: chart is frozen'
      : 'Last ${c.tree.maxSeriesPoints} values';
}

class _Stats extends StatelessWidget {
  const _Stats(this.points);

  final List<SeriesPoint> points;

  @override
  Widget build(BuildContext context) {
    var min = points.first.value;
    var max = min;
    var sum = 0.0;
    for (final p in points) {
      min = math.min(min, p.value);
      max = math.max(max, p.value);
      sum += p.value;
    }
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Text(
      'min ${formatNumber(min)}   max ${formatNumber(max)}   '
      'avg ${formatNumber(sum / points.length)}   n=${points.length}',
      style: style,
    );
  }
}

/// A plain line chart of [points] against time.
class LiveLineChart extends StatelessWidget {
  const LiveLineChart({super.key, required this.points});

  final List<SeriesPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return Center(
        child: Text(
          'Waiting for more values…',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final accent = context.nms.p.accent;
    final t0 = points.first.time.millisecondsSinceEpoch;
    final spots = [
      for (final p in points)
        FlSpot((p.time.millisecondsSinceEpoch - t0) / 1000.0, p.value),
    ];
    final maxX = math.max(spots.last.x, 1.0);

    var minY = points.first.value;
    var maxY = minY;
    for (final p in points) {
      minY = math.min(minY, p.value);
      maxY = math.max(maxY, p.value);
    }
    final pad = maxY == minY
        ? math.max(1.0, minY.abs() * 0.1)
        : (maxY - minY) * 0.12;
    minY -= pad;
    maxY += pad;

    final labelStyle = TextStyle(
      fontSize: 10.5,
      color: scheme.onSurfaceVariant,
    );

    return LineChart(
      duration: Duration.zero, // live data: animating every update is jittery
      LineChartData(
        minX: 0,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            strokeWidth: 0.8,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(formatNumber(value), style: labelStyle),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: maxX / 3,
              getTitlesWidget: (value, meta) {
                if (value == meta.max && value != maxX) {
                  return const SizedBox.shrink();
                }
                final time = DateTime.fromMillisecondsSinceEpoch(
                  t0 + (value * 1000).round(),
                );
                return SideTitleWidget(
                  meta: meta,
                  child: Text(formatTime(time), style: labelStyle),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  formatNumber(s.y),
                  TextStyle(
                    color: scheme.onInverseSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            barWidth: 2,
            color: accent,
            dotData: FlDotData(show: spots.length <= 40),
            belowBarData: BarAreaData(show: true, color: tint(accent, 0.10)),
          ),
        ],
      ),
    );
  }
}
