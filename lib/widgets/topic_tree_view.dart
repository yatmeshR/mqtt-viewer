import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/topic_tree.dart';
import '../providers/messages_controller.dart';
import '../theme/nms_theme.dart';
import 'format.dart';
import 'live_chart_sheet.dart';
import 'message_detail_sheet.dart';
import 'nms_widgets.dart';

/// The topic hierarchy with the latest value of every topic, updating live.
/// Branches look like the spec's "group headers" (panel-2); leaves are plain.
class TopicTreeView extends StatelessWidget {
  const TopicTreeView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MessagesController>();
    final rows = controller.topicRows;
    final theme = Theme.of(context);
    final p = context.nms.p;

    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            controller.isFiltering
                ? 'No topics match your search.'
                : 'No topics yet. Waiting for messages…',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NmsSpace.stack,
            2,
            NmsSpace.grid,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${formatCount(controller.tree.topicCount)} topics'
                  '${controller.tree.truncated ? ' · limit reached, new topics ignored' : ''}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: controller.expandAll,
                child: const Text('Expand all'),
              ),
              TextButton(
                onPressed: controller.collapseAll,
                child: const Text('Collapse all'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NmsSpace.grid + 2,
              0,
              NmsSpace.grid + 2,
              NmsSpace.grid + 2,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.panel,
                borderRadius: BorderRadius.circular(NmsRadius.card),
                border: Border.all(color: p.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(NmsRadius.card - 1),
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => _TopicRowTile(row: rows[i]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TopicRowTile extends StatelessWidget {
  const _TopicRowTile({required this.row});

  final TopicRow row;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final p = nms.p;
    final theme = Theme.of(context);
    final controller = context.read<MessagesController>();
    final node = row.node;
    final latest = node.latest;

    void openValue() {
      if (latest == null) {
        controller.toggleExpanded(node.path);
      } else if (node.isNumeric) {
        showLiveChart(context, node.path);
      } else {
        showMessageDetails(context, latest);
      }
    }

    return Material(
      color: node.hasChildren ? p.panel2 : p.panel,
      child: InkWell(
        onTap: openValue,
        hoverColor: tint(p.accent, 0.06),
        child: Padding(
          padding: EdgeInsets.only(left: 6.0 + row.depth * 16, right: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                SizedBox(
                  width: 30,
                  child: node.hasChildren
                      ? IconButton(
                          tooltip: row.expanded ? 'Collapse' : 'Expand',
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            row.expanded
                                ? Icons.expand_more
                                : Icons.chevron_right,
                            size: 20,
                            color: p.muted,
                          ),
                          onPressed: () => controller.toggleExpanded(node.path),
                        )
                      : null,
                ),
                Flexible(
                  flex: 3,
                  child: Text(
                    node.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: node.hasChildren
                        ? theme.textTheme.titleSmall
                        : nms.mono.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                  ),
                ),
                if (node.hasChildren && !row.expanded) ...[
                  const SizedBox(width: NmsSpace.tag + 2),
                  NmsBadge('${node.subtreeTopicCount}', mono: true),
                ],
                const SizedBox(width: NmsSpace.grid),
                if (latest != null) ...[
                  Flexible(
                    flex: 4,
                    child: Text(
                      latest.payload.preview(maxChars: 80),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: nms.mono.copyWith(
                        fontSize: 12.5,
                        color: node.isNumeric ? p.accent : p.text,
                        fontWeight: node.isNumeric
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: NmsSpace.tag),
                  SizedBox(
                    width: 16,
                    child: node.isNumeric
                        ? Icon(Icons.show_chart, size: 16, color: p.accent)
                        : null,
                  ),
                  Text(
                    formatTime(latest.timestamp),
                    style: nms.mono.copyWith(fontSize: 10.5, color: p.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
