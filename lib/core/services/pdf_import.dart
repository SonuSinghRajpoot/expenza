import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:path/path.dart' as p;

import '../theme/app_design.dart';
import '../theme/app_text_styles.dart';
import '../utils/image_utils.dart';
import 'app_settings.dart';

/// Turns attachments into images stored in the app: each PDF page becomes one
/// image, and images are copied as they are.
///
/// A PDF with more pages than the limit in Profile → PDF Attachments (default
/// 5) is not converted until the user chooses "Continue anyway", so picking a
/// huge PDF by mistake can't freeze the app or fill the phone. Pages are
/// converted one at a time on a background thread, with progress and Cancel.
class PdfImport {
  PdfImport._();

  /// Returns the image paths, or null if the user cancelled or a PDF could
  /// not be read (the user has been told why). [displayNames] maps a path to
  /// the name to show for it.
  static Future<List<String>?> toImages(
    BuildContext context,
    List<String> paths, {
    Map<String, String> displayNames = const {},
  }) async {
    final images = <String>[];
    final maxPages = await AppSettings.getMaxPdfPages();

    for (final path in paths) {
      if (path.isEmpty) continue;
      if (!await ImageUtils.isPdfFile(path)) {
        images.addAll(await ImageUtils.copyToBillsDir([path]));
        continue;
      }
      if (!context.mounted) {
        await _deleteAll(images);
        return null;
      }
      final pages = await _convertPdf(
        context,
        path,
        displayNames[path] ?? p.basename(path),
        maxPages,
      );
      if (pages == null) {
        // Cancelling one PDF cancels the whole upload.
        await _deleteAll(images);
        return null;
      }
      images.addAll(pages);
    }
    return images;
  }

  static Future<List<String>?> _convertPdf(
    BuildContext context,
    String path,
    String name,
    int maxPages,
  ) async {
    final pageCount = await ImageUtils.pdfPageCount(path);
    if (!context.mounted) return null;

    if (pageCount == null || pageCount < 1) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("Can't open this PDF"),
          content: Text(
            '"$name" could not be read. It may be damaged or '
            'password-protected. Try another file, or a photo of the bill.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return null;
    }

    if (pageCount > maxPages) {
      final proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: const Text('Large PDF'),
          content: Text(
            '"$name" has $pageCount pages. Each page is added as an image, and '
            'PDFs over $maxPages ${maxPages == 1 ? 'page' : 'pages'} are not '
            'converted automatically so a large file chosen by mistake does '
            'not slow down the app or fill your phone.\n\n'
            'You can change this limit in Profile → PDF Attachments.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel upload'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Continue anyway ($pageCount pages)'),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return null;
    }

    return showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PdfConvertDialog(path: path, name: name, pageCount: pageCount),
    );
  }

  static Future<void> _deleteAll(List<String> paths) async {
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}

/// Converts the pages one by one, showing progress. Pops the page image paths,
/// or null if the user cancelled or a page failed (after showing the error).
class _PdfConvertDialog extends StatefulWidget {
  final String path;
  final String name;
  final int pageCount;

  const _PdfConvertDialog({
    required this.path,
    required this.name,
    required this.pageCount,
  });

  @override
  State<_PdfConvertDialog> createState() => _PdfConvertDialogState();
}

class _PdfConvertDialogState extends State<_PdfConvertDialog> {
  final List<String> _pages = [];
  bool _cancelled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _convert();
  }

  Future<void> _convert() async {
    try {
      for (var i = 0; i < widget.pageCount; i++) {
        if (_cancelled) break;
        final page = await ImageUtils.renderPdfPage(widget.path, i);
        _pages.add(page);
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('PdfImport: conversion failed: $e');
      await PdfImport._deleteAll(_pages);
      if (mounted) {
        setState(() => _error = 'Page ${_pages.length + 1} of "${widget.name}" '
            'could not be converted. The upload was cancelled.');
      }
      return;
    }
    if (_cancelled) {
      await PdfImport._deleteAll(_pages);
      if (mounted) Navigator.of(context).pop(null);
      return;
    }
    if (mounted) Navigator.of(context).pop(List<String>.from(_pages));
  }

  @override
  Widget build(BuildContext context) {
    final done = _pages.length;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: AppDesign.screenHorizontalPadding,
          vertical: AppDesign.screenVerticalPadding,
        ),
        title: Text(_error == null ? 'Adding PDF pages' : "Couldn't add the PDF"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error == null) ...[
              Text(
                widget.name,
                style: AppTextStyles.bodyMediumOf(context),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Gap(12),
              LinearProgressIndicator(value: done / widget.pageCount),
              const Gap(6),
              Text(
                _cancelled
                    ? 'Cancelling…'
                    : 'Page ${done < widget.pageCount ? done + 1 : done} of ${widget.pageCount}',
                style: AppTextStyles.captionOf(context),
              ),
            ] else
              Text(_error!, style: AppTextStyles.bodyMediumOf(context)),
          ],
        ),
        actions: [
          if (_error != null)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('OK'),
            )
          else
            TextButton(
              onPressed: _cancelled ? null : () => setState(() => _cancelled = true),
              child: const Text('Cancel'),
            ),
        ],
      ),
    );
  }
}
