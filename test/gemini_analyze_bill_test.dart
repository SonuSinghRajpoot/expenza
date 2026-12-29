import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import 'package:field_expense_manager/services/gemini_client.dart';
import 'package:field_expense_manager/services/gemini_models.dart';
import 'package:field_expense_manager/services/gemini_service.dart';

const _heads = ['Food', 'Travel'];
const _subHeads = {
  'Food': ['Lunch'],
  'Travel': ['Cab'],
};

void main() {
  late Directory dir;
  final requests = <Map<String, dynamic>>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scan_test');
    requests.clear();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String page(String name, int width) {
    final f = File('${dir.path}/$name')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: width, height: 100)));
    return f.path;
  }

  Future<Map<String, dynamic>?> analyze(List<String> paths, {String? text, Map<String, Object?>? answer, int status = 200}) =>
      GeminiService().analyzeBill(
        apiKey: 'k',
        imagePaths: paths,
        availableHeads: _heads,
        availableSubHeads: _subHeads,
        readText: (_) async => text,
        httpClient: MockClient((req) async {
          requests.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': jsonEncode(answer ?? {'head': 'Food'})},
                    ],
                  },
                },
              ],
            }),
            status,
          );
        }),
      );

  List<dynamic> parts() => requests.single['contents'][0]['parts'] as List;

  test('a photo goes once, with the text read on the phone, even if the answer is incomplete', () async {
    final result = await analyze([page('a.jpg', 200)], text: 'TOTAL 450');
    expect(result, {'head': 'Food'});
    expect(requests, hasLength(1)); // no second request for the missing amount
    expect(parts(), hasLength(2));
    expect(parts().first['text'], contains('TOTAL 450'));
    expect(requests.single['generationConfig']['thinkingConfig'], {'thinkingLevel': 'LOW'});
  });

  Matcher scanError(String text) =>
      throwsA(isA<GeminiScanException>().having((e) => e.message, 'message', contains(text)));

  test('the free limit is explained and not retried', () async {
    await expectLater(analyze([page('a.jpg', 200)], status: 429), scanError('usage limit'));
    expect(requests, hasLength(1));
  });

  test('a dropped connection is tried once more, then explained', () async {
    var calls = 0;
    Future<Map<String, dynamic>?> scan(int failures) {
      calls = 0;
      return GeminiService().analyzeBill(
        apiKey: 'k',
        imagePaths: [page('a.jpg', 200)],
        availableHeads: _heads,
        availableSubHeads: _subHeads,
        readText: (_) async => null,
        httpClient: MockClient((_) async {
          if (++calls <= failures) throw http.ClientException('Connection closed');
          return http.Response(
            jsonEncode({'candidates': [{'content': {'parts': [{'text': '{"head":"Food"}'}]}}]}),
            200,
          );
        }),
      );
    }

    expect(await scan(1), {'head': 'Food'});
    expect(calls, 2);
    await expectLater(scan(5), scanError('internet connection'));
    expect(calls, 2);
  });

  test('each failure gets its own message', () {
    String msg(int code, [String text = '']) =>
        GeminiService.scanErrorMessage(GeminiApiException(code, '', text));
    expect(msg(400, 'API key not valid.'), contains('API key'));
    expect(msg(403), contains('not allowed'));
    expect(msg(404), contains('not available'));
    expect(msg(503), contains('busy'));
    expect(GeminiService.scanErrorMessage(TimeoutException('x')), contains('too long'));
  });

  test('pages keep their order and are shrunk; no phone text for several pages', () async {
    await analyze([page('a.jpg', 2000), page('b.jpg', 300), page('c.jpg', 400)], text: 'unused');
    expect(parts().first['text'], isNot(contains('OCR TEXT')));
    final widths = [
      for (final p in parts().skip(1)) img.decodeImage(base64Decode(p['inlineData']['data'] as String))!.width,
    ];
    expect(widths, [1280, 300, 400]);
  });

  test('a rejected thinking level is retried once with the model default', () async {
    final sent = <Map<String, dynamic>>[];
    final result = await GeminiService().analyzeBill(
      apiKey: 'k',
      imagePaths: [page('a.jpg', 200)],
      availableHeads: _heads,
      availableSubHeads: _subHeads,
      readText: (_) async => null,
      httpClient: MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        sent.add(body);
        if ((body['generationConfig'] as Map).containsKey('thinkingConfig')) {
          return http.Response(
            jsonEncode({'error': {'status': 'INVALID_ARGUMENT', 'message': 'Thinking level LOW is not supported.'}}),
            400,
          );
        }
        return http.Response(
          jsonEncode({'candidates': [{'content': {'parts': [{'text': '{"head":"Food"}'}]}}]}),
          200,
        );
      }),
    );
    expect(result, {'head': 'Food'});
    expect(sent, hasLength(2));
  });

  test('thinking and temperature suit each model', () {
    Map<String, Object?> config(String m) => GeminiService.generationConfig(m, _heads, _subHeads);
    const low = {'thinkingLevel': 'LOW'};
    expect(config('gemini-helium')['thinkingConfig'], low);
    expect(config('gemini-4-hydrogen')['thinkingConfig'], low);
    expect(config('gemini-3.5-flash-lite')['thinkingConfig'], {'thinkingLevel': 'MINIMAL'});
    expect(config('gemini-5-new'), isNot(contains('thinkingConfig')));
    // The user's pick wins, unless the model does not accept it.
    Object? picked(String m, ThinkingLevel l) =>
        (GeminiService.generationConfig(m, _heads, _subHeads, l)['thinkingConfig'] as Map?)?['thinkingLevel'];
    expect(picked('gemini-helium', ThinkingLevel.xhigh), 'XHIGH');
    expect(picked('gemini-3.8-flash', ThinkingLevel.low), 'LOW');
    expect(picked('gemini-3.8-flash', ThinkingLevel.minimal), 'MEDIUM');
    expect(config('gemini-helium'), isNot(contains('temperature')));
    expect(config('gemini-2.5-flash-lite')['temperature'], 0.0);
    expect(config('gemini-2.5-flash-lite'), isNot(contains('thinkingConfig')));
  });
}
