import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_viewer/theme/nms_theme.dart';
import 'package:mqtt_viewer/widgets/code_block.dart';

void main() {
  Widget host(Widget child) => MaterialApp(
    theme: NmsThemeData.light(webFonts: false),
    home: Scaffold(
      body: Center(child: SizedBox(width: 240, child: child)),
    ),
  );

  testWidgets('long lines do not wrap and scroll sideways', (tester) async {
    final longLine = 'x' * 300;
    await tester.pumpWidget(host(CodeBlock(text: longLine)));

    final text = tester.widget<Text>(find.text(longLine));
    expect(text.softWrap, isFalse);

    // Content is far wider than the 240px box: it is clipped, not wrapped.
    final box = tester.getSize(find.byType(CodeBlock));
    final textWidth = tester.getSize(find.text(longLine)).width;
    expect(box.width, 240);
    expect(textWidth, greaterThan(240));

    final horizontal = find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
    );
    final before = tester.getTopLeft(find.text(longLine)).dx;
    await tester.drag(horizontal, const Offset(-120, 0));
    await tester.pump();
    expect(tester.getTopLeft(find.text(longLine)).dx, lessThan(before));
  });

  testWidgets('tall content is capped at maxHeight and scrolls', (
    tester,
  ) async {
    final tall = List.generate(60, (i) => 'line $i').join('\n');
    await tester.pumpWidget(host(CodeBlock(text: tall, maxHeight: 100)));

    // maxHeight is the content area; the box adds its 1px border each side.
    expect(
      tester.getSize(find.byType(CodeBlock)).height,
      lessThanOrEqualTo(102),
    );

    final vertical = find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical,
    );
    final before = tester.getTopLeft(find.text(tall)).dy;
    await tester.drag(vertical, const Offset(0, -80));
    await tester.pump();
    expect(tester.getTopLeft(find.text(tall)).dy, lessThan(before));
  });

  testWidgets('has a scrollbar for each direction', (tester) async {
    await tester.pumpWidget(host(CodeBlock(text: '${'y' * 300}\n' * 40)));
    expect(find.byType(Scrollbar), findsNWidgets(2));
  });
}
