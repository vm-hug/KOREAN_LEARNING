import 'package:flutter/material.dart';

const ink = Color(0xFF0F172A);
const teal = Color(0xFF2D4FE8);
const canvas = Color(0xFFF7F8FC);
const seoulSurface = Colors.white;
const seoulSubtle = Color(0xFFF1F5F9);
const seoulBorder = Color(0xFFE2E8F0);
const seoulPrimarySoft = Color(0xFFEEF2FF);
const seoulSecondary = Color(0xFF475569);
const seoulMuted = Color(0xFF94A3B8);
const seoulAccent = Color(0xFF7C3AED);
const seoulWarm = Color(0xFFFF6B4A);
const seoulPremium = Color(0xFFD97706);
const seoulPremiumSoft = Color(0xFFFEF3C7);
const seoulKoreanFont = 'packages/platform_client/Noto Sans KR';
const seoulStoryFont = 'packages/platform_client/Gowun Batang';
const seoulAiGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF4F46E5), Color(0xFF9333EA)],
);

ThemeData learningTheme({Brightness brightness = Brightness.light}) {
  final dark = brightness == Brightness.dark;
  final buttons = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  OutlineInputBorder input(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );
  final colors = ColorScheme.fromSeed(
    brightness: brightness,
    seedColor: teal,
    primary: dark ? const Color(0xFFABC0FF) : teal,
    onPrimary: dark ? const Color(0xFF102353) : Colors.white,
    primaryContainer: dark ? const Color(0xFF25366D) : seoulPrimarySoft,
    onPrimaryContainer: dark ? const Color(0xFFE0E7FF) : ink,
    secondary: dark ? const Color(0xFFC4B5FD) : seoulAccent,
    surface: dark ? const Color(0xFF151F32) : seoulSurface,
    surfaceContainer: dark ? const Color(0xFF1E2B41) : seoulSubtle,
    surfaceContainerLow: dark ? const Color(0xFF0D1526) : canvas,
    onSurface: dark ? const Color(0xFFF1F5F9) : ink,
    onSurfaceVariant: dark ? const Color(0xFFB9C5D7) : seoulSecondary,
    outline: dark ? const Color(0xFF8596AD) : seoulMuted,
    outlineVariant: dark ? const Color(0xFF35455F) : seoulBorder,
    error: dark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
    errorContainer: dark ? const Color(0xFF4D2329) : const Color(0xFFFEF2F2),
  );
  final theme = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    fontFamily: 'packages/platform_client/Be Vietnam Pro',
    fontFamilyFallback: const [seoulKoreanFont],
    scaffoldBackgroundColor: colors.surfaceContainerLow,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: input(colors.outlineVariant),
      enabledBorder: input(colors.outlineVariant),
      focusedBorder: input(colors.primary),
      errorBorder: input(colors.error),
      focusedErrorBorder: input(colors.error),
      filled: true,
      fillColor: colors.surfaceContainer,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: buttons,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: buttons,
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: buttons,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.primaryContainer,
      height: 66,
      elevation: 0,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(colors.surfaceContainer),
      dividerThickness: 1,
      horizontalMargin: 20,
      columnSpacing: 28,
      dataRowMinHeight: 56,
      dataRowMaxHeight: 80,
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      headlineMedium: theme.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -.45,
      ),
      titleLarge: theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
