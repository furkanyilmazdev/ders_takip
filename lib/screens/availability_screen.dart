import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../logic/availability.dart';
import '../models/availability_slot.dart';
import '../models/lesson_exception.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';
import '../widgets/page_title.dart';

/// Tablodaki her satırın (30 dakikalık slot) yüksekliği.
const double _rowHeight = 36;

/// Soldaki saat etiketleri sütununun genişliği.
const double _timeColumnWidth = 48;

/// Tablonun sağ kenar boşluğu; başlık ve kutular aynı hizada kalsın diye ortak.
const double _gridRightPadding = 12;

/// Yalnızca hâlâ kayıtlı öğrencilerin dersleri ve yaklaşan ertelenmiş dersler;
/// tablo ve paylaşım ortak kullanır.
List<LessonRule> _activeRules(WidgetRef ref) {
  final rules = ref.read(lessonRulesProvider).value ?? const <LessonRule>[];
  final students = ref.read(studentsProvider).value ?? const <Student>[];
  final ids = {for (final s in students) s.id};
  final active = rules.where((r) => ids.contains(r.studentId)).toList();
  final exceptions =
      ref.read(lessonExceptionsProvider).value ?? const <LessonException>[];
  return [
    ...active,
    ...upcomingMovedLessons(active, exceptions, DateTime.now()),
  ];
}

/// Müsait ve ders olmayan saatleri aralık metni olarak panoya kopyalar.
Future<void> shareFreeSlots(BuildContext context, WidgetRef ref) async {
  // Veriler yarım yüklüyse (ör. öğrenciler gelmeden dersler) tüm dersler
  // boş sayılırdı; hepsi yüklenmeden kopyalama yapılmaz.
  if (!ref.read(availabilityProvider).hasValue ||
      !ref.read(lessonRulesProvider).hasValue ||
      !ref.read(lessonExceptionsProvider).hasValue ||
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

/// Haftalık müsaitlik tablosu: 7 gün × 30 dakikalık kutular (08:00–23:00).
/// Kutular yalnızca dokunuşla açılıp kapanır; sürüklemek her yerde ekranı
/// kaydırır. Ders olan kutular yeşildir ve değiştirilemez.
class AvailabilityScreen extends ConsumerStatefulWidget {
  const AvailabilityScreen({super.key});

  @override
  ConsumerState<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends ConsumerState<AvailabilityScreen> {
  final _slotStarts = gridSlotStarts;

  /// Dokunulmuş ama kaydı bitmemiş kutuların yeni durumu. Ekran kaydı
  /// beklemeden değişir. tapId, eski bir kaydın bitişi aynı kutuya yapılan
  /// daha yeni dokunuşu silmesin diye tutulur.
  final Map<SlotKey, ({bool open, int tapId})> _pending = {};
  int _tapId = 0;

  /// Ekranda müsait görünen kutular: kayıtlılar + bekleyen dokunuşlar.
  Set<SlotKey> get _shownOpen {
    final open = <SlotKey>{
      for (final s in ref.read(availabilityProvider).value ?? const [])
        if (s.deletedAt == null) s.key,
    };
    _pending.forEach((key, change) {
      change.open ? open.add(key) : open.remove(key);
    });
    return open;
  }

  void _toggle(SlotKey key) {
    HapticFeedback.selectionClick();
    final open = !_shownOpen.contains(key);
    final id = ++_tapId;
    setState(() => _pending[key] = (open: open, tapId: id));
    ref.read(availabilityProvider.notifier).setOpen([key], open).whenComplete(
      () {
        if (mounted && _pending[key]?.tapId == id) {
          setState(() => _pending.remove(key));
        }
      },
    );
  }

  void _showLesson(LessonRule lesson, String? name) {
    // Ertelenmiş ders her hafta tekrarlanmaz; hangi güne ait olduğu yazılır.
    final movedTo = (ref.read(lessonExceptionsProvider).value ?? const [])
        .where((e) => e.id == lesson.id)
        .firstOrNull
        ?.newDate;
    final day = movedTo == null
        ? weekdayName(lesson.weekday)
        : '${formatDayMonth(movedTo)} ${weekdayName(lesson.weekday)}';
    final range =
        '$day ${formatMinutes(lesson.startMinutes)}–'
        '${formatMinutes(lesson.startMinutes + lesson.durationMinutes)}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(name == null ? range : '$range · $name')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final slotsAsync = ref.watch(availabilityProvider);
    final rulesAsync = ref.watch(lessonRulesProvider);
    final exceptionsAsync = ref.watch(lessonExceptionsProvider);
    final studentsAsync = ref.watch(studentsProvider);

    final Widget body;
    final error =
        slotsAsync.error ??
        rulesAsync.error ??
        exceptionsAsync.error ??
        studentsAsync.error;
    if (error != null) {
      body = Center(child: Text('Hata: $error'));
    } else if (!slotsAsync.hasValue ||
        !rulesAsync.hasValue ||
        !exceptionsAsync.hasValue ||
        !studentsAsync.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _buildBody(studentsAsync.requireValue);
    }

    return Scaffold(
      appBar: AppBar(
        title: const PageTitle(
          title: 'Müsaitlik',
          subtitle: 'Her hafta tekrar eden saatlerin',
        ),
      ),
      body: body,
    );
  }

  Widget _buildBody(List<Student> students) {
    final rules = _activeRules(ref);
    final open = _shownOpen;
    final free = open.where(
      (k) => lessonAt(rules, k.weekday, k.startMinutes) == null,
    );

    return CustomScrollView(
      // Sekmeler aynı anda ağaçta olduğu için ortak kaydırma denetleyicisine
      // bağlanmasın (bkz. WeekScreen).
      primary: false,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          sliver: SliverToBoxAdapter(
            child: _SummaryCard(
              freeMinutes: free.length * slotLengthMinutes,
              dayCount: free.map((k) => k.weekday).toSet().length,
            ),
          ),
        ),
        PinnedHeaderSliver(child: _DayHeader(today: DateTime.now().weekday)),
        SliverPadding(
          // Alttaki boşluk, son satırlar "paylaş" düğmesinin altında kalmasın.
          padding: const EdgeInsets.only(right: _gridRightPadding, bottom: 96),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: _timeColumnWidth, child: _HourLabels()),
                for (var weekday = 1; weekday <= 7; weekday++)
                  Expanded(
                    child: _buildDay(weekday, rules, open, {
                      for (final s in students) s.id: s.name,
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDay(
    int weekday,
    List<LessonRule> rules,
    Set<SlotKey> open,
    Map<String, String> names,
  ) {
    final lessons = [
      for (final start in _slotStarts) lessonAt(rules, weekday, start),
    ];
    // Aynı gruptaki komşu kutular tek blok gibi birleşir: aynı ders ya da
    // art arda müsait saatler. Kapalı kutularda grup yoktur (null).
    final groups = [
      for (final (i, start) in _slotStarts.indexed)
        lessons[i]?.id ??
            (open.contains((weekday: weekday, startMinutes: start))
                ? 'open'
                : null),
    ];

    return Column(
      children: [
        for (final (i, start) in _slotStarts.indexed)
          _SlotCell(
            weekday: weekday,
            start: start,
            isLesson: lessons[i] != null,
            isOpen: groups[i] != null,
            studentName: names[lessons[i]?.studentId],
            joinsPrevious:
                i > 0 && groups[i] != null && groups[i] == groups[i - 1],
            joinsNext:
                i < groups.length - 1 &&
                groups[i] != null &&
                groups[i] == groups[i + 1],
            onTap: () {
              final lesson = lessons[i];
              if (lesson != null) {
                _showLesson(lesson, names[lesson.studentId]);
              } else {
                _toggle((weekday: weekday, startMinutes: start));
              }
            },
          ),
      ],
    );
  }
}

/// Üstteki kart: haftalık toplam boş süre ve renklerin anlamı.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.freeMinutes, required this.dayCount});

  final int freeMinutes;
  final int dayCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isEmpty = freeMinutes == 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: AppTheme.openSlotColor,
                  ),
                  child: Icon(
                    isEmpty
                        ? Icons.touch_app_outlined
                        : Icons.event_available_outlined,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEmpty
                            ? 'Henüz müsait saat yok'
                            : '${formatDuration(freeMinutes)} boş',
                        style: text.titleLarge,
                      ),
                      Text(
                        isEmpty
                            ? 'Ders verebileceğin saatlere dokun'
                            : 'Haftada $dayCount gün müsaitsin',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                const _LegendItem(
                  color: AppTheme.openSlotColor,
                  label: 'Müsait',
                ),
                const _LegendItem(
                  color: AppTheme.lessonSlotColor,
                  label: 'Ders',
                ),
                _LegendItem(
                  color: scheme.surfaceContainerHighest,
                  label: 'Kapalı',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Kaydırınca üstte sabit kalan gün adları; bugün vurgulanır.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.today});

  /// Bugünün haftanın kaçıncı günü olduğu (1: Pazartesi).
  final int today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        _timeColumnWidth,
        6,
        _gridRightPadding,
        6,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: [
          for (final (i, day) in weekdayShort.indexed)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: i + 1 == today ? AppTheme.marker : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  day,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: i + 1 == today
                        ? AppTheme.ink
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Soldaki saatler; sade dursun diye yalnızca tam saatler yazılır.
class _HourLabels extends StatelessWidget {
  const _HourLabels();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var m = gridStartMinutes; m < gridEndMinutes; m += 60)
          Container(
            height: _rowHeight * 60 / slotLengthMinutes,
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              formatMinutes(m),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Tablodaki 30 dakikalık tek kutu.
class _SlotCell extends StatelessWidget {
  const _SlotCell({
    required this.weekday,
    required this.start,
    required this.isLesson,
    required this.isOpen,
    required this.studentName,
    required this.joinsPrevious,
    required this.joinsNext,
    required this.onTap,
  });

  final int weekday;
  final int start;
  final bool isLesson;
  final bool isOpen;
  final String? studentName;

  /// Üstteki / alttaki kutuyla aynı blokta mı (aradaki boşluk kapanır).
  final bool joinsPrevious;
  final bool joinsNext;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = studentName;

    final Color color;
    final String state;
    if (isLesson) {
      color = AppTheme.lessonSlotColor;
      state = name == null ? 'ders' : 'ders: $name';
    } else if (isOpen) {
      color = AppTheme.openSlotColor;
      state = 'müsait';
    } else {
      color = scheme.surfaceContainerHighest.withValues(alpha: 0.5);
      state = 'kapalı';
    }

    // Blok başına tek yazı: derste öğrenci adı, müsait blokta başlangıç saati.
    final String? caption = joinsPrevious || !(isLesson || isOpen)
        ? null
        : isLesson
        ? name
        : formatMinutes(start);

    const radius = Radius.circular(8);
    return Semantics(
      label: '${weekdayName(weekday)} ${formatMinutes(start)} $state',
      button: true,
      container: true,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: _rowHeight,
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              1.5,
              joinsPrevious ? 0 : 1.5,
              1.5,
              joinsNext ? 0 : 1.5,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.vertical(
                  top: joinsPrevious ? Radius.zero : radius,
                  bottom: joinsNext ? Radius.zero : radius,
                ),
              ),
              child: caption == null
                  ? null
                  : Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
