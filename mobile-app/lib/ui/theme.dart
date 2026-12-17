import 'package:material_ui/material_ui.dart';

ThemeData bookingTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final primary = Color(dark ? 0xFF7455E9 : 0xFF6139FC);
  final background = Color(dark ? 0xFF121323 : 0xFFF8F7FC);
  final foreground = Color(dark ? 0xFFF2F0FC : 0xFF1B1833);
  final secondary = Color(dark ? 0xFF2A2740 : 0xFFEDE7FF);
  final muted = Color(dark ? 0xFFBBB8CC : 0xFF777287);
  final border = Color(dark ? 0xFF36354B : 0xFFE3DDF2);
  final scheme =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: Colors.white,
        surface: background,
        onSurface: foreground,
        onSurfaceVariant: muted,
        secondaryContainer: secondary,
        onSecondaryContainer: Color(dark ? 0xFFBBA8FF : 0xFF6139FC),
        outline: border,
      );
  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Manrope',
  );
  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: base.textTheme.copyWith(
      headlineLarge: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 46,
        height: 1.38,
        fontWeight: FontWeight.w800,
        color: foreground,
        letterSpacing: -1.5,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 32,
        height: 1.38,
        fontWeight: FontWeight.w800,
        color: foreground,
        letterSpacing: -0.8,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 15,
        height: 1.4,
        color: foreground,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 14,
        height: 1.45,
        color: muted,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color(dark ? 0xFF222438 : 0xFFFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      hintStyle: TextStyle(color: muted, fontSize: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      errorMaxLines: 3,
    ),
  );
}
