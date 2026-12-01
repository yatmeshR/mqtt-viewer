import 'package:flutter/material.dart';

import '../theme/nms_theme.dart';

/// A payload viewer: monospace text on a panel-2 background that never wraps.
/// Long lines scroll horizontally and tall content scrolls vertically, each
/// with its own scrollbar, up to [maxHeight].
class CodeBlock extends StatefulWidget {
  const CodeBlock({
    super.key,
    required this.text,
    this.style,
    this.maxHeight = 140,
    this.selectable = false,
  });

  final String text;
  final TextStyle? style;

  /// The block grows with its content up to this height, then scrolls.
  final double maxHeight;

  /// Allow selecting text (used in the detail sheet).
  final bool selectable;

  @override
  State<CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<CodeBlock> {
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final style = widget.style ?? nms.mono;
    final content = widget.selectable
        ? SelectableText(widget.text, style: style)
        : Text(widget.text, style: style, softWrap: false);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: nms.p.panel2,
        borderRadius: BorderRadius.circular(NmsRadius.control),
        border: Border.all(color: nms.p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: LayoutBuilder(
          builder: (context, box) {
            // Both scrollbars sit on the visible edges of the box (not on the
            // far end of the content), each listening only to its own axis.
            return Scrollbar(
              controller: _vertical,
              thumbVisibility: true,
              notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
              child: Scrollbar(
                controller: _horizontal,
                thumbVisibility: true,
                notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
                child: SingleChildScrollView(
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: SingleChildScrollView(
                      controller: _vertical,
                      child: Padding(
                        // Extra right/bottom room so the scrollbars do not
                        // sit on top of the text.
                        padding: const EdgeInsets.fromLTRB(
                          NmsSpace.grid,
                          8,
                          NmsSpace.page,
                          NmsSpace.page - 8,
                        ),
                        child: content,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
