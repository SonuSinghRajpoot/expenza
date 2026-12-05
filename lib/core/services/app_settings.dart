import 'package:shared_preferences/shared_preferences.dart';

/// User-adjustable app settings stored on the device.
class AppSettings {
  AppSettings._();

  static const String _prefMaxPdfPages = 'pdf_max_pages';

  /// PDFs with more pages than this ask before converting (Profile → Settings).
  static const int defaultMaxPdfPages = 5;
  static const int minMaxPdfPages = 1;
  static const int maxMaxPdfPages = 50;

  static Future<int> getMaxPdfPages() async {
    final prefs = await SharedPreferences.getInstance();
    return clampMaxPdfPages(prefs.getInt(_prefMaxPdfPages) ?? defaultMaxPdfPages);
  }

  static Future<void> setMaxPdfPages(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefMaxPdfPages, clampMaxPdfPages(value));
  }

  static int clampMaxPdfPages(int value) =>
      value.clamp(minMaxPdfPages, maxMaxPdfPages);
}
