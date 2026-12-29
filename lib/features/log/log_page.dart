import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/models/activity.dart';
import '../../data/models/detection_event.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import '../home/home_shell.dart';
import '../appointments/visit_log.dart';
import '../vision/pose_logic.dart' show MoodKind;
import 'log_controller.dart';

/// Colour + icon per event type, shared by chart, legend and timeline.
extension EventStyle on EventType {
  Color get color => switch (this) {
        EventType.exercise => EggColors.lavender,
        EventType.mood => EggColors.yolkDeep,
        EventType.touch => EggColors.rose,
        EventType.gesture => EggColors.sky,
        EventType.fall => const Color(0xFFD32F2F),
        EventType.activity => EggColors.teal,
        EventType.visit => const Color(0xFFC2185B),
      };

  IconData get icon => switch (this) {
        EventType.exercise => Icons.fitness_center_rounded,
        EventType.mood => Icons.mood_rounded,
        EventType.touch => Icons.favorite_rounded,
        EventType.gesture => Icons.back_hand_rounded,
        EventType.fall => Icons.warning_rounded,
        EventType.activity => Icons.extension_rounded,
        EventType.visit => Icons.medical_services_rounded,
      };
}

/// A saved event label (kept in English) in the current language, for the
/// fixed labels the app writes. Others are shown as saved.
String shownEventLabel(String saved) {
  for (final m in MoodKind.values) {
    if (m.label == saved) return m.shownLabel;
  }
  // "Daily question: First home" etc.: the kind is saved in English.
  for (final k in ActivityKind.values) {
    final prefix = '${k.label}: ';
    if (saved.startsWith(prefix)) {
      return tr('{kind}: {title}',
          {'kind': k.displayName, 'title': saved.substring(prefix.length)});
    }
  }
  return switch (saved) {
    'Head pat' => tr('Head pat'),
    'Squat' => tr('Squat'),
    'Arm raise' => tr('Arm raise'),
    'Fall alert — user said OK' => tr('Fall alert — user said OK'),
    'Fall alert — no answer' => tr('Fall alert — no answer'),
    'Doctor visit booked' => tr('Doctor visit booked'),
    'Doctor visit moved' => tr('Doctor visit moved'),
    'Doctor visit cancelled' => tr('Doctor visit cancelled'),
    _ => saved,
  };
}

class LogPage extends ConsumerWidget {
  const LogPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(logViewProvider);
    final events = ref.watch(logEventsProvider);
    final ctrl = ref.read(logViewProvider.notifier);
    final list = events.value ?? const <DetectionEvent>[];
    final summary = LogSummary(list);

    return PageScaffold(
      title: tr('My day'),
      header: GradientHeader(
        title: view.span == LogSpan.day ? tr('Your day') : tr('Your week'),
        subtitle: _rangeText(view),
        accent: EggColors.log,
        mood: summary.falls > 0
            ? EggMood.surprised
            : (list.isEmpty ? EggMood.sleepy : EggMood.happy),
      ),
      children: [
        SegmentedButton<LogSpan>(
          style: SegmentedButton.styleFrom(
            minimumSize: const Size(0, 58),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          segments: [
            ButtonSegment(
                value: LogSpan.day, icon: const Icon(Icons.today_rounded), label: Text(tr('Day'))),
            ButtonSegment(
                value: LogSpan.week,
                icon: const Icon(Icons.date_range_rounded),
                label: Text(tr('Week'))),
          ],
          selected: {view.span},
          onSelectionChanged: (s) => ctrl.setSpan(s.first),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            IconButton.filledTonal(
              iconSize: 32,
              padding: const EdgeInsets.all(12),
              tooltip: tr('Earlier'),
              onPressed: () => ctrl.shift(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                _rangeText(view),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton.filledTonal(
              iconSize: 32,
              padding: const EdgeInsets.all(12),
              tooltip: tr('Later'),
              onPressed: view.isCurrent ? null : () => ctrl.shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SummaryGrid(summary: summary),
        const SizedBox(height: 22),
        SectionTitle(view.span == LogSpan.day ? tr('Through the day') : tr('Day by day'),
            color: EggColors.log),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 20, 16, 12),
            child: Column(
              children: [
                SizedBox(height: 220, child: _ActivityChart(events: list, view: view)),
                const SizedBox(height: 12),
                const _Legend(),
              ],
            ),
          ),
        ),
        if (summary.moods.isNotEmpty) ...[
          const SizedBox(height: 22),
          SectionTitle(tr('Moods'), color: EggColors.log),
          _MoodChart(moods: summary.moods),
        ],
        const SizedBox(height: 22),
        SectionTitle(tr('Timeline'), color: EggColors.log),
        if (events.isLoading && list.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (list.isEmpty)
          const _EmptyLog()
        else
          _Timeline(events: list, showDate: view.span == LogSpan.week),
        const SizedBox(height: 18),
        if (list.isNotEmpty)
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: () => _confirmClear(context, ref),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(tr('Clear my whole log')),
            ),
          ),
      ],
    );
  }

  static String _rangeText(LogView v) {
    if (v.span == LogSpan.day) {
      final today = DateTime.now();
      if (v.anchor.year == today.year &&
          v.anchor.month == today.month &&
          v.anchor.day == today.day) {
        return tr('Today, {date}', {'date': DateFormat('d MMMM').format(v.anchor)});
      }
      return DateFormat('EEEE d MMMM').format(v.anchor);
    }
    final last = v.end.subtract(const Duration(days: 1));
    return '${DateFormat('d MMM').format(v.start)} – ${DateFormat('d MMM').format(last)}';
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Clear your log?')),
        content: Text(tr('This deletes every saved event on this phone. It can\'t be undone.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Keep'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Delete all'))),
        ],
      ),
    );
    if (ok != true) return;
    final user = ref.read(authControllerProvider).value;
    if (user != null) await ref.read(eventRepositoryProvider).clear(user.id);
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});
  final LogSummary summary;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _Stat(EventType.exercise, tr('Exercise reps'), '${summary.reps}'),
      _Stat(EventType.mood, tr('Main mood'),
          summary.topMood == null ? '—' : shownEventLabel(summary.topMood!)),
      _Stat(EventType.touch, tr('Head pats'), '${summary.pats}'),
      _Stat(EventType.activity, tr('Activities'), '${summary.activities}'),
      if (summary.falls > 0) _Stat(EventType.fall, tr('Fall alerts'), '${summary.falls}'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: tiles,
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.type, this.label, this.value);
  final EventType type;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = type.color;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.withValues(alpha: dark ? 0.35 : 0.22), c.withValues(alpha: dark ? 0.15 : 0.08)],
        ),
        border: Border.all(color: c.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(type.icon, color: c, size: 30),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          ),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart({required this.events, required this.view});
  final List<DetectionEvent> events;
  final LogView view;

  @override
  Widget build(BuildContext context) {
    final buckets = bucketEvents(events, view);
    final theme = Theme.of(context);
    final day = view.span == LogSpan.day;
    var maxY = 0;
    for (final b in buckets) {
      final total = b.values.fold(0, (a, x) => a + x);
      if (total > maxY) maxY = total;
    }
    final top = maxY == 0 ? 4.0 : (maxY * 1.2).ceilToDouble();

    return BarChart(
      BarChartData(
        maxY: top,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: (top / 4).clamp(1, double.infinity),
          getDrawingHorizontalLine: (_) =>
              FlLine(color: theme.colorScheme.outlineVariant, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              interval: (top / 4).clamp(1, double.infinity),
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(v.toInt().toString(), style: const TextStyle(fontSize: 14)),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                String text;
                if (day) {
                  if (i % 6 != 0) return const SizedBox.shrink();
                  text = tr('{hour}h', {'hour': i.toString().padLeft(2, '0')});
                } else {
                  text = DateFormat('E').format(view.start.add(Duration(days: i)));
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(text,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              tr('{n} events', {'n': rod.toY.toInt()}),
              const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(x: i, barRods: [_rod(buckets[i], day)]),
        ],
      ),
    );
  }

  BarChartRodData _rod(Map<EventType, int> b, bool day) {
    var y = 0.0;
    final stack = <BarChartRodStackItem>[];
    for (final t in EventType.values) {
      final n = b[t] ?? 0;
      if (n == 0) continue;
      stack.add(BarChartRodStackItem(y, y + n, t.color));
      y += n;
    }
    return BarChartRodData(
      toY: y,
      width: day ? 8 : 26,
      rodStackItems: stack,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(day ? 3 : 8),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final t in EventType.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: t.color, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 6),
              Text(t.displayName, style: const TextStyle(fontSize: 15)),
            ],
          ),
      ],
    );
  }
}

class _MoodChart extends StatelessWidget {
  const _MoodChart({required this.moods});
  final Map<String, int> moods;

  static const _colors = {
    'Happy': EggColors.leaf,
    'Calm': EggColors.sky,
    'Sleepy': EggColors.lavender,
    'A bit down': EggColors.coral,
  };

  @override
  Widget build(BuildContext context) {
    final total = moods.values.fold(0, (a, b) => a + b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            SizedBox(
              width: 140,
              height: 140,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 30,
                  sections: [
                    for (final e in moods.entries)
                      PieChartSectionData(
                        value: e.value.toDouble(),
                        color: _colors[e.key] ?? EggColors.yolk,
                        radius: 36,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final e in moods.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: _colors[e.key] ?? EggColors.yolk,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('${shownEventLabel(e.key)}  ${(e.value * 100 / total).round()}%',
                                style: const TextStyle(fontSize: 18)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.events, required this.showDate});
  final List<DetectionEvent> events;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = events.take(150).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < shown.length; i++)
              _TimelineRow(
                event: shown[i],
                showDate: showDate,
                isLast: i == shown.length - 1,
              ),
            if (events.length > shown.length)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(tr('+ {n} older events', {'n': events.length - shown.length}),
                    style: theme.textTheme.bodyMedium),
              ),
          ],
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.event, required this.showDate, required this.isLast});
  final DetectionEvent event;
  final bool showDate;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = event.type.color;
    final time = DateFormat(showDate ? 'E HH:mm' : 'HH:mm').format(event.createdAt);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 84,
            child: Padding(
              padding: const EdgeInsets.only(top: 14, left: 14),
              child: Text(time,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          SizedBox(
            width: 44,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  child: Icon(event.type.icon, color: Colors.white, size: 20),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 3, color: c.withValues(alpha: 0.3)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 14, right: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shownEventText(event), style: theme.textTheme.titleMedium),
                  Text(
                    tr('{type} · {percent}% sure',
                        {'type': event.type.displayName, 'percent': (event.confidence * 100).round()}),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLog extends StatelessWidget {
  const _EmptyLog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const EggMascot(mood: EggMood.sleepy, size: 80),
            const SizedBox(height: 12),
            Text(tr('Nothing here yet'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              tr('Exercise, play a game or pat the robot — it all shows up here.'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
