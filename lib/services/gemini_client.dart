import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Minimal client for the Gemini API's `generateContent` REST endpoint.
///
/// Replaces the deprecated `google_generative_ai` package. Requests are the
/// same ones that package sent, made directly with the user's own API key.
class GeminiClient {
  GeminiClient({required this.apiKey, required this.model, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final String apiKey;
  final String model;
  final http.Client _http;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta/models';
  static const _timeout = Duration(seconds: 90);

  /// Sends [parts] (from [text] and [image]) and returns the first
  /// candidate's text, or null if the reply had none.
  /// Throws [GeminiApiException] for an error reply.
  Future<String?> generate(List<Map<String, Object?>> parts, {Map<String, Object?>? generationConfig}) async {
    final body = <String, Object?>{
      'contents': [
        {'role': 'user', 'parts': parts},
      ],
      'generationConfig': ?generationConfig,
    };
    final watch = Stopwatch()..start();
    final response = await _http
        .post(
          Uri.parse('$_base/${Uri.encodeComponent(model)}:generateContent'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    final decoded = _decode(response.body);
    if (response.statusCode != 200) {
      final error = decoded?['error'];
      final message = error is Map ? '${error['message'] ?? ''}' : response.body;
      final status = error is Map ? '${error['status'] ?? ''}' : '';
      throw GeminiApiException(response.statusCode, status, message);
    }
    if (kDebugMode) {
      final usage = decoded?['usageMetadata'];
      debugPrint('AI-Scan timing: $model answered in ${watch.elapsedMilliseconds} ms'
          '${usage is Map ? ' (tokens: ${usage['promptTokenCount']} in, ${usage['thoughtsTokenCount'] ?? 0} thinking, ${usage['candidatesTokenCount']} out)' : ''}');
    }
    return textOf(decoded);
  }

  /// The joined text parts of the first candidate in a `generateContent` reply.
  static String? textOf(Map<String, dynamic>? reply) {
    final candidates = reply?['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final content = (candidates.first as Map?)?['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) return null;
    final text = parts
        .whereType<Map>()
        .where((p) => p['thought'] != true)
        .map((p) => p['text'])
        .whereType<String>()
        .join();
    return text.isEmpty ? null : text;
  }

  static Map<String, dynamic>? _decode(String body) {
    try {
      final d = jsonDecode(body);
      return d is Map<String, dynamic> ? d : null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?> text(String text) => {'text': text};

  static Map<String, Object?> image(String mimeType, Uint8List bytes) => {
        'inlineData': {'mimeType': mimeType, 'data': base64Encode(bytes)},
      };
}

/// An error reply from the Gemini API, e.g. 400 INVALID_ARGUMENT.
class GeminiApiException implements Exception {
  GeminiApiException(this.statusCode, this.status, this.message);

  final int statusCode;
  final String status;
  final String message;

  @override
  String toString() => 'GeminiApiException($statusCode $status): $message';
}

/// Response schema in the API's OpenAPI-style format.
class GeminiSchema {
  GeminiSchema._();

  static Map<String, Object?> object(Map<String, Map<String, Object?>> properties, {List<String> required = const []}) =>
      {'type': 'OBJECT', 'properties': properties, if (required.isNotEmpty) 'required': required};

  static Map<String, Object?> enumString(List<String> values, {String? description, bool nullable = false}) =>
      {'type': 'STRING', 'format': 'enum', 'enum': values, ..._common(description, nullable)};

  static Map<String, Object?> string({String? description, bool nullable = false}) =>
      {'type': 'STRING', ..._common(description, nullable)};

  static Map<String, Object?> number({String? description, bool nullable = false}) =>
      {'type': 'NUMBER', ..._common(description, nullable)};

  static Map<String, Object?> integer({String? description, bool nullable = false}) =>
      {'type': 'INTEGER', ..._common(description, nullable)};

  static Map<String, Object?> _common(String? description, bool nullable) => {
        'description': ?description,
        if (nullable) 'nullable': true,
      };
}
