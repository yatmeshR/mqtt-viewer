import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final _timeWithMillis = DateFormat('HH:mm:ss.SSS');
final _time = DateFormat('HH:mm:ss');

String formatTimeMillis(DateTime t) => _timeWithMillis.format(t);
String formatTime(DateTime t) => _time.format(t);

/// Compact number formatting for chart axes and stats.
String formatNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e9) return v.toStringAsFixed(0);
  final abs = v.abs();
  if (abs != 0 && (abs < 0.001 || abs >= 1e7)) {
    return v.toStringAsExponential(2);
  }
  return NumberFormat('#,##0.###').format(v);
}

/// 1234567 -> 1,234,567
String formatCount(int n) => NumberFormat.decimalPattern().format(n);

Future<void> copyToClipboard(
  BuildContext context,
  String text, {
  String what = 'Payload',
}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('$what copied'),
        duration: const Duration(seconds: 2),
      ),
    );
}
