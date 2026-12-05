import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/trip.dart';
import '../providers/connectivity_provider.dart';
import '../providers/gemini_provider.dart';
import '../providers/trip_provider.dart';
import '../screens/expense_form/expense_form.dart';
import '../core/services/biometric_service.dart';
import '../core/services/pdf_import.dart';
import '../core/services/share_intake_service.dart';
import '../core/services/share_session.dart';
import '../core/utils/permission_utils.dart';
import 'share_sheets.dart';

class SharingListener extends ConsumerStatefulWidget {
  final Widget child;

  const SharingListener({super.key, required this.child});

  @override
  ConsumerState<SharingListener> createState() => _SharingListenerState();
}

class _SharingListenerState extends ConsumerState<SharingListener>
    with WidgetsBindingObserver {
  List<SharedFile>? _pendingSharedFiles;

  /// Shares are processed strictly one after another so sheets never stack.
  Future<void> _shareQueue = Future.value();

  bool _initialShareChecked = false;
  bool _launchedWithShare = false;
  bool _launchPermissionsRequested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (ShareIntakeService.isSupported) {
      // Android nudges us when a share arrives while the app is running...
      ShareIntakeService.listen(_collectShare);
      // ...and we also collect at startup and on every resume (see
      // didChangeAppLifecycleState), so a share is never missed.
      _collectShare(initial: true);
    } else {
      _initialShareChecked = true;
      ShareSession.markInitialShareChecked(launchedWithShare: false);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeRequestLaunchPermissions();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ShareIntakeService.stopListening();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _collectShare();
  }

  /// Takes any share waiting in Android's share inbox.
  Future<void> _collectShare({bool initial = false}) async {
    final files = await ShareIntakeService.takePendingShare();
    if (initial) {
      _launchedWithShare = files.isNotEmpty;
      _initialShareChecked = true;
      ShareSession.markInitialShareChecked(launchedWithShare: _launchedWithShare);
    }
    if (files.isNotEmpty) _onSharedFiles(files);
    if (initial) _maybeRequestLaunchPermissions();
  }

  bool get _isLocked =>
      ref.read(appLockEnabledProvider) && !ref.read(isAppUnlockedProvider);

  /// Launch-time permission prompts are deferred until the app is unlocked and
  /// no share is being handled. A permission dialog pauses the activity, which
  /// cancels an in-progress biometric prompt and competes with share sheets.
  /// When the app was opened through a share we skip them for this session.
  void _maybeRequestLaunchPermissions() {
    if (!mounted || _launchPermissionsRequested) return;
    if (!_initialShareChecked || _launchedWithShare || _isLocked) return;
    _launchPermissionsRequested = true;
    _shareQueue = _shareQueue.then((_) async {
      if (mounted) await PermissionUtils.requestLaunchPermissions();
    });
  }

  void _onSharedFiles(List<SharedFile> files) {
    if (!mounted || files.isEmpty) return;

    // If app lock is enabled and session is currently locked, hold files until unlock.
    if (_isLocked) {
      debugPrint(
        'SharingListener: App is locked. Holding ${files.length} shared files until unlock.',
      );
      _pendingSharedFiles = files;
      ShareSession.hasPendingShare = true;
      return;
    }

    _enqueueShare(files);
  }

  void _enqueueShare(List<SharedFile> files) {
    ShareSession.begin(); // counted from queueing until the share is handled
    _shareQueue = _shareQueue.then((_) async {
      try {
        await _handleSharedFiles(files);
      } finally {
        ShareSession.end();
      }
    });
  }

  Future<void> _handleSharedFiles(List<SharedFile> files) async {
    if (!mounted) return;
    try {
      final trips = await _loadTrips();
      final activeTrips = trips.where((t) => t.status == 'Active').toList();
      if (activeTrips.isEmpty) {
        _showSnackBar('No active trips found to add expense to.');
        return;
      }

      Trip? trip = activeTrips.length == 1 ? activeTrips.first : null;
      if (trip == null) {
        if (!mounted) return;
        trip = await showShareTripPicker(context, activeTrips);
        if (trip == null) return; // User cancelled
      }

      final aiDisabledReason = await _aiDisabledReason();
      if (!mounted) return;
      final action = await showShareActionsSheet(
        context,
        tripName: trip.name,
        fileCount: files.length,
        aiDisabledReason: aiDisabledReason,
      );
      if (action == null || !mounted) return;

      if (action == ShareAction.addToExisting) {
        await _addToExistingExpense(trip, files);
      } else {
        final images = await _toImages(files);
        if (images == null || !mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => ExpenseFormScreen(
              tripId: trip!.id!,
              initialData: {
                'billPaths': images,
                if (action == ShareAction.aiScan) 'autoAnalyze': true,
              },
            ),
          ),
        );
      }
    } catch (e, st) {
      debugPrint('SharingListener: Failed to handle shared files: $e\n$st');
      _showSnackBar(
        'Could not open the shared file. Please try sharing it again.',
        isError: true,
      );
    }
  }

  /// Turns the shared files into images (each PDF page becomes one image,
  /// with the page-limit check). Null if the user cancelled.
  Future<List<String>?> _toImages(List<SharedFile> files) async {
    if (!mounted) return null;
    final images = await PdfImport.toImages(
      context,
      files.map((f) => f.path).toList(),
      displayNames: {for (final f in files) f.path: f.name},
    );
    if (images != null && images.isEmpty) {
      _showSnackBar('The shared file could not be added.', isError: true);
      return null;
    }
    return images;
  }

  Future<void> _addToExistingExpense(Trip trip, List<SharedFile> files) async {
    final expenses = await ref.read(expensesProvider(trip.id!).future);
    if (!mounted) return;
    final expense = await showExistingExpensePicker(
      context,
      trip: trip,
      expenses: expenses,
    );
    if (expense == null) return;

    final images = await _toImages(files);
    if (images == null || !mounted) return;

    final updated = expense.copyWith(billPaths: [...expense.billPaths, ...images]);
    await ref.read(expensesProvider(trip.id!).notifier).updateExpense(updated);
    if (!mounted) return;

    final label = (expense.notes?.trim().isNotEmpty ?? false)
        ? expense.notes!.trim()
        : (expense.subHead ?? expense.head);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${images.length} ${images.length == 1 ? 'image' : 'images'} to "$label".',
        ),
        action: SnackBarAction(
          label: 'Open',
          onPressed: () {
            if (!mounted) return;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) =>
                    ExpenseFormScreen(tripId: trip.id!, expense: updated),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Why AI-Scan can't be used right now, or null if it can.
  Future<String?> _aiDisabledReason() async {
    try {
      final keys = await ref.read(geminiKeysProvider.future);
      if (keys.firstWhereOrNull((k) => k.isActive) == null) {
        return 'Add a Gemini API key in Profile to use AI-Scan';
      }
    } catch (_) {
      return 'Gemini key could not be loaded';
    }
    if (!ref.read(isOnlineProvider)) return "You're offline";
    return null;
  }

  /// Reads trips, retrying once with a fresh load if the provider is in an
  /// error state (e.g. the database failed to open during cold start).
  Future<List<Trip>> _loadTrips() async {
    try {
      return await ref.read(tripListProvider.future);
    } catch (e) {
      debugPrint('SharingListener: Trip load failed ($e). Retrying once.');
      ref.invalidate(tripListProvider);
      return await ref.read(tripListProvider.future);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.orange : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Listen for biometric unlock: if there are pending shared files, process them immediately
    ref.listen<bool>(isAppUnlockedProvider, (previous, isUnlocked) {
      if (!isUnlocked) return;
      final pending = _pendingSharedFiles;
      _pendingSharedFiles = null;
      ShareSession.hasPendingShare = false;
      if (pending != null && pending.isNotEmpty) {
        ShareSession.begin(); // keep the share counted until it is queued
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (pending != null && pending.isNotEmpty) ShareSession.end();
        if (!mounted) return;
        if (pending != null && pending.isNotEmpty) {
          _enqueueShare(pending);
        }
        _maybeRequestLaunchPermissions();
      });
    });

    return widget.child;
  }
}
