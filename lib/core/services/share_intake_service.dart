import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A file shared into Expenza from another app, copied into the app cache.
class SharedFile {
  final String path;
  final String? mimeType;
  final String name;

  const SharedFile({required this.path, this.mimeType, required this.name});

  bool get isPdf =>
      mimeType == 'application/pdf' || path.toLowerCase().endsWith('.pdf');

  bool get isImage => (mimeType ?? '').startsWith('image/');

  factory SharedFile.fromMap(Map<dynamic, dynamic> map) {
    final path = map['path']?.toString() ?? '';
    return SharedFile(
      path: path,
      mimeType: map['mimeType']?.toString(),
      name: map['name']?.toString() ?? path.split(RegExp(r'[/\\]')).last,
    );
  }
}

/// Collects files shared into the app.
///
/// Android keeps a share in an inbox until this side takes it (see
/// MainActivity). The app takes it at startup and whenever it comes to the
/// foreground, and Android also nudges it when a share arrives while running.
/// A share can therefore never be lost to timing, e.g. when Android had put
/// the app to sleep and Flutter was still starting.
class ShareIntakeService {
  ShareIntakeService._();

  static const MethodChannel _channel =
      MethodChannel('com.fieldexpensemanager/share');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Calls [onShareReceived] when Android reports a new share while running.
  static void listen(VoidCallback onShareReceived) {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shareReceived') onShareReceived();
    });
  }

  static void stopListening() {
    if (!isSupported) return;
    _channel.setMethodCallHandler(null);
  }

  /// Takes the waiting share, if any. Each share is returned only once.
  static Future<List<SharedFile>> takePendingShare() async {
    if (!isSupported) return const [];
    try {
      final result = await _channel.invokeListMethod<dynamic>('takePendingShare');
      return (result ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map(SharedFile.fromMap)
          .where((f) => f.path.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('ShareIntakeService.takePendingShare failed: $e');
      return const [];
    }
  }
}
