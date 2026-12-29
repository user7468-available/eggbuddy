import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/decor.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

/// Past 60 days of one doctor's visits.
final doctorHistoryProvider = FutureProvider.autoDispose.family<List<Appointment>, String>((ref, doctorId) {
  ref.watch(clinicSessionProvider);
  final now = DateTime.now();
  return ref.watch(clinicApiProvider)!.appointments(
        doctorId: doctorId,
        from: bangkokDayStart(now.subtract(const Duration(days: 60))),
        to: now,
      );
});

enum _Filter { all, completed, noShow, cancelled }

/// Read-only history grouped by day, with this month's counts.
class HistoryView extends ConsumerStatefulWidget {
  const HistoryView({super.key, required this.doctor});
  final Doctor doctor;

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView> {
  _Filter _filter = _Filter.all;

  bool _match(Appointment a) => switch (_filter) {
        _Filter.all => true,
        _Filter.completed => a.status == AppointmentStatus.completed,
        _Filter.noShow => a.status == AppointmentStatus.noShow,
        _Filter.cancelled => a.status.isCancelled,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = ref.watch(doctorHistoryProvider(widget.doctor.id));
    return AsyncBody(
      list,
      onRetry: () => ref.invalidate(doctorHistoryProvider(widget.doctor.id)),
      data: (items) {
        final now = toBangkok(DateTime.now());
        final month = items.where((a) {
          final b = toBangkok(a.start);
          return b.year == now.year && b.month == now.month;
        }).toList();
        final visits = month.where((a) => a.status == AppointmentStatus.completed).length;
        final noShows = month.where((a) => a.status == AppointmentStatus.noShow).length;
        final cancelled = month.where((a) => a.status.isCancelled).length;
        final pct = visits + noShows == 0 ? 0 : (noShows * 100 / (visits + noShows)).round();
        final shown = items.where(_match).toList()..sort((a, b) => b.start.compareTo(a.start));
        final byDay = <DateTime, List<Appointment>>{};
        for (final a in shown) {
          (byDay[bangkokDate(a.start)] ??= []).add(a);
        }

        Widget chip(_Filter f, String label) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label, style: const TextStyle(fontSize: 16)),
                selected: _filter == f,
                selectedColor: EggColors.visits.withValues(alpha: 0.22),
                onSelected: (_) => setState(() => _filter = f),
              ),
            );

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              chip(_Filter.all, tr('All')),
              chip(_Filter.completed, tr('Completed')),
              chip(_Filter.noShow, tr('No-show')),
              chip(_Filter.cancelled, tr('Cancelled')),
            ]),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            StatusPill(label: tr('{n} visits this month', {'n': visits}), color: EggColors.leaf),
            StatusPill(label: tr('{n}% no-show', {'n': pct}), color: const Color(0xFFD32F2F)),
            StatusPill(label: tr('{n} cancelled', {'n': cancelled}), color: greyWarning),
          ]),
          const SizedBox(height: 14),
          if (shown.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(tr('Nothing here yet.'))),
          for (final e in byDay.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: Text(fmtDay(e.value.first.start), style: theme.textTheme.titleMedium),
            ),
            for (final a in e.value)
              ClinicCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  Text(fmtTime(a.start), style: theme.textTheme.titleMedium),
                  const SizedBox(width: 14),
                  Expanded(child: Text(a.shortPatientName, style: theme.textTheme.bodyLarge)),
                  StatusChip(a.status),
                ]),
              ),
          ],
        ]);
      },
    );
  }
}
