import 'dart:convert';
import 'dart:typed_data';

/// What a payload turned out to contain.
enum PayloadKind {
  /// Zero bytes (commonly used to clear a retained message).
  empty,

  /// A plain number such as `23.5` or `-4e3`; can be charted.
  number,

  /// A JSON object or array.
  json,

  /// Valid UTF-8 text that is not JSON.
  text,

  /// Anything else; shown as a hex dump.
  binary,
}

final _numberPattern = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

/// A payload together with its detected [kind].
///
/// Classification (`kind`, `text`, `number`) is computed once, up front and
/// cheaply. The formatted [pretty] string and the [hex] dump are built lazily,
/// only for payloads that are actually displayed.
class DecodedPayload {
  DecodedPayload._(this.bytes, this.kind, this.text, this.number);

  final Uint8List bytes;
  final PayloadKind kind;

  /// The UTF-8 text, or `null` for binary payloads.
  final String? text;

  /// The numeric value when [kind] is [PayloadKind.number].
  final double? number;

  bool get isBinary => kind == PayloadKind.binary;
  bool get isNumeric => number != null;

  /// Human readable form: indented JSON, the text itself, or a hex dump.
  late final String pretty = _buildPretty();

  /// A hex dump (offset, 16 bytes per line, ASCII gutter), capped at
  /// [maxBytes] so a huge binary payload cannot freeze the UI.
  String hex({int maxBytes = 4096}) => hexDump(bytes, maxBytes: maxBytes);

  /// What "copy payload" puts on the clipboard: the original text, or a
  /// compact hex string for binary data. Never reformatted.
  String get copyText => text ?? bytesToHex(bytes);

  /// A single-line preview for list rows.
  String preview({int maxChars = 160}) {
    final raw = switch (kind) {
      PayloadKind.empty => '(empty)',
      PayloadKind.binary =>
        '${bytesToHex(bytes.length > 48 ? bytes.sublist(0, 48) : bytes, separator: ' ')}'
            '${bytes.length > 48 ? ' …' : ''}',
      _ => text!,
    };
    final oneLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length > maxChars
        ? '${oneLine.substring(0, maxChars)}…'
        : oneLine;
  }

  String _buildPretty() {
    switch (kind) {
      case PayloadKind.empty:
        return '(empty payload)';
      case PayloadKind.binary:
        return hex();
      case PayloadKind.json:
        try {
          return const JsonEncoder.withIndent('  ').convert(jsonDecode(text!));
        } on FormatException {
          return text!;
        }
      case PayloadKind.number:
      case PayloadKind.text:
        return text!;
    }
  }

  /// Case-insensitive substring search over the text (or hex for binary).
  bool containsIgnoreCase(String lowerCaseQuery) {
    final haystack = text ?? bytesToHex(bytes, separator: ' ');
    return haystack.toLowerCase().contains(lowerCaseQuery);
  }
}

/// Classifies [bytes]. Pure function; never throws.
DecodedPayload decodePayload(Uint8List bytes) {
  if (bytes.isEmpty) {
    return DecodedPayload._(bytes, PayloadKind.empty, '', null);
  }

  final String text;
  try {
    text = utf8.decode(bytes); // throws on invalid UTF-8
  } on FormatException {
    return DecodedPayload._(bytes, PayloadKind.binary, null, null);
  }
  if (_hasBinaryControlChars(text)) {
    return DecodedPayload._(bytes, PayloadKind.binary, null, null);
  }

  final trimmed = text.trim();
  if (_numberPattern.hasMatch(trimmed)) {
    final value = double.tryParse(trimmed);
    if (value != null && value.isFinite) {
      return DecodedPayload._(bytes, PayloadKind.number, text, value);
    }
  }
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    try {
      jsonDecode(trimmed);
      return DecodedPayload._(bytes, PayloadKind.json, text, null);
    } on FormatException {
      // Looks like JSON but isn't: fall through to plain text.
    }
  }
  return DecodedPayload._(bytes, PayloadKind.text, text, null);
}

/// Text containing NUL or other C0 control characters (besides tab, LF, CR)
/// is almost certainly binary data that happens to be valid UTF-8.
bool _hasBinaryControlChars(String text) {
  for (final unit in text.codeUnits) {
    if (unit < 0x20 && unit != 0x09 && unit != 0x0A && unit != 0x0D) {
      return true;
    }
    if (unit == 0x7F) return true;
  }
  return false;
}

/// `[0x48, 0x69]` -> `"4869"` (or `"48 69"` with a [separator]).
String bytesToHex(List<int> bytes, {String separator = ''}) {
  final buffer = StringBuffer();
  for (var i = 0; i < bytes.length; i++) {
    if (i > 0 && separator.isNotEmpty) buffer.write(separator);
    buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// Classic hex dump:
/// `00000000  48 65 6c 6c 6f                                    |Hello|`
String hexDump(List<int> bytes, {int maxBytes = 4096}) {
  final shown = bytes.length > maxBytes ? maxBytes : bytes.length;
  final buffer = StringBuffer();
  for (var offset = 0; offset < shown; offset += 16) {
    final end = offset + 16 < shown ? offset + 16 : shown;
    final chunk = bytes.sublist(offset, end);
    buffer.write(offset.toRadixString(16).padLeft(8, '0'));
    buffer.write('  ');
    for (var i = 0; i < 16; i++) {
      buffer.write(
        i < chunk.length
            ? '${chunk[i].toRadixString(16).padLeft(2, '0')} '
            : '   ',
      );
      if (i == 7) buffer.write(' ');
    }
    buffer.write(' |');
    for (final b in chunk) {
      buffer.writeCharCode(b >= 0x20 && b < 0x7F ? b : 0x2E);
    }
    buffer.write('|');
    if (end < shown) buffer.writeln();
  }
  if (bytes.length > shown) {
    buffer.writeln();
    buffer.write('… ${bytes.length - shown} more bytes not shown');
  }
  return buffer.toString();
}
