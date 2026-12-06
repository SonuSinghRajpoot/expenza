import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../core/constants/expense_constants.dart';
import '../../core/services/error_handler.dart';
import '../../core/services/pdf_import.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../data/repositories/gemini_repository.dart';
import '../../providers/gemini_provider.dart';
import '../../providers/trip_provider.dart';
import '../../services/gemini_service.dart';
import '../dashboard/trip_card.dart' show formatInr, tripStatusColor;
import 'expense_form.dart';

enum _StepState { pending, active, done, skipped, failed }

class _Step {
  final String title;
  _StepState state = _StepState.pending;
  String? detail;
  _Step(this.title);
}

/// Full-screen AI-Scan: prepares the bill (photo or PDF pages), reads it
/// with Gemini and shows each real step as it happens, then hands over to
/// the expense form already filled in. Used for files shared into the app
/// and for the trip's Add Expense › AI-Scan Receipt.
class AiScanScreen extends ConsumerStatefulWidget {
  final int tripId;

  /// Files as received: photos, PDFs, or page images already prepared.
  final List<String> paths;
  final Map<String, String> displayNames;

  /// Test hooks replacing file preparation and the Gemini call.
  @visibleForTesting
  final Future<List<String>?> Function()? prepareForTest;
  @visibleForTesting
  final Future<Map<String, dynamic>?> Function(void Function(AiScanStage) onStage)? analyzeForTest;

  const AiScanScreen({
    super.key,
    required this.tripId,
    required this.paths,
    this.displayNames = const {},
    this.prepareForTest,
    this.analyzeForTest,
  });

  /// Fades in over the current screen, so the share panel or menu closing
  /// and this screen appearing read as one movement.
  static Route<void> route({
    required int tripId,
    required List<String> paths,
    Map<String, String> displayNames = const {},
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => AiScanScreen(tripId: tripId, paths: paths, displayNames: displayNames),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(curved), child: child),
        );
      },
    );
  }

  @override
  ConsumerState<AiScanScreen> createState() => _AiScanScreenState();
}

class _AiScanScreenState extends ConsumerState<AiScanScreen> {
  final _prepare = _Step('Preparing your bill');
  final _phoneText = _Step('Reading the text on your phone');
  final _gemini = _Step('Gemini is reading the bill');
  final _fill = _Step('Filling in the expense');
  List<_Step> get _steps => [_prepare, _phoneText, _gemini, _fill];

  /// Prepared page images (copies in the bills folder).
  List<String>? _images;
  bool _finished = false;
  bool _leaving = false;
  String? _error;
  int _run = 0;

  static const _hints = [
    'Looking for the total amount…',
    'Checking the bill date…',
    'Finding the city…',
    'Picking a category…',
    'Reading the merchant name…',
  ];
  int _hint = 0;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    // Start once the route has faded in, so the first frames stay smooth.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 250), _start);
    });
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  void _set(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  /// Runs [work] but keeps the step on screen for at least [min], so quick
  /// steps are still readable instead of flickering past.
  Future<T> _paced<T>(Future<T> work, [Duration min = const Duration(milliseconds: 550)]) async {
    final results = await Future.wait<dynamic>([work, Future.delayed(min)]);
    return results.first as T;
  }

  Future<void> _start() async {
    final run = ++_run;
    _set(() {
      _error = null;
      _finished = false;
      for (final s in _steps) {
        if (s == _prepare && _images != null) continue;
        s
          ..state = _StepState.pending
          ..detail = null;
      }
    });

    try {
      // 1. Copy photos into the app (off the UI thread) and turn PDF pages
      //    into images. PDFs over the page limit ask first.
      if (_images == null) {
        final hasPdf = widget.paths.any((p) => p.toLowerCase().endsWith('.pdf'));
        _set(() {
          _prepare.state = _StepState.active;
          _prepare.detail = hasPdf ? 'Turning PDF pages into pictures' : 'Optimising the photo';
        });
        final images = await _paced(
          widget.prepareForTest?.call() ?? PdfImport.toImages(context, widget.paths, displayNames: widget.displayNames),
        );
        if (!mounted || run != _run) return;
        if (images == null) {
          // Cancelled at the PDF page-limit question.
          Navigator.pop(context);
          return;
        }
        if (images.isEmpty) {
          _fail(_prepare, "This file couldn't be added. Try sharing it again, or a photo of the bill.");
          return;
        }
        _set(() {
          _images = images;
          _prepare.state = _StepState.done;
          _prepare.detail = images.length == 1
              ? '1 picture ready'
              : '${images.length} pages ready${images.length > 6 ? ' (first 6 are read)' : ''}';
        });
      }
      final images = _images!;

      // 2–3. Key, model and trip cities load quickly; then Gemini reads.
      var model = 'Gemini';
      var tripCities = const <String>[];
      void onStage(AiScanStage stage) {
        if (!mounted || run != _run) return;
        switch (stage) {
          case AiScanStage.readingTextOnPhone:
            _set(() {
              _phoneText.state = _StepState.active;
              _phoneText.detail = 'Quick check without uploading the picture';
            });
          case AiScanStage.askingGeminiWithText:
            _set(() {
              _phoneText.state = _StepState.done;
              _phoneText.detail = 'Text found, sending just the text';
              _startGemini();
            });
          case AiScanStage.askingGeminiWithImages:
            _set(() {
              if (_phoneText.state == _StepState.active || _phoneText.state == _StepState.done) {
                _phoneText.state = _StepState.done;
                _phoneText.detail = 'Sending the picture for a closer look';
              } else {
                _phoneText.state = _StepState.skipped;
                _phoneText.detail = images.length > 1
                    ? 'Not needed: Gemini reads the pages directly'
                    : 'Not needed: Gemini reads the picture directly';
              }
              _startGemini();
            });
        }
      }

      final Future<Map<String, dynamic>?> analysis;
      if (widget.analyzeForTest != null) {
        analysis = widget.analyzeForTest!(onStage);
      } else {
        final keys = await GeminiRepository().getKeys();
        final key = keys.firstWhereOrNull((k) => k.isActive);
        if (key == null) {
          _fail(_gemini, 'Add a Gemini API key in Settings › AI scanning to use AI-Scan.');
          return;
        }
        model = await ref.read(geminiModelProvider.future).catchError((_) => GeminiRepository.defaultModel);
        try {
          final trips = await ref.read(tripListProvider.future);
          tripCities = trips.firstWhereOrNull((t) => t.id == widget.tripId)?.cities ?? const [];
        } catch (_) {}
        if (!mounted || run != _run) return;
        analysis = GeminiService().analyzeBill(
          apiKey: key.apiKey,
          imagePaths: images,
          availableHeads: ExpenseConstants.heads,
          availableSubHeads: ExpenseConstants.subHeads,
          tripLocations: tripCities,
          modelName: model,
          onStage: onStage,
        );
      }
      final result = await _paced(analysis, const Duration(milliseconds: 900));
      _hintTimer?.cancel();
      if (!mounted || run != _run || _leaving) return;

      if (result == null) {
        _fail(_gemini, "Gemini couldn't read this bill. You can fill it in yourself; the bill stays attached.");
        return;
      }

      // 4. Clean up the answer and show what was found.
      final normalized = GeminiService.normalizeResult(result, tripCities: tripCities);
      _set(() {
        _gemini.state = _StepState.done;
        _gemini.detail = 'Read with $model';
        _fill.state = _StepState.active;
      });
      await Future.delayed(const Duration(milliseconds: 450));
      if (!mounted || run != _run || _leaving) return;
      _set(() {
        _fill.state = _StepState.done;
        _fill.detail = _summary(normalized);
        _finished = true;
      });
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted || run != _run || _leaving) return;
      _openForm(normalized);
    } catch (e) {
      _hintTimer?.cancel();
      if (!mounted || run != _run) return;
      final step = _steps.firstWhereOrNull((s) => s.state == _StepState.active) ?? _gemini;
      _fail(step, ErrorHandler.getUserFriendlyMessage(e));
    }
  }

  void _startGemini() {
    if (_gemini.state == _StepState.active) return;
    _gemini.state = _StepState.active;
    _gemini.detail = _hints.first;
    _hint = 0;
    _hintTimer?.cancel();
    _hintTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      _set(() {
        _hint = (_hint + 1) % _hints.length;
        if (_gemini.state == _StepState.active) _gemini.detail = _hints[_hint];
      });
    });
  }

  void _fail(_Step step, String message) {
    _hintTimer?.cancel();
    _set(() {
      step.state = _StepState.failed;
      step.detail = null;
      _error = message;
    });
  }

  String _summary(Map<String, dynamic> r) {
    final parts = <String>[];
    final amount = r['amount'];
    if (amount is num) parts.add(formatInr(amount.toDouble()));
    final head = r['head']?.toString();
    final sub = r['subHead']?.toString();
    if (head != null) parts.add(sub == null || sub.isEmpty ? head : '$head › $sub');
    return parts.isEmpty ? 'Check the details before saving' : parts.join(' · ');
  }

  /// Replaces this screen with the expense form, fading across.
  void _openForm(Map<String, dynamic>? aiResult) {
    if (_leaving || _images == null) return;
    _leaving = true;
    _hintTimer?.cancel();
    final images = _images!;
    if (aiResult != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Filled in from the bill. Check the details before saving.')));
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) =>
            ExpenseFormScreen(tripId: widget.tripId, initialData: {'billPaths': images, 'aiResult': ?aiResult}),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  /// Closing without an expense removes the copies made for this scan.
  void _close() {
    if (_leaving) return;
    _leaving = true;
    _hintTimer?.cancel();
    final created = (_images ?? const <String>[]).where((p) => !widget.paths.contains(p));
    for (final p in created) {
      try {
        final f = File(p);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final busy = !_finished && _error == null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: AppDesign.surfaceOf(context),
        appBar: AppBar(
          backgroundColor: AppDesign.surfaceOf(context),
          surfaceTintColor: Colors.transparent,
          leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: _close),
          title: const Text('AI-Scan', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  children: [
                    Center(
                      child: _BillScanPreview(
                        imagePath: _images?.firstOrNull ?? widget.paths.firstOrNull,
                        pageCount: _images?.length,
                        scanning: busy,
                        done: _finished,
                        failed: _error != null,
                      ),
                    ),
                    const Gap(28),
                    for (var i = 0; i < _steps.length; i++) _StepRow(step: _steps[i], isLast: i == _steps.length - 1),
                    if (_error != null) ...[const Gap(8), _ErrorCard(message: _error!)],
                  ],
                ),
              ),
              _bottomBar(context, busy),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(BuildContext context, bool busy) {
    final Widget child;
    if (_error != null) {
      child = Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _images == null ? _close : _start,
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(_images == null ? 'Close' : 'Try again'),
            ),
          ),
          const Gap(12),
          Expanded(
            child: FilledButton(
              onPressed: _images == null ? null : () => _openForm(null),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Fill in manually'),
            ),
          ),
        ],
      );
    } else {
      child = SizedBox(
        height: 52,
        child: Center(
          child: AnimatedOpacity(
            opacity: busy && _images != null ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: TextButton(
              onPressed: busy && _images != null
                  ? () {
                      _run++; // ignore the answer if it still arrives
                      _openForm(null);
                    }
                  : null,
              child: const Text('Fill in manually instead'),
            ),
          ),
        ),
      );
    }
    return Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: child);
  }
}

/// The bill with a scanning beam sweeping over it, a soft pulsing halo
/// behind, and a check mark when done.
class _BillScanPreview extends StatefulWidget {
  final String? imagePath;
  final int? pageCount;
  final bool scanning;
  final bool done;
  final bool failed;

  const _BillScanPreview({
    required this.imagePath,
    required this.pageCount,
    required this.scanning,
    required this.done,
    required this.failed,
  });

  @override
  State<_BillScanPreview> createState() => _BillScanPreviewState();
}

class _BillScanPreviewState extends State<_BillScanPreview> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _BillScanPreview old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (widget.scanning && !reduceMotion) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final green = tripStatusColor(context, 'Settled');
    final border = AppDesign.borderOf(context);
    const w = 176.0;
    const h = 232.0;

    final path = widget.imagePath;
    final isPdf = path != null && path.toLowerCase().endsWith('.pdf');
    final Widget placeholder = Container(
      color: AppDesign.surfaceElevatedOf(context),
      alignment: Alignment.center,
      child: Icon(
        isPdf ? Icons.picture_as_pdf_outlined : Icons.receipt_long_outlined,
        size: 56,
        color: AppDesign.textTertiaryOf(context),
      ),
    );
    Widget picture = placeholder;
    if (path != null && !isPdf) {
      picture = Image.file(
        File(path),
        key: ValueKey(path),
        fit: BoxFit.cover,
        width: w,
        height: h,
        cacheWidth: 528,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    }

    return SizedBox(
      width: w + 80,
      height: h + 40,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // Beam goes down then up; halo breathes twice per cycle.
          final beam = t < 0.5 ? t * 2 : 2 - t * 2;
          final eased = Curves.easeInOut.transform(beam);
          final halo = 0.5 + 0.5 * math.sin(t * 4 * math.pi);
          return Stack(
            alignment: Alignment.center,
            children: [
              // Halo
              AnimatedOpacity(
                opacity: widget.scanning ? 1 : 0,
                duration: const Duration(milliseconds: 400),
                child: Container(
                  width: w + 40 + 24 * halo,
                  height: h + 24 + 16 * halo,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    gradient: RadialGradient(colors: [primary.withValues(alpha: 0.16), primary.withValues(alpha: 0.0)]),
                  ),
                ),
              ),
              // Bill card
              Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: widget.done ? green : (widget.failed ? border : primary.withValues(alpha: 0.5)),
                    width: 1.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14.5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: picture),
                      if (widget.scanning) ...[
                        // Light wash above the beam, like a scanner's trail.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: eased * (h - 4) - 48,
                          height: 48,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: t < 0.5 ? Alignment.topCenter : Alignment.bottomCenter,
                                end: t < 0.5 ? Alignment.bottomCenter : Alignment.topCenter,
                                colors: [primary.withValues(alpha: 0.0), primary.withValues(alpha: 0.22)],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          top: eased * (h - 4),
                          height: 3,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: primary,
                              boxShadow: [
                                BoxShadow(color: primary.withValues(alpha: 0.6), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                          ),
                        ),
                      ],
                      // Done: soft green wash and a check that pops in.
                      AnimatedOpacity(
                        opacity: widget.done ? 1 : 0,
                        duration: const Duration(milliseconds: 300),
                        child: ColoredBox(color: green.withValues(alpha: 0.18)),
                      ),
                      Center(
                        child: AnimatedScale(
                          scale: widget.done ? 1 : 0,
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(color: green, shape: BoxShape.circle),
                            child: const Icon(Icons.check_rounded, color: Colors.white, size: 40),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if ((widget.pageCount ?? 0) > 1)
                Positioned(
                  top: 8,
                  right: 28,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.inverseSurface,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '${widget.pageCount} pages',
                      style: AppTextStyles.captionOf(
                        context,
                      ).copyWith(color: Theme.of(context).colorScheme.onInverseSurface, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One step: status mark, connector line to the next step, title and an
/// animated detail line.
class _StepRow extends StatelessWidget {
  final _Step step;
  final bool isLast;

  const _StepRow({required this.step, required this.isLast});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final green = tripStatusColor(context, 'Settled');
    final error = Theme.of(context).colorScheme.error;
    final tertiary = AppDesign.textTertiaryOf(context);
    final border = AppDesign.borderOf(context);

    final Widget mark = switch (step.state) {
      _StepState.pending => Container(
        key: const ValueKey('pending'),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: border, width: 2),
        ),
      ),
      _StepState.active => Padding(
        key: const ValueKey('active'),
        padding: const EdgeInsets.all(3),
        child: CircularProgressIndicator(strokeWidth: 2.5, color: primary),
      ),
      _StepState.done => Container(
        key: const ValueKey('done'),
        decoration: BoxDecoration(color: green, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
      ),
      _StepState.skipped => Container(
        key: const ValueKey('skipped'),
        decoration: BoxDecoration(color: border, shape: BoxShape.circle),
        child: Icon(Icons.remove_rounded, size: 18, color: tertiary),
      ),
      _StepState.failed => Container(
        key: const ValueKey('failed'),
        decoration: BoxDecoration(color: error, shape: BoxShape.circle),
        child: const Icon(Icons.close_rounded, size: 18, color: Colors.white),
      ),
    };

    final titleColor = switch (step.state) {
      _StepState.pending || _StepState.skipped => tertiary,
      _StepState.failed => error,
      _ => null,
    };

    return Semantics(
      liveRegion: step.state == _StepState.active,
      label:
          '${step.title}: ${switch (step.state) {
            _StepState.pending => 'waiting',
            _StepState.active => 'in progress',
            _StepState.done => 'done',
            _StepState.skipped => 'skipped',
            _StepState.failed => 'failed',
          }}${step.detail == null ? '' : '. ${step.detail}'}',
      excludeSemantics: true,
      child: Stack(
        children: [
          // Text decides the row height; the mark and connector line are
          // laid over it on the left.
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 28),
              child: Padding(
                padding: EdgeInsets.only(top: 3, bottom: isLast ? 0 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: AppTextStyles.bodyLargeOf(context).copyWith(
                        fontSize: 16,
                        fontWeight: step.state == _StepState.active ? FontWeight.w600 : FontWeight.w500,
                        color: titleColor,
                      ),
                      child: Text(step.title),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      alignment: Alignment.topLeft,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                        child: step.detail == null
                            ? const SizedBox(key: ValueKey('none'), width: double.infinity)
                            : Padding(
                                key: ValueKey(step.detail),
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  step.detail!,
                                  style: AppTextStyles.bodyMediumOf(
                                    context,
                                  ).copyWith(fontSize: 14, color: AppDesign.textSecondaryOf(context)),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!isLast)
            Positioned(
              left: 13,
              top: 32,
              bottom: 4,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                width: 2,
                color: step.state == _StepState.done ? green.withValues(alpha: 0.5) : border,
              ),
            ),
          Positioned(
            left: 0,
            top: 0,
            child: SizedBox.square(
              dimension: 28,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: mark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: error.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: error),
          const Gap(12),
          Expanded(child: Text(message, style: AppTextStyles.bodyMediumOf(context).copyWith(fontSize: 14))),
        ],
      ),
    );
  }
}
