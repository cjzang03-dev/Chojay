import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Red/gold/green — matches the website's own theme (#A84343/#2B2B2B/
/// #C99A35 etc.), ported over when the website moved off its old blue
/// design. Names kept as-is (himalayanGreen etc.) to avoid a 20-file
/// rename — only the color *values* changed, same as the last time this
/// palette was swapped.
class AppColors {
  const AppColors._();

  static const himalayanGreen = Color(0xFFA84343); // primary / CTA (red)
  static const himalayanGreenDark = Color(0xFF2B2B2B); // headings / dark text (charcoal)
  static const himalayanGreenLight = Color(0xFFC99A35); // gold, used in gradients against the dark heading color
  static const saffron = Color(0xFFE4B652); // accent, used sparingly
  // Bright gold fails contrast as text on light backgrounds (1.9:1); use
  // this darker gold (6.4:1) for any gold text, icon or status label.
  static const goldText = Color(0xFF7A5A10);
  static const cloudWhite = Color(0xFFFFFFFF);
  static const mist = Color(0xFFF3EADB); // subtle fills, skeletons (sand)
  static const stoneGrey = Color(0xFF5E5A53);
  static const stoneGreyLight = Color(0xFFDDCFB6);
  static const errorRed = Color(0xFF8E3535);
  static const starGold = Color(0xFFE4B652);
  // Muted green success accent (confirmed bookings, success states) — used
  // selectively, same role as the design brief's oklch(0.44 0.095 158).
  static const success = Color(0xFF4F6F52);
}

/// A small consistent spacing scale, so padding/gaps read as one system
/// rather than ad-hoc magic numbers scattered per screen.
class AppSpacing {
  const AppSpacing._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

class AppRadius {
  const AppRadius._();

  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const pill = 999.0;
}

class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.himalayanGreen,
      brightness: Brightness.light,
      primary: AppColors.himalayanGreen,
      secondary: AppColors.saffron,
      error: AppColors.errorRed,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.cloudWhite,
      splashFactory: InkSparkle.splashFactory,
      // Montserrat throughout, matching the website's body font. Setting it
      // here (rather than per-widget) means every ad-hoc TextStyle(...)
      // already scattered across the screens — most of which don't set
      // their own fontFamily — picks it up automatically via
      // DefaultTextStyle. Heading-level roles override to Playfair Display
      // below, matching the website's serif headings.
      fontFamily: GoogleFonts.montserrat().fontFamily,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.cloudWhite,
        foregroundColor: AppColors.himalayanGreenDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.himalayanGreenDark,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.himalayanGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.himalayanGreen.withValues(alpha: 0.4),
          minimumSize: const Size.fromHeight(50),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.himalayanGreenDark,
          minimumSize: const Size.fromHeight(50),
          side: const BorderSide(color: AppColors.stoneGreyLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.himalayanGreen,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.himalayanGreenDark,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.mist,
        selectedColor: AppColors.himalayanGreen,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          color: AppColors.himalayanGreenDark,
        ),
        secondaryLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          side: BorderSide.none,
        ),
        side: BorderSide.none,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.mist,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.himalayanGreen, width: 1.5),
        ),
        hintStyle: const TextStyle(color: AppColors.stoneGreyLight),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 0,
        height: 64,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.himalayanGreen.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.himalayanGreenDark : AppColors.stoneGrey,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.himalayanGreen : AppColors.stoneGrey,
          );
        }),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.black.withValues(alpha: 0.06),
        thickness: 1,
        space: 1,
      ),
      textTheme: TextTheme(
        displaySmall: TextStyle(
          fontFamily: GoogleFonts.playfairDisplay().fontFamily,
          fontWeight: FontWeight.w700,
          color: AppColors.himalayanGreenDark,
          letterSpacing: -0.5,
        ),
        // Sizes are a step below Material's defaults (28/24/22), which felt
        // crowded on phones with the Playfair serif.
        headlineMedium: TextStyle(
          fontFamily: GoogleFonts.playfairDisplay().fontFamily,
          fontSize: 25,
          fontWeight: FontWeight.w700,
          color: AppColors.himalayanGreenDark,
          letterSpacing: -0.3,
        ),
        headlineSmall: TextStyle(
          fontFamily: GoogleFonts.playfairDisplay().fontFamily,
          fontSize: 21,
          fontWeight: FontWeight.w600,
          color: AppColors.himalayanGreenDark,
        ),
        titleLarge: TextStyle(
          fontFamily: GoogleFonts.playfairDisplay().fontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: const TextStyle(fontWeight: FontWeight.w600),
        bodyLarge: const TextStyle(height: 1.4),
        bodyMedium: const TextStyle(height: 1.4, color: AppColors.stoneGrey),
        labelLarge: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}
