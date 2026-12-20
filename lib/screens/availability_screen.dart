import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../logic/availability.dart';
import '../models/availability_slot.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';

/// Tablodaki her satırın (30 dakikalık slot) yüksekliği.
const double _rowHeight = 32;

/// Soldaki saat etiketleri sütununun genişliği.
const double _timeColumnWidth = 52;

/// Yalnızca hâlâ kayıtlı öğrencilerin dersleri; tablo ve paylaşım ortak kullanır.
List<LessonRule> _activeRules(WidgetRef ref) {
  final rules = ref.read(lessonRulesProvider).value ?? const <LessonRule>[];
  final students = ref.read(studentsProvider).value ?? const <Student>[];
  final ids = {for (final s in students) s.id};
  return rules.where((r) => ids.contains(r.studentId)).toList();
}

/// Müsait ve ders olmayan saatleri aralık metni olarak panoya kopyalar.
Future<void> shareFreeSlots(BuildContext context, WidgetRef ref) async {
  // Veriler yarım yüklüyse (ör. öğrenciler gelmeden dersler) tüm dersler
  // boş sayılırdı; hepsi yüklenmeden kopyalama yapılmaz.
  if (!ref.read(availabilityProvider).hasValue ||
      !ref.read(lessonRulesProvider).hasValue ||
      !ref.read(studentsProvider).hasValue) {
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final slots =
      ref.read(availabilityProvider).value ?? const <AvailabilitySlot>[];
  final text = formatShareText(freeRanges(slots, _activeRules(ref)));
  if (text != null) await Clipboard.setData(ClipboardData(text: text));
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        text == null
            ? 'Paylaşılacak boş saat yok'
            : 'Boş saatler panoya kopyalandı',
      ),
    ),
  );
}

/// Haftalık müsaitlik tablosu: 7 gün sütunu × 30 dakikalık satırlar
/// (08:00–23:00). Kutuya dokunmak ya da kutular üzerinde sürüklemek
/// müsaitliği açar/kapatır; ders olan kutular yeşildir ve değiştirilemez.
///
/// Tablo içindeki dikey sürükleme boyama sayılır; bu yüzden tablo yalnızca
/// saat sütunundan sürüklenerek kaydırılır.
class AvailabilityScreen extends ConsumerStatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  ConsumerState<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends ConsumerState<AvailabilityScreen> {
  final _scroll = ScrollController();
  final _slotStarts = gridSlotStarts;

  /// Süren sürüklemenin uyguladığı durum (true: aç, false: kapat);
  /// null ise sürükleme dolu kutudan başlamıştır ve hiçbir şey yapmaz.
  bool? _paintMode;

  /// Sürükleme sırasında boyanan ama henüz kaydedilmemiş kutular.
  final Set<SlotKey> _pending = {};

  /// Parmak hâlâ tablo üzerinde sürüklüyor mu.
  bool _dragging = false;

  /// Her sürüklemede artar; eski bir kaydın bitişi yenisini silmesin diye.
  int _dragId = 0;

  /// Sürüklemenin en son geçtiği hücre (sütun, satır).
  (int, int)? _lastCell;

  /// Son çizimde bir gün sütununun genişliği; hücre bulmak için gerekir.
  double _cellWidth = 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Yalnızca hâlâ kayıtlı öğrencilerin dersleri kutuyu doldurur
  /// (haftalık ekrandaki gibi; silinmiş öğrencinin dersi yok sayılır).
  List<LessonRule> get _rules => _activeRules(ref);

  Set<SlotKey> get _openKeys => {
    for (final s in ref.read(availabilityProvider).value ?? const [])
      if (s.deletedAt == null) s.key,
  };

  /// Yerel konumdaki hücre (sütun, satır); tablonun dışı ve ekranda görünen
  /// alanın dışı (kaydırılmış tabloda) en yakın görünür hücreye sabitlenir.
  (int, int) _cellAt(Offset local) {
    final col = (local.dx / _cellWidth).floor().clamp(0, 6);
    var minRow = 0;
    var maxRow = _slotStarts.length - 1;
    if (_scroll.hasClients) {
      final pos = _scroll.position;
      minRow = (pos.pixels / _rowHeight).floor().clamp(0, maxRow);
      maxRow = ((pos.pixels + pos.viewportDimension - 1) / _rowHeight)
          .floor()
          .clamp(minRow, maxRow);
    }
    final row = (local.dy / _rowHeight).floor().clamp(minRow, maxRow);
    return (col, row);
  }

  /// Kutunun ekranda görünen müsaitlik durumu: boyanıp henüz kaydedilmemiş
  /// kutular boyama durumunu, diğerleri kayıtlı durumu gösterir.
  bool _shownOpen(SlotKey key, Set<SlotKey> open) => _pending.contains(key)
      ? _paintMode ?? open.contains(key)
      : open.contains(key);

  SlotKey _keyOf((int, int) cell) =>
      (weekday: cell.$1 + 1, startMinutes: _slotStarts[cell.$2]);

  bool _isBusy(SlotKey key) =>
      lessonAt(_rules, key.weekday, key.startMinutes) != null;

  void _onTapUp(TapUpDetails details) {
    final key = _keyOf(_cellAt(details.localPosition));
    final lesson = lessonAt(_rules, key.weekday, key.startMinutes);
    if (lesson != null) {
      _showLesson(lesson);
      return;
    }
    ref.read(availabilityProvider.notifier).setOpen([
      key,
    ], !_shownOpen(key, _openKeys));
  }

  void _showLesson(LessonRule lesson) {
    final name = _studentName(lesson.studentId);
    final range =
        '${weekdayName(lesson.weekday)} ${formatMinutes(lesson.startMinutes)}–'
        '${formatMinutes(lesson.startMinutes + lesson.durationMinutes)}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(name == null ? range : '$range · $name')),
      );
  }

  String? _studentName(String id) {
    final students = ref.read(studentsProvider).value ?? const <Student>[];
    for (final s in students) {
      if (s.id == id) return s.name;
    }
    return null;
  }

  void _onPanStart(DragStartDetails details) {
    final cell = _cellAt(details.localPosition);
    final key = _keyOf(cell);
    _dragId++;
    _dragging = true;
    _lastCell = cell;
    // Karar, önceki boyamanın temizlenmesinden önce ekrandaki duruma göre verilir.
    final wasOpen = _shownOpen(key, _openKeys);
    setState(() {
      _pending.clear();
      if (_isBusy(key)) {
        _paintMode = null;
      } else {
        _paintMode = !wasOpen;
        _pending.add(key);
      }
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!_dragging || _paintMode == null) return;
    final cell = _cellAt(details.localPosition);
    final last = _lastCell ?? cell;
    if (cell == last) return;
    // Hızlı sürüklemede olaylar arası atlanan hücreler de boyansın diye
    // son hücreden yeni hücreye kadar aradaki hücreler de eklenir.
    final steps = [
      (cell.$1 - last.$1).abs(),
      (cell.$2 - last.$2).abs(),
    ].reduce((a, b) => a > b ? a : b);
    var changed = false;
    for (var i = 1; i <= steps; i++) {
      final col = last.$1 + ((cell.$1 - last.$1) * i / steps).round();
      final row = last.$2 + ((cell.$2 - last.$2) * i / steps).round();
      final key = _keyOf((col, row));
      if (!_isBusy(key) && _pending.add(key)) changed = true;
    }
    _lastCell = cell;
    if (changed) setState(() {});
  }

  void _onPanEnd(DragEndDetails details) {
    _dragging = false;
    _lastCell = null;
    final mode = _paintMode;
    final keys = _pending.toList();
    if (mode == null || keys.isEmpty) {
      setState(_resetPaint);
      return;
    }
    // Boyanan kutular kayıt bitene kadar boyalı görünür; arada yeni bir
    // sürükleme başladıysa onun durumuna dokunulmaz.
    final id = _dragId;
    ref.read(availabilityProvider.notifier).setOpen(keys, mode).whenComplete(
      () {
        if (mounted && id == _dragId && !_dragging) setState(_resetPaint);
      },
    );
  }

  void _onPanCancel() {
    // Sürükleme hiç başlamadıysa (ör. dokunma kazandıysa) süren bir kaydın
    // gösterimini bozma.
    if (!_dragging) return;
    _dragging = false;
    _lastCell = null;
    setState(_resetPaint);
  }

  void _resetPaint() {
    _paintMode = null;
    _pending.clear();
  }

  @override
  Widget build(BuildContext context) {
    final slotsAsync = ref.watch(availabilityProvider);
    final rulesAsync = ref.watch(lessonRulesProvider);
    final studentsAsync = ref.watch(studentsProvider);

    final Widget body;
    final error = slotsAsync.error ?? rulesAsync.error ?? studentsAsync.error;
    if (error != null) {
      body = Center(child: Text('Hata: $error'));
    } else if (!slotsAsync.hasValue ||
        !rulesAsync.hasValue ||
        !studentsAsync.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _buildTable(context);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Müsaitlik')),
      body: body,
    );
  }

  Widget _buildTable(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Column(
      children: [
        // Sabit başlık satırı: boş köşe + 7 gün.
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 4),
          child: Row(
            children: [
              const SizedBox(width: _timeColumnWidth),
              for (final day in weekdayShort)
                Expanded(
                  child: Text(
                    day,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(right: 8, bottom: 96),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Kaydırma yalnızca saat sütunundan yapılır.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => _scroll.jumpTo(
                    (_scroll.offset - d.delta.dy).clamp(
                      0,
                      _scroll.position.maxScrollExtent,
                    ),
                  ),
                  child: SizedBox(
                    width: _timeColumnWidth,
                    child: Column(
                      children: [
                        for (final start in _slotStarts)
                          SizedBox(
                            height: _rowHeight,
                            child: Center(
                              child: Text(
                                formatMinutes(start),
                                style: labelStyle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      _cellWidth = constraints.maxWidth / 7;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onTapUp: _onTapUp,
                        onPanStart: _onPanStart,
                        onPanUpdate: _onPanUpdate,
                        onPanEnd: _onPanEnd,
                        onPanCancel: _onPanCancel,
                        child: _buildGrid(scheme),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(ColorScheme scheme) {
    final rules = _rules;
    final open = _openKeys;
    final nameStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600);

    return Column(
      children: [
        for (final start in _slotStarts)
          SizedBox(
            height: _rowHeight,
            child: Row(
              children: [
                for (var weekday = 1; weekday <= 7; weekday++)
                  Expanded(
                    child: _buildCell(
                      scheme: scheme,
                      key: (weekday: weekday, startMinutes: start),
                      lesson: lessonAt(rules, weekday, start),
                      open: open,
                      nameStyle: nameStyle,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCell({
    required ColorScheme scheme,
    required SlotKey key,
    required LessonRule? lesson,
    required Set<SlotKey> open,
    required TextStyle? nameStyle,
  }) {
    final prefix =
        '${weekdayName(key.weekday)} ${formatMinutes(key.startMinutes)}';
    final String label;
    final Color color;
    Widget? child;

    if (lesson != null) {
      final name = _studentName(lesson.studentId);
      label = name == null ? '$prefix ders' : '$prefix ders: $name';
      color = AppTheme.lessonSlotColor;
      // Öğrenci adı yalnızca dersin başladığı kutuda yazılır.
      final startsHere =
          lesson.startMinutes >= key.startMinutes &&
          lesson.startMinutes < key.startMinutes + slotLengthMinutes;
      if (name != null &&
          (startsHere || key.startMinutes == gridStartMinutes)) {
        child = Center(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: nameStyle,
          ),
        );
      }
    } else {
      final isOpen = _shownOpen(key, open);
      label = isOpen ? '$prefix müsait' : '$prefix kapalı';
      color = isOpen
          ? AppTheme.openSlotColor
          : scheme.surfaceContainerHighest.withValues(alpha: 0.6);
    }

    return Semantics(
      label: label,
      container: true,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
          ),
          child: SizedBox.expand(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
