import 'package:flutter/material.dart';

/// Colours from the Version 2 design (Claude Design canvas "Receipts app
/// redesign"). Light and dark follow the phone's setting; the camera is dark
/// in both.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.field,
    required this.chip,
    required this.chipInk,
    required this.reviewBg,
    required this.reviewLine,
    required this.reviewInk,
    required this.good,
    required this.barSoft,
    required this.primaryBtn,
    required this.primaryBtnInk,
  });

  static const accent = Color(0xFF2F5BEA);
  static const cameraBg = Color(0xFF0B0D10);
  static const cameraPanel = Color(0xFF0B0D10);
  static const cameraInk = Color(0xFFF4F5F7);
  static const cameraMuted = Color(0xFF8A909B);
  static const cameraButton = Color(0xFF1E2228);
  static const frame = Color(0xFF5B8CFF);
  static const reviewDot = Color(0xFFFF9F5A);
  static const categoryColors = [
    Color(0xFF2F5BEA),
    Color(0xFFF08A3E),
    Color(0xFF7C9CF5),
    Color(0xFFF7C59F),
    Color(0xFFA9AFB9),
  ];

  final Color bg, card, ink, muted, line, field, chip, chipInk;
  final Color reviewBg, reviewLine, reviewInk, good, barSoft;
  final Color primaryBtn, primaryBtnInk;

  static const light = AppColors(
    bg: Color(0xFFF4F5F7),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF0E1116),
    muted: Color(0xFF5C6370),
    line: Color(0xFFDDE1E7),
    field: Color(0xFFF8F9FA),
    chip: Color(0xFFEEF2FD),
    chipInk: Color(0xFF2447B8),
    reviewBg: Color(0xFFFFF6EE),
    reviewLine: Color(0xFFF3C9A6),
    reviewInk: Color(0xFF9A4508),
    good: Color(0xFF1F7A4D),
    barSoft: Color(0xFFC7D3F8),
    primaryBtn: Color(0xFF0E1116),
    primaryBtnInk: Color(0xFFFFFFFF),
  );

  static const dark = AppColors(
    bg: Color(0xFF0E1013),
    card: Color(0xFF191C21),
    ink: Color(0xFFECEEF1),
    muted: Color(0xFF9AA1AD),
    line: Color(0xFF353A42),
    field: Color(0xFF121418),
    chip: Color(0xFF1E2A4D),
    chipInk: Color(0xFFA9BDF8),
    reviewBg: Color(0xFF2A1C11),
    reviewLine: Color(0xFF6B3D1C),
    reviewInk: Color(0xFFF5A86B),
    good: Color(0xFF5BC48C),
    barSoft: Color(0xFF2C3A66),
    primaryBtn: Color(0xFFECEEF1),
    primaryBtnInk: Color(0xFF0E1116),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? light;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      other is AppColors && t > 0.5 ? other : this;
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: brightness,
  ).copyWith(
    primary: AppColors.accent,
    onPrimary: Colors.white,
    surface: c.bg,
    onSurface: c.ink,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.field,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.line),
      ),
    ),
  );
}

/// Tabular figures, so amounts line up in lists.
const moneyFeatures = [FontFeature.tabularFigures()];

String money(double v) {
  final s = v.toStringAsFixed(2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$whole.${parts[1]}';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String monthName(int m) => _months[m - 1];

/// "3 Dec 2026, 14:16": the long-press time.
String formatStamp(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.year}, '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// "Today", "Yesterday", "Sat, 29 Nov", or "29 Nov 2025" for other years.
String formatDay(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (d.year != n.year) return '${d.day} ${_months[d.month - 1]} ${d.year}';
  return '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
}

/// "Sat, 29 Nov" without Today/Yesterday; the year is added when it isn't
/// this year ("Wed, 14 Dec 2016").
String formatShortDate(DateTime d, {DateTime? now}) {
  final base = '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  return d.year == (now ?? DateTime.now()).year ? base : '$base ${d.year}';
}

/// "Wed, 14 Dec 2016": always with the year (date fields and the picker).
String formatLongDate(DateTime d) => '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';
