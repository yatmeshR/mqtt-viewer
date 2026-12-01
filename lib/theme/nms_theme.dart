import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from "ELCITA NMS Design System v1".
///
/// The light palette is taken verbatim from the spec. The spec defines no
/// dark mode, so [NmsPalette.dark] is a derived inversion that keeps the same
/// structure (canvas / panel / panel-2 / hairline) and status hues.
class NmsPalette {
  const NmsPalette({
    required this.brightness,
    required this.canvas,
    required this.panel,
    required this.panel2,
    required this.border,
    required this.muted,
    required this.text,
    required this.btnBg,
    required this.btnHover,
    required this.onBtn,
    required this.up,
    required this.down,
    required this.warn,
    required this.unknown,
    required this.accent,
    required this.core,
    required this.orange,
    required this.nativeVlan,
  });

  final Brightness brightness;
  final Color canvas, panel, panel2, border, muted, text;
  final Color btnBg, btnHover, onBtn;
  final Color up, down, warn, unknown, accent, core, orange, nativeVlan;

  static const light = NmsPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFF5F5F7),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFF1F5F9),
    border: Color(0xFFE5E5E5),
    muted: Color(0xFF666666),
    text: Color(0xFF171717),
    btnBg: Color(0xFF171717),
    btnHover: Color(0xFF262626),
    onBtn: Color(0xFFFFFFFF),
    up: Color(0xFF16A34A),
    down: Color(0xFFE11D48),
    warn: Color(0xFFF59E0B),
    unknown: Color(0xFFA3A3A3),
    accent: Color(0xFF0284C7),
    core: Color(0xFF765ABE),
    orange: Color(0xFFEA580C),
    nativeVlan: Color(0xFF7C3AED),
  );

  static const dark = NmsPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0E0F11),
    panel: Color(0xFF17181A),
    panel2: Color(0xFF212327),
    border: Color(0xFF2D2F33),
    muted: Color(0xFFA1A1AA),
    text: Color(0xFFF2F2F3),
    btnBg: Color(0xFFF2F2F3),
    btnHover: Color(0xFFD4D4D8),
    onBtn: Color(0xFF171717),
    up: Color(0xFF22C55E),
    down: Color(0xFFFB7185),
    warn: Color(0xFFFBBF24),
    unknown: Color(0xFF8A8A92),
    accent: Color(0xFF38BDF8),
    core: Color(0xFF9B87E0),
    orange: Color(0xFFFB923C),
    nativeVlan: Color(0xFFA78BFA),
  );
}

/// Radii from the spec: 6 control, 8 chip, 10 card, 12 modal, 999 pill.
abstract final class NmsRadius {
  static const control = 6.0;
  static const chip = 8.0;
  static const card = 10.0;
  static const modal = 12.0;
  static const pill = 999.0;
}

/// Spacing scale (px): 2, 6, 10, 14, 16, 24.
abstract final class NmsSpace {
  static const nav = 2.0;
  static const tag = 6.0;
  static const grid = 10.0;
  static const inner = 14.0;
  static const stack = 16.0;
  static const page = 24.0;
}

/// Tint = status colour at low alpha (spec: 5-14%).
Color tint(Color c, [double alpha = 0.10]) => c.withValues(alpha: alpha);

/// Theme extension carrying the palette and the mono / overline styles so
/// widgets can say `context.nms`.
@immutable
class NmsTheme extends ThemeExtension<NmsTheme> {
  const NmsTheme({required this.p, required this.mono, required this.overline});

  final NmsPalette p;

  /// JetBrains Mono: switch names, IPs, ports, numbers, payloads.
  final TextStyle mono;

  /// 11 / 600 / caps / 0.5px, muted.
  final TextStyle overline;

  @override
  NmsTheme copyWith({NmsPalette? p, TextStyle? mono, TextStyle? overline}) =>
      NmsTheme(
        p: p ?? this.p,
        mono: mono ?? this.mono,
        overline: overline ?? this.overline,
      );

  @override
  NmsTheme lerp(ThemeExtension<NmsTheme>? other, double t) =>
      other is NmsTheme && t >= 0.5 ? other : this;
}

extension NmsContext on BuildContext {
  NmsTheme get nms => Theme.of(this).extension<NmsTheme>()!;
}

abstract final class NmsThemeData {
  static ThemeData light({bool webFonts = true}) =>
      _build(NmsPalette.light, webFonts);
  static ThemeData dark({bool webFonts = true}) =>
      _build(NmsPalette.dark, webFonts);

  static ThemeData _build(NmsPalette p, bool webFonts) {
    final base = ThemeData(brightness: p.brightness, useMaterial3: true);

    TextStyle ubuntu(double size, FontWeight w, {double ls = 0, Color? color}) {
      final s = TextStyle(
        fontSize: size,
        fontWeight: w,
        letterSpacing: ls * size,
        color: color ?? p.text,
        height: 1.35,
      );
      return webFonts ? GoogleFonts.ubuntu(textStyle: s) : s;
    }

    final mono =
        (webFonts
                ? GoogleFonts.jetBrainsMono(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    color: p.text,
                  )
                : TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: const [
                      'Consolas',
                      'Menlo',
                      'Courier New',
                    ],
                    fontSize: 12.5,
                    color: p.text,
                  ))
            .copyWith(height: 1.4);

    final text = base.textTheme.copyWith(
      // Login / brand titles
      titleLarge: ubuntu(17, FontWeight.w700, ls: -0.02),
      // Banner / section headings
      titleMedium: ubuntu(15, FontWeight.w700, ls: -0.01),
      titleSmall: ubuntu(14, FontWeight.w700),
      bodyLarge: ubuntu(14, FontWeight.w400),
      bodyMedium: ubuntu(14, FontWeight.w400),
      bodySmall: ubuntu(12, FontWeight.w400, color: p.muted),
      labelLarge: ubuntu(13, FontWeight.w500),
      labelMedium: ubuntu(12, FontWeight.w400, color: p.muted),
      labelSmall: ubuntu(11, FontWeight.w600, ls: 0.045, color: p.muted),
      headlineMedium: mono.copyWith(fontSize: 26, fontWeight: FontWeight.w700),
    );

    final overline = ubuntu(11, FontWeight.w600, ls: 0.045, color: p.muted);

    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.btnBg,
      onPrimary: p.onBtn,
      secondary: p.accent,
      onSecondary: Colors.white,
      tertiary: p.warn,
      error: p.down,
      onError: Colors.white,
      surface: p.panel,
      onSurface: p.text,
      onSurfaceVariant: p.muted,
      surfaceContainerHighest: p.panel2,
      surfaceContainerHigh: p.panel2,
      surfaceContainer: p.panel2,
      outline: p.border,
      outlineVariant: p.border,
      errorContainer: tint(p.down, 0.10),
      onErrorContainer: p.text,
      primaryContainer: p.panel2,
      onPrimaryContainer: p.text,
      inverseSurface: const Color(0xFF171717),
      onInverseSurface: Colors.white,
    );

    final border = BorderSide(color: p.border);
    OutlineInputBorder outline(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(NmsRadius.control),
      borderSide: BorderSide(color: c, width: w),
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: p.canvas,
      canvasColor: p.panel,
      textTheme: text,
      primaryTextTheme: text,
      extensions: [NmsTheme(p: p, mono: mono, overline: overline)],
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: p.text, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: p.panel,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleLarge,
        shape: Border(bottom: border),
        iconTheme: IconThemeData(color: p.text, size: 22),
      ),
      cardTheme: CardThemeData(
        color: p.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmsRadius.card),
          side: border,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.panel,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: outline(p.border),
        enabledBorder: outline(p.border),
        disabledBorder: outline(p.border),
        focusedBorder: outline(p.accent, 1.5),
        errorBorder: outline(p.down),
        focusedErrorBorder: outline(p.down, 1.5),
        labelStyle: text.bodySmall,
        floatingLabelStyle: text.bodySmall?.copyWith(color: p.muted),
        hintStyle: text.bodyMedium?.copyWith(color: p.unknown),
        helperStyle: text.bodySmall,
        errorStyle: text.bodySmall?.copyWith(color: p.down),
        prefixIconColor: p.muted,
        suffixIconColor: p.muted,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll(0),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          ),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NmsRadius.control),
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((s) {
            if (s.contains(WidgetState.disabled)) return p.panel2;
            if (s.contains(WidgetState.hovered) ||
                s.contains(WidgetState.pressed)) {
              return p.btnHover;
            }
            return p.btnBg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? p.unknown : p.onBtn,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll(0),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          ),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NmsRadius.control),
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.hovered) ? p.panel2 : p.panel,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? p.unknown : p.text,
          ),
          side: WidgetStatePropertyAll(border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          foregroundColor: WidgetStatePropertyAll(p.accent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NmsRadius.control),
            ),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(p.text),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NmsRadius.control),
            ),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onBtn : p.panel,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.btnBg : p.unknown,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.text,
        unselectedLabelColor: p.muted,
        indicatorColor: p.btnBg,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelStyle: text.labelLarge?.copyWith(fontSize: 13.5),
        unselectedLabelStyle: text.labelLarge?.copyWith(fontSize: 13.5),
        overlayColor: WidgetStatePropertyAll(p.panel2),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NmsRadius.control),
            ),
          ),
          side: WidgetStatePropertyAll(border),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.btnBg : p.panel,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.onBtn : p.text,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.panel,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.panel,
        dragHandleColor: p.border,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(NmsRadius.modal),
          ),
          side: border,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmsRadius.modal),
          side: border,
        ),
        titleTextStyle: text.titleMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmsRadius.chip),
          side: border,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF171717),
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NmsRadius.control),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.muted,
        titleTextStyle: text.bodyMedium,
        subtitleTextStyle: text.bodySmall,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: p.panel2,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accent,
        selectionColor: tint(p.accent, 0.25),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xFF171717),
          borderRadius: BorderRadius.circular(NmsRadius.control),
        ),
        textStyle: text.bodySmall?.copyWith(color: Colors.white),
      ),
    );
  }
}
