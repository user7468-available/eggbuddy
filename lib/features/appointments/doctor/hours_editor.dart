import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../booking_rules.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

/// Weekly hours and visit length of one doctor (the doctor, or an admin).
class HoursEditor extends ConsumerStatefulWidget {
  const HoursEditor({super.key, required this.doctor});
  final Doctor doctor;

  @override
  ConsumerState<HoursEditor> createState() => _HoursEditorState();
}

class _HoursEditorState extends ConsumerState<HoursEditor> {
  List<WorkingPeriod>? _hours;
  late int _minutes = widget.doctor.slotMinutes;
  bool _saving = false;

  static String _weekday(int w) =>
      DateFormat('EEEE', appLanguage.code).format(DateTime.utc(2024, 1, w)); // 1 Jan 2024 was a Monday

  Future<TimeOfDay?> _pick(int minute) => showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
      );

  Future<void> _edit(int index, {required bool start}) async {
    final h = _hours![index];
    final t = await _pick(start ? h.startMinute : h.endMinute);
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    setState(() => _hours![index] = start ? h.copyWith(startMinute: m) : h.copyWith(endMinute: m));
  }

  void _toggleDay(int w, bool on) => setState(() {
        if (on) {
          _hours!.add(WorkingPeriod(weekday: w, startMinute: 9 * 60, endMinute: 12 * 60));
        } else {
          _hours!.removeWhere((h) => h.weekday == w);
        }
      });

  void _addPeriod(int w) => setState(() {
        final day = _hours!.where((h) => h.weekday == w).toList();
        final from = day.isEmpty ? 9 * 60 : day.map((h) => h.endMinute).reduce((a, b) => a > b ? a : b) + 60;
        final start = from.clamp(0, 22 * 60);
        _hours!.add(WorkingPeriod(weekday: w, startMinute: start, endMinute: (start + 180).clamp(start + 30, 24 * 60)));
      });

  Future<void> _save() async {
    final err = validateHours(_hours!);
    if (err != null) {
      showClinicMessage(context, err);
      return;
    }
    setState(() => _saving = true);
    final api = ref.read(clinicApiProvider)!;
    final ok = await runClinicAction(context, () => api.saveWorkingHours(widget.doctor.id, _hours!, _minutes),
        done: tr('Hours saved. Existing bookings stay as they are.'));
    if (mounted) setState(() => _saving = false);
    if (ok) {
      ref.invalidate(myDoctorProvider);
      ref.invalidate(doctorsProvider);
      ref.invalidate(allDoctorsProvider);
      ref.invalidate(workingHoursProvider(widget.doctor.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_hours == null) {
      final loaded = ref.watch(workingHoursProvider(widget.doctor.id));
      return AsyncBody(
        loaded,
        onRetry: () => ref.invalidate(workingHoursProvider(widget.doctor.id)),
        data: (h) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _hours == null) setState(() => _hours = [...h]);
          });
          return const ClinicLoading();
        },
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(tr('Visit length'), style: theme.textTheme.titleMedium)),
        DropdownButton<int>(
          value: _minutes,
          style: theme.textTheme.titleMedium,
          items: [
            for (final m in const [10, 15, 20, 30]) DropdownMenuItem(value: m, child: Text(tr('{n} minutes', {'n': m}))),
          ],
          onChanged: (v) => setState(() => _minutes = v ?? _minutes),
        ),
      ]),
      const SizedBox(height: 8),
      for (var w = 1; w <= 7; w++) _day(theme, w),
      Text(tr('Changes only affect new bookings. Existing bookings stay.'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 14),
      FilledButton.icon(
        key: const Key('save-hours'),
        onPressed: _saving ? null : _save,
        icon: const Icon(Icons.save_rounded),
        label: Text(tr('Save hours')),
      ),
    ]);
  }

  Widget _day(ThemeData theme, int w) {
    final idx = [for (var i = 0; i < _hours!.length; i++) if (_hours![i].weekday == w) i]
      ..sort((a, b) => _hours![a].startMinute.compareTo(_hours![b].startMinute));
    final on = idx.isNotEmpty;
    final n = slotsPerDay(_hours!, w, _minutes);
    return ClinicCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_weekday(w), style: theme.textTheme.titleMedium),
              Text(on ? tr('{n} visits', {'n': n}) : tr('Day off'), style: theme.textTheme.bodySmall),
            ]),
          ),
          Switch(value: on, onChanged: (v) => _toggleDay(w, v)),
        ]),
        for (final i in idx)
          Row(children: [
            TextButton(onPressed: () => _edit(i, start: true), child: Text(clock(_hours![i].startMinute))),
            const Text('–'),
            TextButton(onPressed: () => _edit(i, start: false), child: Text(clock(_hours![i].endMinute))),
            const Spacer(),
            IconButton(
              tooltip: tr('Remove'),
              onPressed: () => setState(() => _hours!.removeAt(i)),
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
          ]),
        if (on)
          TextButton.icon(
            onPressed: () => _addPeriod(w),
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('Add a period')),
          ),
      ]),
    );
  }
}
