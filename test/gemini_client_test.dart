import 'dart:convert';
import 'dart:typed_data';

import 'package:field_expense_manager/services/gemini_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sends the key in a header and the parts, and reads the reply text', () async {
    late http.Request sent;
    final client = GeminiClient(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      httpClient: MockClient((req) async {
        sent = req;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'thinking', 'thought': true},
                    {'text': '{"head":'},
                    {'text': '"Travel"}'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final text = await client.generate(
      [GeminiClient.text('hi'), GeminiClient.image('image/jpeg', Uint8List.fromList([1, 2]))],
      generationConfig: {'responseMimeType': 'application/json'},
    );
    expect(text, '{"head":"Travel"}');
    expect(sent.url.path, '/v1beta/models/gemini-2.5-flash:generateContent');
    expect(sent.url.query, isEmpty);
    expect(sent.headers['x-goog-api-key'], 'test-key');
    final body = jsonDecode(sent.body) as Map<String, dynamic>;
    final parts = body['contents'][0]['parts'] as List;
    expect(parts[0], {'text': 'hi'});
    expect(parts[1]['inlineData'], {'mimeType': 'image/jpeg', 'data': base64Encode([1, 2])});
    expect(body['generationConfig'], {'responseMimeType': 'application/json'});
  });

  test('error replies throw with code, status and message', () async {
    final client = GeminiClient(
      apiKey: 'bad',
      model: 'm',
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {'code': 400, 'status': 'INVALID_ARGUMENT', 'message': 'API key not valid.'},
            }),
            400,
          )),
    );
    await expectLater(
      client.generate([GeminiClient.text('Ping')]),
      throwsA(isA<GeminiApiException>()
          .having((e) => e.toString(), 'text', allOf(contains('400'), contains('API key not valid')))),
    );
  });

  test('schema helpers build the API format', () {
    expect(GeminiSchema.enumString(['A', 'B'], nullable: true), {
      'type': 'STRING',
      'format': 'enum',
      'enum': ['A', 'B'],
      'nullable': true,
    });
    expect(GeminiSchema.object({'x': GeminiSchema.integer()}, required: ['x']), {
      'type': 'OBJECT',
      'properties': {
        'x': {'type': 'INTEGER'},
      },
      'required': ['x'],
    });
  });
}
