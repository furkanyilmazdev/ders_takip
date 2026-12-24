import 'package:flutter/material.dart';

/// Uygulamanın renk ve biçim ayarları tek yerde.
///
/// Fikir "fosforlu kalem": sakin bir zemin, mürekkep rengi yazılar ve üstüne
/// kalemle işaretlenmiş gibi duran parlak renkler. Parlak renklerin üstündeki
/// yazı iki temada da her zaman [ink] rengindedir.
class AppTheme {
  /// Mürekkep: yazılar, alt çubuk ve açık temadaki ana düğmeler.
  static const Color ink = Color(0xFF1C1D3D);

  /// Uygulamanın vurgu rengi: sarı fosforlu kalem.
  static const Color marker = Color(0xFFFFE04A);

  /// Müsaitlik tablosunda ders olan kutular (öğretmenin isteği: yeşil).
  static const Color lessonSlotColor = Color(0xFF5FD08F);

  /// Müsaitlik tablosunda müsait kutular: mavi fosforlu kalem.
  static const Color openSlotColor = Color(0xFF9DB9FF);

  /// Başlıklarda ve büyük sayılarda kullanılan yazı tipi.
  static const String displayFont = 'Bricolage';

  /// Üst çubuk yüksekliği; başlık iki satırlı (bkz. PageTitle).
  /// SliverAppBar bunu temadan okumadığı için ekranlar ayrıca verir.
  static const double toolbarHeight = 76;

  static ThemeData light() => _build(
    ColorScheme.fromSeed(seedColor: const Color(0xFF4A5BE8)).copyWith(
      primary: ink,
      onPrimary: Colors.white,
      primaryContainer: marker,
      onPrimaryContainer: ink,
      secondaryContainer: marker,
      onSecondaryContainer: ink,
      surface: const Color(0xFFF4F5FA),
      onSurface: ink,
      onSurfaceVariant: const Color(0xFF5A5D7C),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFECEEF6),
      surfaceContainerHigh: const Color(0xFFE6E8F2),
      surfaceContainerHighest: const Color(0xFFDDE0ED),
      outlineVariant: const Color(0xFFD3D6E6),
      inverseSurface: ink,
      onInverseSurface: Colors.white,
      inversePrimary: marker,
    ),
  );

  static ThemeData dark() => _build(
    ColorScheme.fromSeed(
      seedColor: const Color(0xFF4A5BE8),
      brightness: Brightness.dark,
    ).copyWith(
      primary: marker,
      onPrimary: ink,
      primaryContainer: marker,
      onPrimaryContainer: ink,
      secondaryContainer: marker,
      onSecondaryContainer: ink,
      surface: const Color(0xFF111225),
      onSurface: const Color(0xFFF1F2FB),
      onSurfaceVariant: const Color(0xFFB1B4D3),
      surfaceContainerLowest: const Color(0xFF0C0D1C),
      surfaceContainerLow: const Color(0xFF1B1C36),
      surfaceContainer: const Color(0xFF212341),
      surfaceContainerHigh: const Color(0xFF292B4D),
      surfaceContainerHighest: const Color(0xFF34375E),
      outlineVariant: const Color(0xFF3A3D66),
      inverseSurface: const Color(0xFF34375E),
      onInverseSurface: Colors.white,
      inversePrimary: marker,
    ),
  );

  static ThemeData _build(ColorScheme scheme) {
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    TextStyle? display(TextStyle? style, FontWeight weight) => style?.copyWith(
      fontFamily: displayFont,
      fontWeight: weight,
      letterSpacing: -0.3,
    );
    final textTheme = base.textTheme.copyWith(
      displaySmall: display(base.textTheme.displaySmall, FontWeight.w800),
      headlineMedium: display(base.textTheme.headlineMedium, FontWeight.w800),
      headlineSmall: display(base.textTheme.headlineSmall, FontWeight.w800),
      titleLarge: display(base.textTheme.titleLarge, FontWeight.w800),
      titleMedium: display(base.textTheme.titleMedium, FontWeight.w600),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        toolbarHeight: toolbarHeight,
        titleSpacing: 20,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: buttonShape),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: buttonShape),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      // Form alanları: kenarlıksız, dolgulu ve yuvarlak.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 3,
        highlightElevation: 5,
        backgroundColor: marker,
        foregroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      // Alt çubuk iki temada da koyu; seçili sekme sarıyla işaretlenir.
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 68,
        backgroundColor: Colors.transparent,
        indicatorColor: marker,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? ink
                : Colors.white.withValues(alpha: 0.75),
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : Colors.white.withValues(alpha: 0.75),
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Her öğrenciye sabit bir renk verir. Renk, kimlikten (id) hesaplandığı
/// için uygulama her açıldığında aynı öğrenci aynı renkte görünür.
/// Sarı yok: o, bugünü ve düğmeleri işaretler ([AppTheme.marker]).
/// Hepsi fosforlu kalem tonunda; üstlerine [AppTheme.ink] ile yazılır.
const List<Color> _studentPalette = [
  Color(0xFF62DDE0),
  Color(0xFFFF9EC4),
  Color(0xFF6FE0B0),
  Color(0xFF7CC8FF),
  Color(0xFFFFB066),
  Color(0xFFC4A8FF),
  Color(0xFFC5E858),
  Color(0xFFFF9C8F),
];

Color colorForStudentId(String id) {
  var sum = 0;
  for (final unit in id.codeUnits) {
    sum += unit;
  }
  return _studentPalette[sum % _studentPalette.length];
}
