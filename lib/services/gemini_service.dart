import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../core/constants/expense_constants.dart';
import '../core/utils/image_utils.dart';
import '../core/utils/indian_city_resolver.dart';
import '../core/utils/ocr_service.dart';
import '../data/repositories/gemini_repository.dart';
import 'gemini_client.dart';
import 'gemini_models.dart';

class GeminiService {
  static const String _cityRules =
      'CITY RULES: fromCity/toCity must be an Indian CITY name only (e.g. "Mumbai", "Bengaluru", "Delhi"). '
      'Never return an airport, terminal, railway station, bus stand, area, street, hotel name or PIN code. '
      'For flights use the city the airport serves; for trains the city of the station. '
      'fromCode/toCode: the IATA airport code or Indian Railways station code printed for that city, else null. '
      'For non-travel bills, fromCity is the city where the expense happened and toCity is null. '
      'If the city is not clearly printed, use null.';

  static String _buildLocationBlock(List<String>? tripLocations) {
    // Only recognised cities are offered as hints, so an earlier bad value
    // saved on the trip is never fed back to the model.
    final validTripCities = <String>{};
    for (final c in tripLocations ?? const <String>[]) {
      final name = IndianCityResolver.canonicalName(c);
      if (name != null) validTripCities.add(name);
    }
    final hint = validTripCities.isEmpty
        ? ''
        : ' Trip cities: ${validTripCities.join(', ')}. If the document refers to one of these, use exactly that spelling.';
    return '$_cityRules$hint';
  }

  static String _buildSubHeadsBlock(Map<String, List<String>> m) {
    return m.entries.map((e) => '${e.key}: ${e.value.join(', ')}').join('; ');
  }

  static String _buildImagePrompt(
    List<String> availableHeads,
    Map<String, List<String>> availableSubHeads,
    String loc, {
    int imageCount = 1,
    String? ocrText,
  }) {
    final subHeadsBlock = _buildSubHeadsBlock(availableSubHeads);
    final multiPageHint = imageCount > 1
        ? ' Document spans $imageCount pages/images: itinerary, hotel folios, check-in/out and grand totals may appear on any page.'
        : '';
    final ocrBlock = ocrText == null
        ? ''
        : '\n\nText read from the same picture on the phone. It may contain mistakes; where they differ, trust the picture.\n'
          '--- RECEIPT OCR TEXT ---\n$ocrText';
    return 'Extract from this receipt/document into JSON: head (one of $availableHeads), subHead (MANDATORY: one of SubHeads for the chosen head), amount, date (YYYY-MM-DD), endDate, fromCity, fromCode, toCity, toCode (null if non-travel), pax (number of people; null if not applicable). Do NOT extract notes. $loc\n'
        'SubHeads: $subHeadsBlock\n\n'
        'CRITICAL AMOUNT & DEDUCTION RULES:\n'
        '1. Search for all price figures: Base Fare / Item price, Subtotal, Taxes/GST, Ancillary fees (Convenience fee, Seat selection, Meal add-on, Baggage fee, Service charge), Gross Amount, Discounts, Coupons, Promo Codes, and Amount Paid.\n'
        '2. ALWAYS return the FINAL NET AMOUNT PAID / TOTAL AMOUNT CHARGED after applying all deductions, discounts, promo codes, cashback, or coupons.\n'
        '3. For Flight Tickets & Travel Invoices (MakeMyTrip, Indigo, EaseMyTrip, Air India, Cleartrip, IRCTC, etc.):\n'
        '   - Identify Base Fare vs Gross Total vs Instant Discount vs Convenience/Platform Fee.\n'
        '   - Return the actual final amount deducted/charged (Total Amount Paid / Net Paid / Amount Charged to Bank/Card/UPI), NOT the gross total or base fare before discount.\n'
        '4. For Hotel Folios & Restaurant Bills:\n'
        '   - Return the Net Amount Paid / Balance Settled after applying any advance payment, promo voucher, or coupon.\n'
        '5. Never return the pre-discount total or base fare when discounts/deductions are present.\n\n'
        'Meal: Breakfast 4-12, Lunch 12-16, Snacks 16-19, Dinner 19-4. No time: infer.\n'
        'Merchant logic: Be smart with merchant names. If Uber, Ola, Rapido, BluSmart, or similar cab/bike keywords appear, infer Travel head with Cab or Bike subHead. Swiggy/Zomato -> Food. OYO/MakeMyTrip (hotels) -> Accommodation. Recurring software/app plans (Google Workspace, Microsoft 365, Adobe, Zoom, Canva, ChatGPT, cloud storage, app store subscriptions) -> Subscription with subHead "Software / App". Use merchant context to infer appropriate head and subHead from the allowed list.\n'
        'If a field cannot be determined, use null. Do not guess dates or amounts.$multiPageHint$ocrBlock';
  }

  static Map<String, Object?> _buildResponseSchema(
    List<String> availableHeads,
    Map<String, List<String>> availableSubHeads,
  ) {
    final allSubHeads = <String>{};
    for (final subs in availableSubHeads.values) {
      allSubHeads.addAll(subs);
    }
    return GeminiSchema.object(
      {
        'head': GeminiSchema.enumString(
          availableHeads,
          description: 'Expense category',
        ),
        'subHead': GeminiSchema.enumString(
          allSubHeads.toList()..sort(),
          description: 'Sub-category for the chosen head',
          nullable: true,
        ),
        'amount': GeminiSchema.number(
          description:
              'Final net total amount paid after all deductions, discounts, promo codes, taxes, and fees',
          nullable: true,
        ),
        'date': GeminiSchema.string(
          description: 'Date in YYYY-MM-DD format',
          nullable: true,
        ),
        'endDate': GeminiSchema.string(
          description: 'End date in YYYY-MM-DD for multi-day; null if same as date',
          nullable: true,
        ),
        'fromCity': GeminiSchema.string(
          description:
              'Indian city name only (origin for travel, otherwise where the expense happened). No airport/station/area names.',
          nullable: true,
        ),
        'fromCode': GeminiSchema.string(
          description:
              'IATA airport or Indian Railways station code for fromCity, if printed',
          nullable: true,
        ),
        'toCity': GeminiSchema.string(
          description:
              'Destination Indian city name for travel only; null if non-travel',
          nullable: true,
        ),
        'toCode': GeminiSchema.string(
          description:
              'IATA airport or Indian Railways station code for toCity, if printed',
          nullable: true,
        ),
        'pax': GeminiSchema.integer(
          description: 'Number of people; null if not applicable',
          nullable: true,
        ),
      },
      required: ['head', 'subHead'],
    );
  }

  /// Turns a raw Gemini response into values the app can trust:
  /// - head/subHead only from the allowed lists, and subHead only if it
  ///   belongs to the head (otherwise null, so the user picks it)
  /// - cities resolved to canonical Indian city names, or null. The raw text of
  ///   an unrecognised city is kept in `rawFromCity` / `rawToCity` for hints.
  /// - toCity only for Travel
  /// - amount as a positive number, dates as valid YYYY-MM-DD, pax as int >= 1
  static Map<String, dynamic> normalizeResult(
    Map<String, dynamic> raw, {
    List<String> tripCities = const [],
    List<String>? allowedHeads,
    Map<String, List<String>>? allowedSubHeads,
  }) {
    String? str(dynamic v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty || t.toLowerCase() == 'null') ? null : t;
    }

    final rawHead = str(raw['head']);
    final head = rawHead == null
        ? null
        : (allowedHeads ?? ExpenseConstants.heads)
              .where((h) => h.toLowerCase() == rawHead.toLowerCase())
              .firstOrNull;

    final rawSubHead = str(raw['subHead']);
    final subHead = (head == null || rawSubHead == null)
        ? null
        : ((allowedSubHeads ?? ExpenseConstants.subHeads)[head] ?? const <String>[])
              .where((s) => s.toLowerCase() == rawSubHead.toLowerCase())
              .firstOrNull;

    final amountValue = raw['amount'];
    final amount = amountValue is num
        ? amountValue.toDouble()
        : double.tryParse(str(amountValue)?.replaceAll(',', '') ?? '');

    String? isoDate(dynamic v) {
      final t = str(v);
      if (t == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return null;
      final parsed = DateTime.tryParse(t);
      if (parsed == null) return null;
      // Reject rolled-over dates such as 2026-02-30.
      final roundTrip =
          '${parsed.year.toString().padLeft(4, '0')}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
      return roundTrip == t ? t : null;
    }

    final paxValue = raw['pax'];
    final pax = paxValue is num
        ? paxValue.toInt()
        : int.tryParse(str(paxValue) ?? '');

    final isTravel = head == 'Travel';
    final rawFrom = str(raw['fromCity']);
    final rawTo = isTravel ? str(raw['toCity']) : null;
    final fromCity = IndianCityResolver.canonicalName(
      rawFrom,
      code: str(raw['fromCode']),
      preferred: tripCities,
    );
    final toCity = isTravel
        ? IndianCityResolver.canonicalName(
            rawTo,
            code: str(raw['toCode']),
            preferred: tripCities,
          )
        : null;

    return {
      'head': head,
      'subHead': subHead,
      'amount': (amount != null && amount > 0) ? amount : null,
      'date': isoDate(raw['date']),
      'endDate': isoDate(raw['endDate']),
      'fromCity': fromCity,
      'toCity': toCity,
      'rawFromCity': fromCity == null ? rawFrom : null,
      'rawToCity': (isTravel && toCity == null) ? rawTo : null,
      'pax': (pax != null && pax >= 1) ? pax : null,
    };
  }

  /// The thinking setting to send: [level] if the user picked one the model
  /// accepts, otherwise the recommended level. Empty leaves it to the model.
  static Map<String, Object?> thinkingConfig(String model, [ThinkingLevel? level]) {
    final allowed = GeminiModels.levels(model);
    final use = allowed.contains(level) ? level : GeminiModels.recommendedLevel(model);
    if (use == null) return const {};
    return {
      'thinkingConfig': {'thinkingLevel': use.apiValue},
    };
  }

  /// Sends the request. If a model turns out not to accept the thinking level,
  /// Google rejects it at once, so ask again with the model's own default.
  static Future<String?> _generate(
    GeminiClient client,
    List<Map<String, Object?>> parts,
    Map<String, Object?> config,
  ) async {
    try {
      try {
        return await client.generate(parts, generationConfig: config);
      } catch (e) {
        // A brief connection drop: try once more.
        if (!_isConnectionError(e)) rethrow;
        debugPrint('GeminiService: connection problem, trying once more');
        await Future.delayed(const Duration(seconds: 1));
        return await client.generate(parts, generationConfig: config);
      }
    } on GeminiApiException catch (e) {
      final rejected = e.statusCode == 400 && e.message.toLowerCase().contains('thinking');
      if (!rejected || !config.containsKey('thinkingConfig')) rethrow;
      debugPrint('GeminiService: thinking level not accepted, using the model default');
      return client.generate(parts, generationConfig: {...config}..remove('thinkingConfig'));
    }
  }

  /// Gemini 3 and newer models are tuned for the default temperature (1.0) and
  /// Google advises against lowering it. For older models use greedy decoding
  /// so the same document gives the same answer. Either way, [normalizeResult]
  /// makes the values the app uses deterministic.
  @visibleForTesting
  static Map<String, Object?> generationConfig(
    String model,
    List<String> availableHeads,
    Map<String, List<String>> availableSubHeads, [
    ThinkingLevel? thinkingLevel,
  ]) {
    final generation = GeminiModels.generation(model);
    final isOld = generation != null && generation < 3;
    return {
      'candidateCount': 1,
      if (isOld) 'temperature': 0.0,
      if (isOld) 'topK': 1,
      ...thinkingConfig(model, thinkingLevel),
      'responseMimeType': 'application/json',
      'responseSchema': _buildResponseSchema(availableHeads, availableSubHeads),
    };
  }

  static Map<String, dynamic>? _parseJsonResponse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cleanText = raw
        .replaceAll('```json', '')
        .replaceAll('```', '')
        .trim();
    if (cleanText.isEmpty) return null;
    try {
      final decoded = jsonDecode(cleanText);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is List && decoded.isNotEmpty) {
        final first = decoded.first;
        if (first is Map<String, dynamic>) return first;
      }
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Text read on the phone from a single photo, or null when there is too
  /// little to help or it takes too long.
  static Future<String?> _readTextOnPhone(String path) async {
    try {
      final text = await OcrService.extractTextFromImagePath(path).timeout(const Duration(seconds: 3));
      return OcrService.isOcrSufficient(text) ? text : null;
    } catch (_) {
      return null;
    }
  }

  /// Why a scan failed, in words the user can act on.
  static String scanErrorMessage(Object e) {
    if (e is GeminiApiException) {
      final message = e.message.toLowerCase();
      if (e.statusCode == 429) {
        return "You've reached Gemini's usage limit. Wait a little and try again, or pick another model in Settings › Gemini.";
      }
      if (e.statusCode == 401 || message.contains('api key')) {
        return 'Gemini did not accept your API key. Check it in Settings › Gemini.';
      }
      if (e.statusCode == 403) {
        return 'Your API key is not allowed to use this model. Pick another in Settings › Gemini.';
      }
      if (e.statusCode == 404) {
        return 'This Gemini model is not available. Pick another in Settings › Gemini.';
      }
      if (e.statusCode >= 500) return 'Gemini is busy or down right now. Try again in a minute.';
      return "Gemini couldn't process this request. Try again, or pick another model in Settings › Gemini.";
    }
    if (e is TimeoutException) return 'Gemini took too long to answer. Check your internet connection and try again.';
    if (_isConnectionError(e)) return "Couldn't reach Gemini. Check your internet connection and try again.";
    return "The bill couldn't be prepared for scanning. Try again, or use another photo.";
  }

  static bool _isConnectionError(Object e) => e is http.ClientException || e is SocketException;

  /// Reads a bill with one Gemini request: the page images (up to 6), plus the
  /// text read on the phone for a single photo.
  ///
  /// Returns null if Gemini answered without anything usable, and throws
  /// [GeminiScanException] with the reason if it could not be asked.
  Future<Map<String, dynamic>?> analyzeBill({
    required String apiKey,
    required List<String> imagePaths,
    required List<String> availableHeads,
    required Map<String, List<String>> availableSubHeads,
    List<String>? tripLocations,
    String? modelName,
    ThinkingLevel? thinkingLevel,
    void Function(AiScanStage stage)? onStage,
    @visibleForTesting http.Client? httpClient,
    @visibleForTesting Future<String?> Function(String path)? readText,
  }) async {
    if (imagePaths.isEmpty) return null;
    try {
      final model = (modelName != null && modelName.trim().isNotEmpty)
          ? modelName.trim()
          : GeminiRepository.defaultModel;
      // Support multi-page hotel folios and itinerary tickets up to 6 pages
      final toSend = imagePaths.take(6).toList();
      // Pages rendered from a PDF are sharp already; only photos get the extra text.
      final useOcr = toSend.length == 1 && !kIsWeb && !ImageUtils.isRenderedPdfPage(toSend.first);

      onStage?.call(AiScanStage.preparing);
      final watch = Stopwatch()..start();
      // Shrink all pages at once, and read the text at the same time.
      final ocr = useOcr ? (readText ?? _readTextOnPhone)(toSend.first) : Future<String?>.value();
      final images = await Future.wait([
        for (final path in toSend)
          XFile(path).readAsBytes().then((bytes) => compute(_shrinkForGemini, bytes)),
      ]);
      final ocrText = await ocr;
      if (kDebugMode) {
        debugPrint('AI-Scan timing: ${images.length} image(s) ready in ${watch.elapsedMilliseconds} ms '
            '(${images.fold<int>(0, (n, b) => n + b.length) ~/ 1024} KB, phone text: ${ocrText?.length ?? 0} chars)');
      }

      onStage?.call(AiScanStage.askingGemini);
      final rawText = await _generate(
        GeminiClient(apiKey: apiKey, model: model, httpClient: httpClient),
        [
          GeminiClient.text(_buildImagePrompt(
            availableHeads,
            availableSubHeads,
            _buildLocationBlock(tripLocations),
            imageCount: toSend.length,
            ocrText: ocrText,
          )),
          for (final bytes in images) GeminiClient.image('image/jpeg', bytes),
        ],
        generationConfig(model, availableHeads, availableSubHeads, thinkingLevel),
      );
      return _parseJsonResponse(rawText);
    } catch (e) {
      debugPrint('GeminiService.analyzeBill error: $e');
      throw GeminiScanException(scanErrorMessage(e));
    }
  }

  /// Performs a lightweight connectivity test with the given API key and model.
  /// Sends a minimal "Ping" request to verify authorization, quota, and model existence.
  Future<({bool success, String message})> testConnection({
    required String apiKey,
    String? modelName,
    ThinkingLevel? thinkingLevel,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      return (success: false, message: 'API key cannot be empty');
    }

    final selectedModel = (modelName != null && modelName.trim().isNotEmpty)
        ? modelName.trim()
        : GeminiRepository.defaultModel;

    try {
      final text = await _generate(
        GeminiClient(apiKey: key, model: selectedModel),
        [GeminiClient.text('Ping')],
        thinkingConfig(selectedModel, thinkingLevel),
      );

      if (text != null && text.isNotEmpty) {
        return (
          success: true,
          message: 'Connection successful! "$selectedModel" is ready.',
        );
      } else {
        return (
          success: false,
          message: 'Received empty response from Gemini.',
        );
      }
    } catch (e) {
      final err = e.toString();
      if (err.contains('404') ||
          err.contains('not found') ||
          err.contains('NotFound') ||
          err.contains('is not found')) {
        return (
          success: false,
          message: 'Model "$selectedModel" not found or not yet available (404).',
        );
      } else if (err.contains('400') ||
          err.contains('API_KEY_INVALID') ||
          err.contains('API key not valid') ||
          err.contains('invalid api key')) {
        return (
          success: false,
          message: 'Invalid Gemini API key (400).',
        );
      } else if (err.contains('429') ||
          err.contains('RESOURCE_EXHAUSTED') ||
          err.contains('quota')) {
        return (
          success: false,
          message: 'Quota exceeded or rate limit reached (HTTP 429).',
        );
      } else if (err.contains('SocketException') ||
          err.contains('Failed host lookup') ||
          err.contains('Network is unreachable')) {
        return (
          success: false,
          message: 'Network error. Please check your internet connection.',
        );
      }
      return (
        success: false,
        message: 'Connection failed: $e',
      );
    }
  }
}

/// A bill could not be sent to or read by Gemini. [message] is for the user.
class GeminiScanException implements Exception {
  GeminiScanException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What [GeminiService.analyzeBill] is doing, for progress on screen.
enum AiScanStage {
  /// Shrinking the pages and reading a photo's text on the phone.
  preparing,

  /// Gemini is reading the bill (one request).
  askingGemini,
}

/// Shrinks a bill image to at most 1280 px as JPEG for upload. Runs on a
/// background isolate so the screen keeps animating.
Uint8List _shrinkForGemini(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null || (decoded.width <= 1280 && decoded.height <= 1280)) {
    return bytes;
  }
  final resized = decoded.width >= decoded.height
      ? img.copyResize(decoded, width: 1280)
      : img.copyResize(decoded, height: 1280);
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}
