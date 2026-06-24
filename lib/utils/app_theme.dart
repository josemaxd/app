import 'package:flutter/material.dart';

class AppTheme {
  // ── Colores principales (Nueva paleta) ──────────────────
  static const Color primary    = Color(0xFF2A5E97); // Azul Colonial
  static const Color primaryDark= Color(0xFF1E4571);
  static const Color background = Color(0xFFE9EDF0); // Plomo
  static const Color surface    = Color(0xFFFFFFFF); // Blanco puro para tarjetas
  static const Color textPrimary= Color(0xFF000000); // Negro puro
  static const Color textSecond = Color(0xFF475569); // Slate oscuro para subtítulos
  static const Color border     = Color(0xFFCBD5E1); // Gris slate para bordes
  static const Color stepActive = Color(0xFF2A5E97);
  static const Color stepDone   = Color(0xFF2A5E97);
  static const Color stepInact  = Color(0xFF94A3B8);
  static const Color success    = Color(0xFF10B981);
  static const Color warning    = Color(0xFFF59E0B);
  static const Color error      = Color(0xFFEF4444);

  static ThemeData get light => ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      // ✅ BUG CORREGIDO: colorScheme.background fue deprecado en Flutter 3.18.
      // El equivalente correcto es surface para fondos de Scaffold.
      surface: background,
    ),
    scaffoldBackgroundColor: background,
    appBarTheme: const AppBarTheme(
      backgroundColor: surface,
      foregroundColor: textPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        elevation: 0,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
