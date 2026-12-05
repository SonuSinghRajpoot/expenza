import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// Utility for requesting Android-standard permissions before camera/gallery/file access.
class PermissionUtils {
  static bool _allFilesAccessDeclinedThisSession = false;

  /// Asks for Android's "All files access" in context, with an explanation
  /// first (Android opens a settings page, which is confusing without one).
  /// Used before saving reports to Internal storage › Expenza. Returns true if
  /// access is granted; when declined, callers save to the app's own folder.
  /// Declining is remembered for this session so the user is not asked again
  /// on every export.
  static Future<bool> ensureAllFilesAccess(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    if (_allFilesAccessDeclinedThisSession || !context.mounted) return false;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.folder_outlined),
        title: const Text('Save reports to your files?'),
        content: const Text(
          'Expenza saves Excel and PDF reports in Internal storage › Expenza, '
          'where you can open and share them from the Files app. Android '
          'needs "All files access" for this.\n\n'
          "If you choose Not now, reports are saved in Expenza's own folder.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (proceed != true) {
      _allFilesAccessDeclinedThisSession = true;
      return false;
    }
    final status = await Permission.manageExternalStorage.request();
    if (!status.isGranted) _allFilesAccessDeclinedThisSession = true;
    return status.isGranted;
  }

  /// Request camera permission. Returns true if granted, false otherwise.
  /// On non-Android or web, returns true (no permission needed).
  static Future<bool> requestCamera(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    final status = await Permission.camera.request();
    if (!context.mounted) return status.isGranted;
    return _handleResult(context, status, 'Camera access is needed to scan documents.');
  }

  /// Request gallery/photos permission. Returns true if granted.
  /// Uses Permission.photos (Android 13+) or storage on older devices.
  static Future<bool> requestGallery(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    final status = await Permission.photos.request();
    if (!context.mounted) return status.isGranted;
    return _handleResult(context, status, 'Gallery access is needed to select images.');
  }

  /// Request storage permission for file browsing (e.g. PDF).
  /// On Android 13+, photos permission covers media; storage may still be needed for some file types.
  static Future<bool> requestStorageForFiles(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    // Try photos first (Android 13+), then storage for older devices
    var status = await Permission.photos.status;
    if (!status.isGranted) {
      status = await Permission.photos.request();
    }
    if (!status.isGranted) {
      status = await Permission.storage.request();
    }
    if (!context.mounted) return status.isGranted;
    return _handleResult(context, status, 'Storage access is needed to select files.');
  }

  static bool _handleResult(
    BuildContext context,
    PermissionStatus status,
    String deniedMessage,
  ) {
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied && context.mounted) {
      _showOpenSettingsDialog(context, deniedMessage);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(deniedMessage),
        ),
      );
    }
    return false;
  }

  static void _showOpenSettingsDialog(BuildContext context, String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permission needed'),
        content: Text(
          '$message\n\nPlease enable it in app settings to continue.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openAppSettings();
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }
}
