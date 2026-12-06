import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../services/app_settings.dart';

class ImageUtils {
  static final ImagePicker _picker = ImagePicker();

  /// Persistent directory for bill images so they survive app updates and cache clears.
  static Future<Directory> _billsDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/Expenza/bills');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _normalizeLocalPath(String path) {
    if (path.isEmpty) return path;
    if (path.startsWith('file://')) {
      try {
        return Uri.parse(path).toFilePath();
      } catch (_) {
        return path;
      }
    }
    return path;
  }

  static Future<String?> _persistImageBytesToBillsDir(
    Uint8List bytes, {
    String extension = '.jpg',
  }) async {
    if (kIsWeb) return null;
    if (bytes.isEmpty) return null;

    try {
      final dir = await _billsDirectory();
      final safeExt = extension.isNotEmpty ? extension : '.jpg';
      final name =
          'bill_${DateTime.now().millisecondsSinceEpoch}_${const Uuid().v4().toString().substring(0, 8)}$safeExt';
      final dest = File('${dir.path}/$name');
      await dest.writeAsBytes(bytes, flush: true);
      return dest.path;
    } catch (e) {
      debugPrint('Error persisting image bytes to bills dir: $e');
      return null;
    }
  }

  static Future<String?> _persistXFileToBillsDir(XFile xfile) async {
    if (kIsWeb) return xfile.path;
    try {
      final bytes = await xfile.readAsBytes();
      if (bytes.isEmpty) return null;
      // Normalize to high-quality JPEG (max 1800px for crystal-clear readability & 60% smaller size)
      final jpgBytes = await reencodeBillImage(bytes);
      if (jpgBytes != null) {
        return await _persistImageBytesToBillsDir(jpgBytes, extension: '.jpg');
      }

      // Fallback: persist raw bytes with best-effort extension.
      final ext = p.extension(xfile.path).toLowerCase();
      return await _persistImageBytesToBillsDir(
        bytes,
        extension: ext.isNotEmpty ? ext : '.jpg',
      );
    } catch (e) {
      debugPrint('Error persisting XFile to bills dir: $e');
      return null;
    }
  }

  /// Copies file paths to the persistent bills directory. Use for shared intents etc.
  static Future<List<String>> copyToBillsDir(List<String> paths) async {
    if (kIsWeb) return paths;
    final List<String> out = [];
    for (final s in paths) {
      if (s.isEmpty) {
        out.add(s);
        continue;
      }
      out.add(await _copyToBillsDir(s));
    }
    return out;
  }

  /// Copies a file to the persistent bills dir. Returns the new path, or [sourcePath] if copy fails.
  /// If the file is already in the persistent directory, returns the existing path without copying.
  static Future<String> _copyToBillsDir(String sourcePath) async {
    if (kIsWeb) return sourcePath;
    try {
      final normalized = _normalizeLocalPath(sourcePath);
      if (normalized.startsWith('content://')) {
        // Can't be read using dart:io File. Keep as-is; callers should prefer XFile persistence.
        debugPrint('Unsupported content URI path (cannot persist): $normalized');
        return sourcePath;
      }

      final f = File(normalized);
      if (!await f.exists()) return sourcePath;
      
      final dir = await _billsDirectory();
      
      // Check if the file is already in the persistent bills directory
      if (normalized.startsWith(dir.path)) {
        // File is already in persistent storage, return as-is
        return normalized;
      }
      
      // File is not in persistent storage; read bytes and (when possible) re-encode to high-quality JPEG
      var ext = p.extension(normalized).toLowerCase();
      final rawBytes = await f.readAsBytes();
      if (rawBytes.isEmpty) return sourcePath;

      // Shared PDFs often arrive without a .pdf extension (WhatsApp, Gmail).
      // Detect by content so the copy is always named *.pdf, which the rest of
      // the app relies on to treat it as a PDF.
      if (_hasPdfSignature(rawBytes)) {
        ext = '.pdf';
      }

      // Try to decode using the `image` package (supports many formats like PNG/JPEG/WebP).
      final jpgBytes = ext == '.pdf' ? null : await reencodeBillImage(rawBytes);
      if (jpgBytes != null) {
        final destPath = await _persistImageBytesToBillsDir(jpgBytes, extension: '.jpg');
        if (destPath != null) return destPath;
      }

      // Fallback: raw copy with original extension (or .jpg if unknown)
      final name =
          'bill_${DateTime.now().millisecondsSinceEpoch}_${const Uuid().v4().toString().substring(0, 8)}${ext.isNotEmpty ? ext : '.jpg'}';
      final dest = File('${dir.path}/$name');
      await f.copy(dest.path);
      return dest.path;
    } catch (e) {
      debugPrint('Error copying to bills dir: $e');
      return sourcePath;
    }
  }

  /// Pick an image (Gallery) - Works on Web & Mobile. On mobile, files are copied to app storage so they survive updates.
  static Future<List<String>> pickMultipleImagesFromGallery() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(
        imageQuality: 70,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (kIsWeb) return images.map((e) => e.path).toList();
      final List<String> out = [];
      for (final x in images) {
        // Prefer persisting via bytes (more robust than copying temp paths on some platforms)
        final persisted = await _persistXFileToBillsDir(x);
        if (persisted != null && persisted.isNotEmpty) {
          out.add(persisted);
          continue;
        }

        final s = x.path;
        if (s.isEmpty) continue;
        out.add(await _copyToBillsDir(s));
      }
      return out;
    } catch (e) {
      debugPrint('Error picking images: $e');
    }
    return [];
  }

  /// Scan a document (Camera) - Mobile Only. On mobile, files are copied to app storage so they survive updates.
  static Future<List<String>> scanDocument(BuildContext context) async {
    // WEB FALLBACK: Camera Picker (blob path, no copy)
    if (kIsWeb) {
      final x = await _pickImageFromCamera();
      return x != null ? [x.path] : [];
    }

    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final x = await _pickImageFromCamera();
      if (x != null) {
        final persisted = await _persistXFileToBillsDir(x);
        if (persisted != null) return [persisted];
        return [await _copyToBillsDir(x.path)];
      }
      return [];
    }

    // MOBILE: ML Kit Scanner – copy each result to persistent storage
    try {
      final options = DocumentScannerOptions(
        documentFormats: {DocumentFormat.jpeg},
        mode: ScannerMode.full,
        pageLimit: 10,
        isGalleryImport: true, // Gallery + Smart Scan: same filters, cropping, perspective
      );
      final documentScanner = DocumentScanner(options: options);
      final result = await documentScanner.scanDocument();
      final List<String> out = [];
      final images = result.images;
      if (images != null) {
        for (final src in images) {
          out.add(await _copyToBillsDir(src));
        }
      }
      return out;
    } catch (e) {
      debugPrint('Error scanning document: $e');
      final x = await _pickImageFromCamera();
      if (x != null) {
        final persisted = await _persistXFileToBillsDir(x);
        if (persisted != null) return [persisted];
        return [await _copyToBillsDir(x.path)];
      }
      return [];
    }
  }

  static const MethodChannel _pdfChannel =
      MethodChannel('com.fieldexpensemanager/pdf_renderer');

  /// Lets the user pick a PDF and returns its local path (null if cancelled).
  /// Convert it with PdfImport, which applies the page limit.
  static Future<String?> pickPdfFile() async {
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      return file?.path;
    } catch (e) {
      debugPrint('Error picking PDF: $e');
      return null;
    }
  }

  /// Number of pages in the PDF at [pdfPath], or null if it can't be read
  /// (damaged or password-protected).
  static Future<int?> pdfPageCount(String pdfPath) async {
    try {
      return await _pdfChannel.invokeMethod<int>('getPdfPageCount', {
        'pdfPath': _normalizeLocalPath(pdfPath),
      });
    } catch (e) {
      debugPrint('Error reading PDF page count: $e');
      return null;
    }
  }

  /// Renders one page (0-based) of the PDF into the bills folder as a JPEG.
  /// Runs on a native background thread. Throws if the page can't be rendered.
  static Future<String> renderPdfPage(String pdfPath, int pageIndex) async {
    final dir = await _billsDirectory();
    final path = await _pdfChannel.invokeMethod<String>('renderPdfPage', {
      'pdfPath': _normalizeLocalPath(pdfPath),
      'outputDir': dir.path,
      'pageIndex': pageIndex,
    });
    if (path == null) throw StateError('Page ${pageIndex + 1} was not rendered');
    return path;
  }

  /// Converts a PDF without asking, capped at the page limit from Profile →
  /// PDF Attachments. Interactive flows use PdfImport instead, which asks
  /// before converting a larger PDF.
  static Future<List<String>> convertPdfToImages(String pdfPath) async {
    try {
      final dir = await _billsDirectory();
      final List<dynamic>? rendered = await _pdfChannel.invokeListMethod(
        'renderPdfPages',
        {
          'pdfPath': _normalizeLocalPath(pdfPath),
          'outputDir': dir.path,
          'maxPages': await AppSettings.getMaxPdfPages(),
        },
      );
      if (rendered != null) {
        return rendered.cast<String>();
      }
    } catch (e) {
      debugPrint('Error converting PDF to images: $e');
    }
    return [];
  }

  /// True when [bytes] start with the PDF magic number `%PDF-`.
  static bool _hasPdfSignature(List<int> bytes) {
    const signature = [0x25, 0x50, 0x44, 0x46, 0x2D]; // %PDF-
    if (bytes.length < signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }

  /// Returns true if the file at [path] is a PDF, judged by its extension or,
  /// when the extension is missing or misleading, by its content.
  static Future<bool> isPdfFile(String path) async {
    if (path.toLowerCase().endsWith('.pdf')) return true;
    if (kIsWeb) return false;
    RandomAccessFile? raf;
    try {
      final file = File(_normalizeLocalPath(path));
      if (!await file.exists()) return false;
      raf = await file.open();
      final header = await raf.read(5);
      return _hasPdfSignature(header);
    } catch (_) {
      return false;
    } finally {
      await raf?.close();
    }
  }

  /// Page images rendered from a PDF by the native renderer are named
  /// `pdf_page_<uuid>_<n>.jpg` (see MainActivity.renderPdfFile).
  static bool isRenderedPdfPage(String path) =>
      p.basename(path).startsWith('pdf_page_');

  /// Converts a list of paths to image paths. PDFs are converted to JPG images;
  /// image paths are returned as-is. Use before sending to AI analysis (Gemini).
  static Future<List<String>> convertPdfPathsToImages(List<String> paths) async {
    if (kIsWeb) return paths;
    final List<String> out = [];
    for (final path in paths) {
      if (path.isEmpty) continue;
      if (await isPdfFile(path)) {
        final images = await convertPdfToImages(path);
        out.addAll(images);
      } else {
        out.add(path);
      }
    }
    return out;
  }

  static Future<XFile?> _pickImageFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      return image;
    } catch (e) {
      debugPrint('Error accessing camera: $e');
      return null;
    }
  }
}

/// Decodes a photo, shrinks it to at most 1800 px and re-encodes it as JPEG
/// (quality 85). Runs on a background isolate: decoding a 12 MP photo in
/// Dart takes a second or more and would otherwise freeze the screen.
/// Null if the bytes are not an image the `image` package can read.
Future<Uint8List?> reencodeBillImage(Uint8List bytes) => compute(_reencodeBillImage, bytes);

Uint8List? _reencodeBillImage(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var processed = decoded;
  if (decoded.width > 1800 || decoded.height > 1800) {
    processed = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: 1800)
        : img.copyResize(decoded, height: 1800);
  }
  return Uint8List.fromList(img.encodeJpg(processed, quality: 85));
}
