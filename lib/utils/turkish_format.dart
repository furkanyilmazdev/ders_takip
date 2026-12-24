// Tarih ve saatleri Türkçe yazmak için küçük yardımcılar.
// (intl paketi eklemeden, sade tutmak için elle yazıldı.)

const List<String> weekdayShort = [
  'Pzt',
  'Sal',
  'Çar',
  'Per',
  'Cum',
  'Cmt',
  'Paz',
];

const List<String> weekdayLong = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

const List<String> monthNames = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// DateTime.weekday 1 (Pazartesi) ile 7 (Pazar) arasındadır.
String weekdayName(int weekday) => weekdayLong[weekday - 1];
String weekdayShortName(int weekday) => weekdayShort[weekday - 1];

String _two(int n) => n.toString().padLeft(2, '0');

/// 1140 -> "19:00" (gece yarısını geçerse başa sarar: 1470 -> "00:30")
String formatMinutes(int minutes) {
  final m = minutes % (24 * 60);
  return '${_two(m ~/ 60)}:${_two(m % 60)}';
}

/// DateTime -> "19:00"
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// DateTime -> "1 Aralık"
String formatDayMonth(DateTime d) => '${d.day} ${monthNames[d.month - 1]}';

/// DateTime -> "22 Aralık Salı 19:00"
String formatDayTime(DateTime d) =>
    '${formatDayMonth(d)} ${weekdayName(d.weekday)} ${formatTime(d)}';

/// Haftanın aralığı: "30 Kasım – 6 Aralık"
String formatRange(DateTime start, DateTime end) {
  if (start.month == end.month) {
    return '${start.day} – ${end.day} ${monthNames[end.month - 1]}';
  }
  return '${formatDayMonth(start)} – ${formatDayMonth(end)}';
}

/// 60 -> "1 sa", 90 -> "1 sa 30 dk", 45 -> "45 dk"
String formatDuration(int minutes) {
  if (minutes < 60) return '$minutes dk';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h sa' : '$h sa $m dk';
}

/// Şimdiden bir zamana kalan süre: "2 gün sonra", "3 sa 20 dk sonra"
String formatTimeUntil(DateTime now, DateTime target) {
  final diff = target.difference(now);
  if (diff.inMinutes < 1) return 'Birazdan';
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(target.year, target.month, target.day);
  final dayDiff = targetDay.difference(today).inDays;
  if (dayDiff == 1) return 'Yarın ${formatTime(target)}';
  if (dayDiff > 1) return '$dayDiff gün sonra';
  if (diff.inHours >= 1) {
    final m = diff.inMinutes % 60;
    return m == 0
        ? '${diff.inHours} sa sonra'
        : '${diff.inHours} sa $m dk sonra';
  }
  return '${diff.inMinutes} dk sonra';
}

/// "Ayşe Yılmaz" -> "AY", "mert" -> "M"
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letters = parts.take(2).map((p) => p.substring(0, 1).toUpperCase());
  final result = letters.join();
  return result.isEmpty ? '?' : result;
}
