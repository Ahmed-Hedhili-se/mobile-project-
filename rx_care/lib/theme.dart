import 'package:flutter/material.dart';

// Palette RX Care.
// Chaque couleur a un sens : le vert de la croix de pharmacie veut dire
// « disponible », le bleu Sidi Bou Saïd désigne la zone géographique.

/// Encre bleu-pétrole : en-têtes et texte principal.
const encre = Color(0xFF0F3B46);

/// Encre plus profonde, pour la nuit derrière la croix lumineuse.
const encreNuit = Color(0xFF0A2A33);

/// Fond « papier d'ordonnance », légèrement mentholé.
const papier = Color(0xFFEEF4F1);

/// Vert de la croix de pharmacie : marque et statut « disponible ».
const vertCroix = Color(0xFF14A44D);

/// Vert néon des LED, uniquement sur fond sombre.
const vertNeon = Color(0xFF41E386);

/// Bleu Sidi Bou Saïd : tout ce qui touche à la zone.
const bleuZone = Color(0xFF1E5BC6);
const bleuZoneClair = Color(0xFF7FB0FF);

/// Statuts.
const ambrePartiel = Color(0xFFD98A0B);
const briqueNon = Color(0xFFC64535);

/// Traits fins et texte secondaire.
const trait = Color(0xFFD3E1DB);
const texteDoux = Color(0xFF5A7471);

// Compatibilité avec l'ancien code
const vertDisponible = vertCroix;
const orangePartiel = ambrePartiel;
const rougeNon = briqueNon;

const policeRxCare = 'ReadexPro';

ThemeData themeRxCare() {
  final schema = ColorScheme.fromSeed(
    seedColor: vertCroix,
    primary: vertCroix,
    onPrimary: Colors.white,
    secondary: bleuZone,
    surface: Colors.white,
    onSurface: encre,
    onSurfaceVariant: texteDoux,
    outline: trait,
    error: briqueNon,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: schema,
    fontFamily: policeRxCare,
  );
  final texte = base.textTheme.apply(
    bodyColor: encre,
    displayColor: encre,
    fontFamily: policeRxCare,
  );
  final rond16 = BorderRadius.circular(16);

  return base.copyWith(
    scaffoldBackgroundColor: papier,
    textTheme: texte.copyWith(
      headlineMedium: texte.headlineMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        height: 1.15,
      ),
      titleLarge: texte.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: texte.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: texte.bodyMedium?.copyWith(height: 1.45),
      bodySmall: texte.bodySmall?.copyWith(color: texteDoux),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      hintStyle: const TextStyle(color: texteDoux, fontWeight: FontWeight.w300),
      border: OutlineInputBorder(
        borderRadius: rond16,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: rond16,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: rond16,
        borderSide: const BorderSide(color: vertNeon, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        textStyle: const TextStyle(
          fontFamily: policeRxCare,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        textStyle: const TextStyle(
          fontFamily: policeRxCare,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: policeRxCare,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: encre,
      contentTextStyle: const TextStyle(
        fontFamily: policeRxCare,
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: papier,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: vertCroix,
      linearTrackColor: trait,
    ),
    dividerTheme: const DividerThemeData(color: trait, thickness: 1, space: 1),
  );
}
