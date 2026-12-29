import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/event_logger.dart';
import '../../data/models/detection_event.dart';
import '../log/log_page.dart' show shownEventLabel;
import 'clinic_time.dart';
import 'models.dart';

/// Writes a booking change to My day. The label is stored in English; the
/// doctor's names and the time go in meta so the row can be shown in the
/// current language later.
Future<void> logVisit(WidgetRef ref, String label, Doctor? doctor, DateTime start) =>
    ref.read(eventLoggerProvider).log(EventType.visit, label, meta: {
      'doctor_th': doctor?.nameTh,
      'doctor_en': doctor?.nameEn,
      'start': start.toUtc().toIso8601String(),
    });

/// "Doctor visit booked: Dr. Anan Chaiyaporn, Wed 30 Dec · 10:30".
String shownEventText(DetectionEvent e) {
  final title = shownEventLabel(e.label);
  if (e.type != EventType.visit) return title;
  final en = e.meta['doctor_en'] as String?;
  final th = e.meta['doctor_th'] as String?;
  final start = DateTime.tryParse(e.meta['start'] as String? ?? '');
  final parts = [
    if (en != null || th != null) pickName(th ?? en!, en ?? th!),
    if (start != null) '${fmtDay(start)} ${fmtTime(start)}',
  ];
  return parts.isEmpty ? title : '$title: ${parts.join(', ')}';
}
