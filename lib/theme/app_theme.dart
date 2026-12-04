import 'package:flutter/material.dart';

/// Uygulamanın renk ve biçim ayarları tek yerde.
/// Açık ve koyu tema aynı "tohum" renkten üretilir.
class AppTheme {
  static const Color seed = Color(0xFF3D5AFE);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Her öğrenciye sabit bir renk verir. Renk, kimlikten (id) hesaplandığı
/// için uygulama her açıldığında aynı öğrenci aynı renkte görünür.
const List<Color> _studentPalette = [
  Color(0xFF5C6BC0),
  Color(0xFF26A69A),
  Color(0xFFEF6C00),
  Color(0xFFAB47BC),
  Color(0xFFEC407A),
  Color(0xFF1E88E5),
  Color(0xFF8D6E63),
  Color(0xFF43A047),
];

Color colorForStudentId(String id) {
  var sum = 0;
  for (final unit in id.codeUnits) {
    sum += unit;
  }
  return _studentPalette[sum % _studentPalette.length];
}
