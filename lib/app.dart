import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'ui/login_screen.dart';
import 'ui/setup_screen.dart';
import 'ui/shell.dart';

const Color brandGreen = Color(0xFF0E7C66);
const Color inkColor = Color(0xFF1A1D21);
const Color groundColor = Color(0xFFF4F3EF);
const Color lineColor = Color(0xFFE4E2DC);
const Color warnColor = Color(0xFFB4540A);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brandGreen, primary: brandGreen, surface: Colors.white);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: groundColor,
    visualDensity: VisualDensity.standard,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: inkColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: lineColor)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: lineColor),
      ),
    ),
    dividerTheme: const DividerThemeData(color: lineColor, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: lineColor),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 52), shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52), shape: shape, foregroundColor: inkColor),
    ),
    navigationRailTheme: const NavigationRailThemeData(backgroundColor: Colors.white),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class KasirApp extends StatelessWidget {
  const KasirApp({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final Widget home;
    if (st.needsSetup) {
      home = const SetupScreen();
    } else if (st.user == null) {
      home = const LoginScreen();
    } else {
      home = const Shell();
    }
    return MaterialApp(
      title: 'KasirLokal',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: home,
    );
  }
}
