import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/i18n.dart';

class GeminiException implements Exception {
  const GeminiException(this.userMessage, [this.detail]);
  final String userMessage;
  final String? detail;
  @override
  String toString() => 'GeminiException: $userMessage ${detail ?? ''}';
}

/// Minimal Gemini REST client (free tier, API key from env/.env).
/// TESTING ONLY: the key is bundled into the APK.
class GeminiClient {
  GeminiClient({required this.apiKey, required this.model, http.Client? client})
      : _http = client ?? http.Client();

  final String apiKey;
  final String model;
  final http.Client _http;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta/models';

  Future<String> generate(String prompt,
      {bool json = false, double temperature = 0.9}) async {
    final uri = Uri.parse('$_base/$model:generateContent');
    final body = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ],
        }
      ],
      'generationConfig': {
        'temperature': temperature,
        // Generous: "thinking" models spend part of this budget before answering.
        'maxOutputTokens': 8192,
        if (json) 'responseMimeType': 'application/json',
      },
    };
    http.Response resp;
    try {
      resp = await _http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } on SocketException catch (e) {
      throw GeminiException(tr('No internet connection'), e.message);
    } on TimeoutException {
      throw GeminiException(tr('The AI took too long to answer'));
    } on http.ClientException catch (e) {
      throw GeminiException(tr('No internet connection'), e.message);
    }

    if (resp.statusCode != 200) {
      final msg = switch (resp.statusCode) {
        400 || 401 || 403 => tr('The Gemini API key was not accepted'),
        404 => tr('Gemini model "{model}" was not found', {'model': model}),
        429 => tr('The free AI limit was reached for now'),
        _ => tr('The AI service had a problem ({code})', {'code': resp.statusCode}),
      };
      throw GeminiException(msg, resp.body.length > 300 ? resp.body.substring(0, 300) : resp.body);
    }

    final data = jsonDecode(resp.body);
    final text = (((data['candidates'] as List?)?.firstOrNull as Map?)?['content']
            as Map?)?['parts'] as List?;
    final out = text
        ?.whereType<Map>()
        .map((p) => p['text'])
        .whereType<String>()
        .join();
    if (out == null || out.trim().isEmpty) {
      throw GeminiException(tr('The AI gave an empty answer'));
    }
    return out;
  }
}

/// Null when no key is configured → the app uses the offline bank.
final geminiClientProvider = Provider<GeminiClient?>((ref) {
  // Never on the web: the key would be visible to anyone with the link.
  if (kIsWeb) return null;
  final env = dotenv.isInitialized ? dotenv.env : const <String, String>{};
  final key = env['GEMINI_API_KEY']?.trim() ?? '';
  if (key.isEmpty) return null;
  final model = (env['GEMINI_MODEL']?.trim().isNotEmpty ?? false)
      ? env['GEMINI_MODEL']!.trim()
      : 'gemini-2.5-flash';
  return GeminiClient(apiKey: key, model: model);
});
