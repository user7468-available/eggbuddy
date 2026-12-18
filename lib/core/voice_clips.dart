import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The recorded EggBuddy narrator (ElevenLabs voices, recorded once by
/// `tool/record_voice.py` and shipped inside the app, so it works offline
/// and needs no API key).
///
/// Speech is cut into whole sentences, and only where a word changes
/// (the choices after "Is it", a list after a colon, the answer after "The
/// answer is") into smaller parts, so the voice keeps its natural flow.
/// Each part is one clip. A sentence is spoken with the recorded voice
/// only when every part of it has a clip; otherwise the phone voice reads
/// the whole sentence, so voices are never mixed inside one sentence.
enum NarratorGender {
  female('Female'),
  male('Male');

  const NarratorGender(this.label);
  final String label;
}

/// Splits what is said into the parts that are recorded one by one.
List<String> voiceParts(String text) {
  final clean = text
      .replaceAll('\n', ' ')
      .replaceAll('…', '...')
      .replaceAll(' ', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (clean.isEmpty) return const [];
  final parts = <String>[];
  // Sentences end at . ! ? (optionally followed by a closing quote).
  for (final sentence in clean.split(RegExp(r'(?<=[.!?]["”]?)\s+'))) {
    // "Remember these words: A, B, C" and "Finish the saying: "…""
    final heads = sentence.split(RegExp(r'(?<=:)\s+'));
    for (var i = 0; i < heads.length; i++) {
      final head = heads[i].trim();
      if (head.isEmpty) continue;
      // Lists are cut at each comma: after a colon (unless it is a quote)
      // and the choices in "Is it X, or Y, or Z?". Any other sentence is
      // kept whole, commas and all.
      final isList = (i > 0 && !head.startsWith('"') && !head.startsWith('“')) ||
          head.startsWith('Is it ');
      for (final p in isList ? head.split(RegExp(r',\s+')) : [head]) {
        if (p.trim().isNotEmpty) parts.addAll(_splitLead(p.trim()));
      }
    }
  }
  return parts;
}

/// Lead words recorded once and joined to a separately recorded answer,
/// so "Is it Cow", "or Cow" and "The answer is Cow" share the clip "Cow".
const _leads = ['Is it', 'or', 'The answer is', 'The word is', 'The word was'];

/// Leads joined only to a short label ("Tap 7", "Look for B").
const _shortLeads = ['Tap', 'Look for', 'Now find'];

List<String> _splitLead(String p) {
  for (final lead in _leads) {
    if (p.startsWith('$lead ') && p.length > lead.length + 1) {
      return [lead, p.substring(lead.length + 1)];
    }
  }
  for (final lead in _shortLeads) {
    final rest = p.length > lead.length + 1 ? p.substring(lead.length + 1) : '';
    if (p.startsWith('$lead ') && rest.replaceAll(RegExp(r'[.!?]'), '').length <= 2) {
      return [lead, rest];
    }
  }
  return [p];
}

/// Same key for "Correct!", "correct" and "Correct.".
String voiceKey(String part) => part
    .toLowerCase()
    .replaceAll(RegExp(r'[.!?,:;"“”]+$'), '')
    .replaceAll(RegExp(r'^["“]+'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// File name (without .mp3) of the clip for [part].
String voiceId(String part) =>
    sha1.convert(utf8.encode(voiceKey(part))).toString().substring(0, 12);

/// Which clips are inside the app, per voice.
@immutable
class VoiceLibrary {
  const VoiceLibrary({this.clips = const {}, this.total = 0});

  final Map<NarratorGender, Set<String>> clips;

  /// How many lines there are to record (for "x of y recorded").
  final int total;

  static const manifestAsset = 'assets/voice/manifest.json';
  static const empty = VoiceLibrary();

  int recorded(NarratorGender g) => clips[g]?.length ?? 0;
  bool get hasAny => clips.values.any((s) => s.isNotEmpty);

  /// Every line is recorded in [g]'s voice. Until then the app keeps the
  /// phone voice, so one game never mixes two voices.
  bool complete(NarratorGender g) => total > 0 && recorded(g) >= total;

  /// Asset paths for [text] in [g]'s voice, or null if any part is missing.
  List<String>? assetsFor(String text, NarratorGender g) {
    final have = clips[g];
    if (have == null || have.isEmpty) return null;
    final parts = voiceParts(text);
    if (parts.isEmpty) return null;
    final out = <String>[];
    for (final p in parts) {
      final id = voiceId(p);
      if (!have.contains(id)) return null;
      out.add('voice/${g.name}/$id.mp3');
    }
    return out;
  }

  static VoiceLibrary parse(String json) {
    final m = jsonDecode(json);
    if (m is! Map) return empty;
    final clips = <NarratorGender, Set<String>>{};
    for (final g in NarratorGender.values) {
      final list = m[g.name];
      if (list is List) clips[g] = {for (final v in list) if (v is String) v};
    }
    return VoiceLibrary(clips: clips, total: (m['total'] as num?)?.toInt() ?? 0);
  }

  /// Never throws: no manifest (nothing recorded yet) gives an empty library.
  static Future<VoiceLibrary> load([AssetBundle? bundle]) async {
    try {
      return parse(await (bundle ?? rootBundle).loadString(manifestAsset));
    } catch (_) {
      return empty;
    }
  }
}
