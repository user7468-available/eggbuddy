import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n.dart';
import '../clinic_api.dart';
import '../clinic_providers.dart';
import '../clinic_time.dart';
import '../models.dart';
import '../widgets/clinic_widgets.dart';

final blocksProvider = FutureProvider.autoDispose.family<List<TimeBlock>, String>((ref, doctorId) {
  ref.watch(clinicSessionProvider);
  return ref.watch(clinicApiProvider)!.blocks(doctorId);
});

/// Days off and blocked hours. Bookings inside are cancelled with the
/// reason, and each patient is offered the next 3 free times.
class BlockTimeView extends ConsumerStatefulWidget {
  const BlockTimeView({super.key, required this.doctor});
  final Doctor doctor;

  @override
  ConsumerState<BlockTimeView> createState() => _BlockTimeViewState();
}

class _BlockTimeViewState extends ConsumerState<BlockTimeView> {
  DateTimeRange? _days;
  bool _wholeDay = true;
  TimeOfDay _from = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _to = const TimeOfDay(hour: 12, minute: 0);
  final _reason = TextEditingController();
  int? _affected;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  (DateTime, DateTime)? get _range {
    final d = _days;
    if (d == null) return null;
    final s = d.start, e = d.end;
    if (_wholeDay) {
      return (fromBangkok(s.year, s.month, s.day), fromBangkok(e.year, e.month, e.day).add(const Duration(days: 1)));
    }
    final start = fromBangkok(s.year, s.month, s.day, _from.hour, _from.minute);
    final end = fromBangkok(e.year, e.month, e.day, _to.hour, _to.minute);
    return end.isAfter(start) ? (start, end) : null;
  }

  Future<void> _recount() async {
    final r = _range;
    setState(() => _affected = null);
    if (r == null) return;
    try {
      final n = await ref.read(clinicApiProvider)!.countBookingsInRange(widget.doctor.id, r.$1, r.$2);
      if (mounted) setState(() => _affected = n);
    } catch (_) {}
  }

  Future<void> _pickDays() async {
    final today = toBangkok(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 1, today.month, today.day),
      initialDateRange: _days,
      helpText: tr('Choose the days'),
    );
    if (picked == null) return;
    setState(() => _days = picked);
    await _recount();
  }

  Future<void> _pickTime(bool from) async {
    final t = await showTimePicker(
      context: context,
      initialTime: from ? _from : _to,
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    setState(() => from ? _from = t : _to = t);
    await _recount();
  }

  Future<void> _block() async {
    final r = _range;
    if (r == null || _reason.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final api = ref.read(clinicApiProvider)!;
    try {
      final n = await api.blockTime(widget.doctor.id, r.$1, r.$2, _reason.text.trim());
      if (!mounted) return;
      showClinicMessage(context, n == 0
          ? tr('Time blocked.')
          : tr('Time blocked. {n} patients were told and offered new times.', {'n': n}));
      setState(() {
        _days = null;
        _affected = null;
        _reason.clear();
      });
      ref.invalidate(blocksProvider(widget.doctor.id));
    } on ClinicException catch (e) {
      if (mounted) showClinicMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = ref.watch(blocksProvider(widget.doctor.id));
    final d = _days;
    final daysText = d == null
        ? tr('Choose the days')
        : d.start == d.end
            ? fmtDayYear(fromBangkok(d.start.year, d.start.month, d.start.day, 12))
            : '${fmtDay(fromBangkok(d.start.year, d.start.month, d.start.day, 12))} – ${fmtDayYear(fromBangkok(d.end.year, d.end.month, d.end.day, 12))}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      OutlinedButton.icon(
        key: const Key('block-days'),
        onPressed: _pickDays,
        icon: const Icon(Icons.date_range_rounded),
        label: Text(daysText),
      ),
      const SizedBox(height: 12),
      SegmentedButton<bool>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(minimumSize: const Size(0, 56)),
        segments: [
          ButtonSegment(value: true, label: Text(tr('Whole day'))),
          ButtonSegment(value: false, label: Text(tr('Part of day'))),
        ],
        selected: {_wholeDay},
        onSelectionChanged: (s) {
          setState(() => _wholeDay = s.first);
          _recount();
        },
      ),
      if (!_wholeDay) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _pickTime(true), child: Text(tr('From {time}', {'time': _fmt(_from)})))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton(onPressed: () => _pickTime(false), child: Text(tr('To {time}', {'time': _fmt(_to)})))),
        ]),
      ],
      const SizedBox(height: 12),
      TextField(
        key: const Key('block-reason'),
        controller: _reason,
        maxLength: 200,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: tr('Reason (patients see this)')),
      ),
      if (_affected != null && _affected! > 0)
        ClinicCard(
          color: greyWarning,
          child: Row(children: [
            const IconCircle(Icons.warning_rounded, color: greyWarning, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  tr('{n} patients are booked in this time. They will be told and offered the next 3 free times.',
                      {'n': _affected}),
                  style: theme.textTheme.bodyMedium),
            ),
          ]),
        ),
      FilledButton.icon(
        key: const Key('block-confirm'),
        onPressed: _busy || _range == null || _reason.text.trim().isEmpty ? null : _block,
        icon: const Icon(Icons.block_rounded),
        label: Text(_affected != null && _affected! > 0 ? tr('Block and tell patients') : tr('Block time')),
      ),
      const SizedBox(height: 24),
      Text(tr('Upcoming blocks'), style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      AsyncBody(
        blocks,
        onRetry: () => ref.invalidate(blocksProvider(widget.doctor.id)),
        data: (list) => list.isEmpty
            ? Text(tr('No blocked time.'))
            : Column(children: [
                for (final b in list)
                  ClinicCard(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${fmtWhen(b.start)} – ${fmtWhen(b.end)}', style: theme.textTheme.titleMedium),
                          if (b.reason.isNotEmpty) Text(b.reason, style: theme.textTheme.bodyMedium),
                        ]),
                      ),
                      TextButton(
                        onPressed: () async {
                          if (await runClinicAction(context, () => ref.read(clinicApiProvider)!.removeBlock(b.id))) {
                            ref.invalidate(blocksProvider(widget.doctor.id));
                          }
                        },
                        child: Text(tr('Remove')),
                      ),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}
