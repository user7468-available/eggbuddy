import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../booking_rules.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';
import 'confirm_booking_page.dart';

/// A doctor's free times for the booking window, one day at a time.
/// The full grid comes from the doctor's hours (generateSlots); times that
/// are not in the clinic's free list are shown crossed out.
class DoctorTimesPage extends ConsumerStatefulWidget {
  const DoctorTimesPage({super.key, required this.doctor, this.rescheduling});
  final Doctor doctor;

  /// Set when moving an existing visit to a new time.
  final Appointment? rescheduling;

  @override
  ConsumerState<DoctorTimesPage> createState() => _DoctorTimesPageState();
}

class _DoctorTimesPageState extends ConsumerState<DoctorTimesPage> {
  DateTime? _day;
  Slot? _picked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = widget.doctor;
    final free = ref.watch(freeSlotsProvider(d.id));
    final hours = ref.watch(workingHoursProvider(d.id));
    final settings = ref.watch(clinicSettingsProvider).value ?? const ClinicSettings();

    return ClinicScaffold(
      title: widget.rescheduling == null ? tr('Choose a time') : tr('Choose a new time'),
      onRefresh: () async {
        ref.invalidate(freeSlotsProvider(d.id));
        ref.invalidate(workingHoursProvider(d.id));
      },
      body: [
        Row(children: [
          InitialsAvatar(d.initials),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, style: theme.textTheme.titleLarge),
              Text(tr('{department} · {n} min visits', {'department': d.department?.name ?? '', 'n': d.slotMinutes}),
                  style: theme.textTheme.bodyMedium),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        AsyncBody(
          free,
          onRetry: () => ref.invalidate(freeSlotsProvider(d.id)),
          data: (freeList) {
            final now = DateTime.now();
            final today = bangkokDate(now);
            final last = today.add(Duration(days: settings.bookingWindowDays));
            final grid = generateSlots(
              hours: hours.value ?? const [],
              slotMinutes: d.slotMinutes,
              fromDate: today,
              toDate: last,
              now: now,
              windowDays: settings.bookingWindowDays,
            );
            final freeSet = freeList.toSet();
            final byDay = slotsByDay([...grid, ...freeList.where((s) => !grid.contains(s))]..sort((a, b) => a.start.compareTo(b.start)));
            final freeByDay = slotsByDay(freeList);
            final days = [for (var x = today; !x.isAfter(last); x = x.add(const Duration(days: 1))) x];
            final firstFree = days.firstWhere((x) => freeByDay[x]?.isNotEmpty ?? false, orElse: () => today);
            final day = _day ?? firstFree;
            final slots = byDay[day] ?? const <Slot>[];
            final morning = slots.where((s) => toBangkok(s.start).hour < 12).toList();
            final afternoon = slots.where((s) => toBangkok(s.start).hour >= 12).toList();

            Widget times(String title, List<Slot> list) => list.isEmpty
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 8),
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final s in list)
                        _TimeChip(
                          slot: s,
                          free: freeSet.contains(s),
                          picked: _picked == s,
                          onTap: () => setState(() => _picked = s),
                        ),
                    ]),
                  ]);

            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(DateFormat('MMMM y', appLanguage.code).format(day), style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  key: const Key('day-strip'),
                  scrollDirection: Axis.horizontal,
                  itemCount: days.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final x = days[i];
                    final n = freeByDay[x]?.length ?? 0;
                    final off = (byDay[x] ?? const []).isEmpty;
                    return _DayTile(
                      day: x,
                      selected: x == day,
                      note: off ? tr('Off') : n == 0 ? tr('Full') : null,
                      enabled: !off,
                      onTap: () => setState(() {
                        _day = x;
                        _picked = null;
                      }),
                    );
                  },
                ),
              ),
              if (slots.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(tr('The doctor does not work on this day.'), textAlign: TextAlign.center),
                ),
              times(tr('Morning'), morning),
              times(tr('Afternoon'), afternoon),
              const SizedBox(height: 14),
              Text(tr('All times are Bangkok time. Crossed-out times are already taken.'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('times-continue'),
                onPressed: _picked == null
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ConfirmBookingPage(
                            doctor: d,
                            slot: _picked!,
                            rescheduling: widget.rescheduling,
                          ),
                        )),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(_picked == null
                    ? tr('Pick a time')
                    : tr('Continue · {when}', {'when': '${fmtDay(_picked!.start)}, ${fmtTime(_picked!.start)}'})),
              ),
            ]);
          },
        ),
      ],
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.day, required this.selected, required this.enabled, required this.onTap, this.note});
  final DateTime day;
  final bool selected;
  final bool enabled;
  final String? note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected ? Colors.white : enabled ? theme.colorScheme.onSurface : theme.disabledColor;
    return Material(
      color: selected ? EggColors.visits : enabled ? theme.colorScheme.surfaceContainerLow : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 70,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(DateFormat('EEE', appLanguage.code).format(day), style: TextStyle(fontSize: 16, color: fg)),
            Text('${day.day}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: fg)),
            if (note != null) Text(note!, style: TextStyle(fontSize: 13, color: fg)),
          ]),
        ),
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.slot, required this.free, required this.picked, required this.onTap});
  final Slot slot;
  final bool free;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = fmtTime(slot.start);
    return Semantics(
      label: free ? label : tr('{time} taken', {'time': label}),
      button: free,
      child: Material(
        color: picked
            ? EggColors.visits
            : free
                ? EggColors.visits.withValues(alpha: 0.10)
                : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: free ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 56),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: picked ? Colors.white : free ? theme.colorScheme.onSurface : theme.disabledColor,
                decoration: free ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
