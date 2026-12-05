import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../models/trip.dart';
import '../../models/expense.dart';
import '../../models/advance.dart';
import '../../providers/trip_provider.dart';
import '../../providers/user_provider.dart';
import '../../core/services/export_service.dart';
import '../../core/services/export_notification_service.dart';

import '../dashboard/widgets/trip_form_dialog.dart';
import '../expense_form/expense_form.dart';
import '../expense_form/add_expense_options_dialog.dart';
import '../expense_form/expense_detail_view.dart';
import '../../services/gemini_service.dart';
import '../../providers/gemini_provider.dart';
import '../../core/utils/image_utils.dart';
import '../../core/constants/expense_constants.dart';
import '../../core/theme/app_design.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/premium_icon.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/services/error_handler.dart';
import '../../core/utils/permission_utils.dart';
import '../../widgets/shimmer_loading.dart';
import 'widgets/trip_list_items.dart';
import '../../core/services/pdf_import.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  final Trip trip;
  const TripDetailsScreen({super.key, required this.trip});

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  late Trip _trip;

  @override
  void initState() {
    super.initState();
    _trip = widget.trip;
  }

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(expensesProvider(_trip.id!));
    final advancesAsync = ref.watch(advancesProvider(_trip.id!));
    final dateFormat = DateFormat('MMM dd, yyyy');

    return Scaffold(
      backgroundColor: AppDesign.surfaceOf(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: AppDesign.surfaceElevatedOf(context),
        title: Row(
          children: [
            PremiumIcon(
              svgPath: AppIcons.map,
              size: 24,
              color: AppDesign.textPrimaryOf(context),
            ),
            const Gap(12),
            Expanded(
              child: Text(
                _trip.name,
                style: AppTextStyles.headline2Of(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Builder(
            builder: (context) => Padding(
              padding: const EdgeInsets.only(right: AppDesign.appBarActionEndPadding),
              child: IconButton(
                icon: PremiumIcon(
                  svgPath: AppIcons.ellipsisVertical,
                  size: 24,
                  color: AppDesign.textPrimaryOf(context),
                ),
                onPressed: () => _showActionsMenu(context),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(expensesProvider(_trip.id!).future),
        child: CustomScrollView(
          slivers: [
            // Trip Info Line
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.screenHorizontalPadding,
                  vertical: 12,
                ),
                color: AppDesign.surfaceOf(context),
                child: _buildTripInfoLine(dateFormat),
              ),
            ),
            // Header Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(
                  left: AppDesign.screenHorizontalPadding,
                  right: AppDesign.screenHorizontalPadding,
                  top: 12,
                  bottom: AppDesign.sectionSpacing,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildActionButtons(context),
                    if (_trip.status == 'In-process') const Gap(24),
                    _buildSummaryCard(context, expensesAsync, ref),
                    const Gap(24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Expenses and Advances',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppDesign.textSecondaryOf(context),
                                letterSpacing: 1.2,
                              ),
                        ),
                        if (_trip.status == 'Active')
                          TextButton.icon(
                            onPressed: () => _showAddAdvanceDialog(context),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Advance'),
                          ),
                        if (_trip.status == 'In-process' &&
                            _trip.submittedAt != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppDesign.success.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_outline,
                                  color: AppDesign.success,
                                  size: 14,
                                ),
                                const Gap(4),
                                Text(
                                  'Submitted ${dateFormat.format(_trip.submittedAt!)}',
                                  style: const TextStyle(
                                    color: AppDesign.success,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_trip.status == 'Settled')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.verified_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 14,
                                ),
                                const Gap(4),
                                Text(
                                  'Settled${_trip.submittedAt != null ? ' ${dateFormat.format(_trip.submittedAt!)}' : ''}',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Expenses and Advances List
            expensesAsync.when(
              data: (expenses) {
                return advancesAsync.when(
                  data: (advances) {
                    final allItems = <_ListItemWrapper>[];
                    if (_trip.status == 'Active') {
                      // Active: expenses first (display_order), then advances by date DESC — so drag reorder applies to expenses
                      for (final e in expenses) {
                        allItems.add(_ListItemWrapper.expense(e));
                      }
                      final sortedAdv = List<Advance>.from(advances)
                        ..sort((a, b) => b.date.compareTo(a.date));
                      for (final a in sortedAdv) {
                        allItems.add(_ListItemWrapper.advance(a));
                      }
                    } else {
                      // Non-Active: combined, sort by date (most recent first)
                      for (final e in expenses) {
                        allItems.add(_ListItemWrapper.expense(e));
                      }
                      for (final a in advances) {
                        allItems.add(_ListItemWrapper.advance(a));
                      }
                      allItems.sort((a, b) {
                        final aDate = a.isExpense ? a.expense!.startDate : a.advance!.date;
                        final bDate = b.isExpense ? b.expense!.startDate : b.advance!.date;
                        return bDate.compareTo(aDate);
                      });
                    }

                    if (allItems.isEmpty) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 64,
                                color: AppDesign.textTertiaryOf(context),
                              ),
                              const Gap(16),
                              Text(
                                'No expenses or advances recorded yet',
                                style: TextStyle(
                                  color: AppDesign.textTertiaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    if (_trip.status == 'Active') {
                      return SliverReorderableList(
                        itemCount: allItems.length,
                        onReorderItem: (oldIndex, newIndex) {
                          final n = expenses.length;
                          if (oldIndex >= n || oldIndex < 0) return;
                          int newIdx = newIndex;
                          if (newIdx >= n) newIdx = n - 1;
                          if (newIdx < 0) newIdx = 0;
                          final reordered = List<Expense>.from(expenses);
                          final e = reordered.removeAt(oldIndex);
                          reordered.insert(newIdx, e);
                          ref.read(expensesProvider(_trip.id!).notifier).reorderExpenses(reordered);
                        },
                        itemBuilder: (context, index) {
                          final item = allItems[index];
                          if (item.isExpense) {
                            return ReorderableDelayedDragStartListener(
                              key: ValueKey('expense_${item.expense!.id}'),
                              index: index,
                              child: ExpenseListItemWidget(
                                expense: item.expense!,
                                onTap: () => _navigateToExpenseDetail(context, item.expense!),
                              ),
                            );
                          } else {
                            return AdvanceListItemWidget(
                              key: ValueKey('advance_${item.advance!.id}'),
                              advance: item.advance!,
                              onTap: () => _showAdvanceDialog(context, item.advance!),
                            );
                          }
                        },
                      );
                    }

                    return SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = allItems[index];
                        if (item.isExpense) {
                          return ExpenseListItemWidget(
                            key: ValueKey('expense_${item.expense!.id}'),
                            expense: item.expense!,
                            onTap: () => _navigateToExpenseDetail(context, item.expense!),
                          );
                        } else {
                          return AdvanceListItemWidget(
                            key: ValueKey('advance_${item.advance!.id}'),
                            advance: item.advance!,
                            onTap: () => _showAdvanceDialog(context, item.advance!),
                          );
                        }
                      }, childCount: allItems.length),
                    );
                  },
                  loading: () => SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDesign.screenHorizontalPadding,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate(const [
                        ExpenseCardSkeleton(),
                        ExpenseCardSkeleton(),
                        ExpenseCardSkeleton(),
                      ]),
                    ),
                  ),
                  error: (err, stack) => SliverFillRemaining(
                    child: Center(child: Text(ErrorHandler.getUserFriendlyMessage(err))),
                  ),
                );
              },
              loading: () => SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.screenHorizontalPadding,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate(const [
                    ExpenseCardSkeleton(),
                    ExpenseCardSkeleton(),
                    ExpenseCardSkeleton(),
                  ]),
                ),
              ),
              error: (err, stack) => SliverFillRemaining(
                child: Center(child: Text(ErrorHandler.getUserFriendlyMessage(err))),
              ),
            ),
            const SliverGap(80), // Space for FAB if needed
          ],
        ),
      ),
      floatingActionButton: _trip.status == 'Active'
          ? FloatingActionButton.extended(
              onPressed: () => _navigateToAddExpense(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Expense'),
            )
          : null,
    );
  }

  bool _canDeleteTrip(AsyncValue<List<Expense>> expensesAsync) {
    return expensesAsync.maybeWhen(
      data: (expenses) => expenses.isEmpty,
      orElse: () => false,
    );
  }

  Future<void> _showDeleteTripConfirmation(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Trip?'),
        content: Text(
          'Are you sure you want to delete "${_trip.name}"? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(tripListProvider.notifier).deleteTrip(_trip.id!);
        if (context.mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip deleted successfully')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Future<void> _showActionsMenu(BuildContext context) async {
    final expensesAsync = ref.read(expensesProvider(_trip.id!));
    final RenderBox button = context.findRenderObject() as RenderBox;
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(button.size.bottomRight(Offset.zero),
            ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    final value = await showMenu<String>(
      context: context,
      position: position,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
      ),
      color: AppDesign.surfaceElevatedOf(context),
      elevation: 8,
      items: [
        PopupMenuItem<String>(
          value: 'EDIT',
          padding: const EdgeInsets.symmetric(
            horizontal: AppDesign.smallSpacing,
            vertical: AppDesign.smallSpacing,
          ),
          child: Builder(
            builder: (context) {
              final textStyle = AppTextStyles.bodyMediumOf(context);
              final iconSize = textStyle.fontSize! + 2;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PremiumIcon(
                    svgPath: AppIcons.edit,
                    size: iconSize,
                    color: AppDesign.textPrimaryOf(context),
                  ),
                  const Gap(12),
                  Text(
                    'Edit Trip',
                    style: textStyle,
                  ),
                ],
              );
            },
          ),
        ),
        if (_canDeleteTrip(expensesAsync))
          PopupMenuItem<String>(
            value: 'DELETE',
            padding: const EdgeInsets.symmetric(
              horizontal: AppDesign.smallSpacing,
              vertical: AppDesign.smallSpacing,
            ),
            child: Builder(
              builder: (context) {
                final textStyle = AppTextStyles.bodyMediumOf(context);
                final iconSize = textStyle.fontSize! + 2;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: iconSize,
                      color: AppDesign.textPrimaryOf(context),
                    ),
                    const Gap(12),
                    Text(
                      'Delete Trip',
                      style: textStyle,
                    ),
                  ],
                );
              },
            ),
          ),
        PopupMenuItem<String>(
          value: 'UPDATE_STATE',
          padding: const EdgeInsets.symmetric(
            horizontal: AppDesign.smallSpacing,
            vertical: AppDesign.smallSpacing,
          ),
          child: Builder(
            builder: (context) {
              final textStyle = AppTextStyles.bodyMediumOf(context);
              final iconSize = textStyle.fontSize! + 2;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PremiumIcon(
                    svgPath: AppIcons.clock,
                    size: iconSize,
                    color: AppDesign.textPrimaryOf(context),
                  ),
                  const Gap(12),
                  Text(
                    'Update State',
                    style: textStyle,
                  ),
                ],
              );
            },
          ),
        ),
        PopupMenuItem<String>(
          value: 'EXCEL',
          padding: const EdgeInsets.symmetric(
            horizontal: AppDesign.smallSpacing,
            vertical: AppDesign.smallSpacing,
          ),
          child: Builder(
            builder: (context) {
              final textStyle = AppTextStyles.bodyMediumOf(context);
              final iconSize = textStyle.fontSize! + 2;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.table_chart_outlined,
                    size: iconSize,
                    color: AppDesign.textPrimaryOf(context),
                  ),
                  const Gap(12),
                  Text(
                    'Export Excel',
                    style: textStyle,
                  ),
                ],
              );
            },
          ),
        ),
        PopupMenuItem<String>(
          value: 'PDF',
          padding: const EdgeInsets.symmetric(
            horizontal: AppDesign.smallSpacing,
            vertical: AppDesign.smallSpacing,
          ),
          child: Builder(
            builder: (context) {
              final textStyle = AppTextStyles.bodyMediumOf(context);
              final iconSize = textStyle.fontSize! + 2;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    size: iconSize,
                    color: AppDesign.textPrimaryOf(context),
                  ),
                  const Gap(12),
                  Text(
                    'Export PDF',
                    style: textStyle,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );

    if (value == null || !context.mounted) return;
    
    switch (value) {
      case 'EDIT':
        _showEditDialog(context);
        break;
      case 'DELETE':
        _showDeleteTripConfirmation(context);
        break;
      case 'UPDATE_STATE':
        _showUpdateStateDialog(context);
        break;
      case 'EXCEL':
      case 'PDF':
        _handleExport(context, value);
        break;
    }
  }

  Future<void> _showEditDialog(BuildContext context) async {
    final updatedTrip = await showDialog<Trip>(
      context: context,
      builder: (ctx) => TripFormDialog(trip: _trip),
    );

    if (updatedTrip != null) {
      setState(() {
        _trip = updatedTrip;
      });
    }
  }

  Future<void> _showUpdateStateDialog(BuildContext context) async {
    // Map internal status to display status
    String getDisplayStatus(String internalStatus) {
      switch (internalStatus) {
        case 'Active':
          return 'Active';
        case 'In-process':
          return 'Submitted';
        case 'Settled':
          return 'Settled';
        default:
          return internalStatus;
      }
    }

    // Map display status to internal status
    String getInternalStatus(String displayStatus) {
      switch (displayStatus) {
        case 'Active':
          return 'Active';
        case 'Submitted':
          return 'In-process';
        case 'Settled':
          return 'Settled';
        default:
          return displayStatus;
      }
    }

    final currentDisplayStatus = getDisplayStatus(_trip.status);
    final dateFormat = DateFormat('MMM dd, yyyy • HH:mm:ss');

    final selectedStatus = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.cardBorderRadius),
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Update Trip State',
                style: AppTextStyles.headline2Of(context),
              ),
              const Gap(24),
              _StateTimeline(
                currentStatus: currentDisplayStatus,
                trip: _trip,
                dateFormat: dateFormat,
                onStatusSelected: (status) {
                  Navigator.pop(ctx, status);
                },
              ),
              const Gap(24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (selectedStatus != null && selectedStatus != currentDisplayStatus) {
      final newInternalStatus = getInternalStatus(selectedStatus);
      
      try {
        await ref.read(tripListProvider.notifier).updateTripStatus(
              _trip.id!,
              newInternalStatus,
            );

        // Refresh the trip
        final updatedTrips = await ref.read(tripListProvider.future);
        final updatedTrip = updatedTrips.firstWhere((t) => t.id == _trip.id);
        
        if (context.mounted) {
          setState(() {
            _trip = updatedTrip;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Trip state updated to $selectedStatus'),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Widget _buildTripInfoLine(DateFormat dateFormat) {
    // Map internal status to display status
    String getDisplayStatus(String internalStatus) {
      switch (internalStatus) {
        case 'Active':
          return 'Active';
        case 'In-process':
          return 'Submitted';
        case 'Settled':
          return 'Settled';
        default:
          return internalStatus;
      }
    }

    // Format date range
    final dateRange = _trip.endDate != null
        ? '${dateFormat.format(_trip.startDate)} - ${dateFormat.format(_trip.endDate!)}'
        : '${dateFormat.format(_trip.startDate)} • Ongoing';

    // Get number of locations
    final locationsCount = _trip.cities.length;
    final locationsText = locationsCount == 1 
        ? '1 Location'
        : '$locationsCount Locations';

    // Get current status
    final currentStatus = getDisplayStatus(_trip.status);

    return Row(
      children: [
        Text(
          dateRange,
          style: AppTextStyles.bodyMediumOf(context).copyWith(
            color: AppDesign.textSecondaryOf(context),
          ),
        ),
        Text(
          ' | ',
          style: AppTextStyles.bodyMediumOf(context).copyWith(
            color: AppDesign.textTertiaryOf(context),
          ),
        ),
        Text(
          locationsText,
          style: AppTextStyles.bodyMediumOf(context).copyWith(
            color: AppDesign.textSecondaryOf(context),
          ),
        ),
        Text(
          ' | ',
          style: AppTextStyles.bodyMediumOf(context).copyWith(
            color: AppDesign.textTertiaryOf(context),
          ),
        ),
        Text(
          currentStatus,
          style: AppTextStyles.bodyMediumOf(context).copyWith(
            color: AppDesign.textSecondaryOf(context),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Future<void> _handleExport(BuildContext context, String type) async {
    final expenses = ref.read(expensesProvider(_trip.id!)).value ?? [];
    final advances = ref.read(advancesProvider(_trip.id!)).value ?? [];

    try {
      if ((type == 'EXCEL' || type == 'PDF') && !kIsWeb && Platform.isAndroid) {
        await Permission.manageExternalStorage.request();
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Generating $type...'),
          duration: const Duration(seconds: 1),
        ),
      );

      // Fetch fresh user profile data from repository (not cached)
      final userRepository = ref.read(userRepositoryProvider);
      final userProfile = await userRepository.getUserProfile();

      final service = ExportService();
      String? filePath;
      String fileType;
      
      if (type == 'EXCEL') {
        fileType = 'Excel';
        filePath = await service.exportToExcel(_trip, expenses, userProfile: userProfile, advances: advances);
      } else if (type == 'PDF') {
        fileType = 'PDF';
        filePath = await service.exportToPdf(_trip, expenses, userProfile: userProfile);
      } else if (type == 'REOPEN') {
        if (context.mounted) {
          await _showReopenDialog(context);
        }
        return;
      } else {
        return;
      }

      // Show success message and notification (tap to open)
      if (context.mounted) {
        if (filePath != null) {
          final fileName = filePath.split(RegExp(r'[/\\]')).last;
          await ExportNotificationService().showExportReady(
            filePath: filePath,
            fileType: fileType,
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$fileType saved. Tap the notification to open $fileName'),
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          // Web platform
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$fileType file downloaded successfully'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  Future<void> _showReopenDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reopen Trip?'),
        content: const Text(
          'This will allow you to add or edit expenses for this trip again. Submitting it again will update the submission date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reopen'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(tripListProvider.notifier).reopenTrip(_trip.id!);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Trip reopened successfully')),
          );
          Navigator.pop(context); // Go back to dashboard
        }
      } catch (e) {
        if (context.mounted) {
          ErrorHandler.showError(context, e);
        }
      }
    }
  }

  Widget _buildActionButtons(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_trip.status == 'In-process')
          _buildPillButton(
            context: context,
            icon: const Icon(Icons.settings_backup_restore, size: 18),
            label: 'Reopen',
            onPressed: () => _handleExport(context, 'REOPEN'),
          ),
      ],
    );
  }

  Widget _buildPillButton({
    required BuildContext context,
    required Widget icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20), // Pill button - keep 20 for rounded shape
        ),
        side: BorderSide(
          color: AppDesign.primary.withValues(alpha: 0.3),
        ),
        foregroundColor: AppDesign.primary,
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    AsyncValue<List<Expense>> expensesAsync,
    WidgetRef ref,
  ) {
    final advancesAsync = ref.watch(advancesProvider(_trip.id!));

    final totalExpenses = expensesAsync.maybeWhen(
      data: (expenses) =>
          expenses.fold<double>(0, (sum, item) => sum + item.amount),
      orElse: () => 0.0,
    );

    final totalAdvances = advancesAsync.maybeWhen(
      data: (advances) =>
          advances.fold<double>(0, (sum, item) => sum + item.amount),
      orElse: () => 0.0,
    );

    // If no advances, show single card with only Expenses
    if (totalAdvances == 0) {
      final isDark = context.isDarkMode;
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: AppDesign.cardDecoration(
          context: context,
          borderRadius: AppDesign.cardBorderRadius,
        ).copyWith(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppDesign.success.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.account_balance_wallet_rounded,
                color: AppDesign.success,
                size: 28,
              ),
            ),
            const Gap(20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL SPENT',
                  style: AppTextStyles.captionOf(context).copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const Gap(4),
                Text(
                  '₹ ${NumberFormat('#,##,##0').format(totalExpenses.round())}',
                  style: AppTextStyles.headline1Of(context).copyWith(
                    fontSize: 28,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Show grouped card with Expenses, Advances, and Total Due
    final totalDue = totalExpenses - totalAdvances;
    return _GroupedSummaryCard(
      expenses: totalExpenses,
      advances: totalAdvances,
      totalDue: totalDue,
    );
  }

  void _showAddAdvanceDialog(BuildContext context) {
    final amountController = TextEditingController();
    final dateController = TextEditingController();
    final notesController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    final dateFormat = DateFormat('MMM dd, yyyy');

    dateController.text = dateFormat.format(selectedDate);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: AppDesign.screenHorizontalPadding,
          vertical: AppDesign.screenVerticalPadding,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.cardBorderRadius),
        ),
        child: Padding(
          padding: EdgeInsets.all(AppDesign.screenHorizontalPadding * 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add Advance',
                style: AppTextStyles.headline2Of(context),
                textAlign: TextAlign.center,
              ),
              const Gap(24),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: amountController,
                        decoration: InputDecoration(
                          labelText: 'Amount (₹)',
                          hintText: 'Enter advance amount',
                          prefixIcon: const Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: dateController,
                        decoration: InputDecoration(
                          labelText: 'Date',
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        readOnly: true,
                        onTap: () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: _trip.startDate.subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate != null) {
                            selectedDate = pickedDate;
                            dateController.text = dateFormat.format(selectedDate);
                          }
                        },
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: notesController,
                        decoration: InputDecoration(
                          labelText: 'Notes (Optional)',
                          hintText: 'Add any additional notes',
                          prefixIcon: const Icon(Icons.note_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        maxLines: 3,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            const Gap(8),
            FilledButton(
              onPressed: () async {
                final amountText = amountController.text.trim();
                if (amountText.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter an amount'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }

                final amount = double.tryParse(amountText);
                if (amount == null || amount <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid amount'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }

                // Save advance
                try {
                  final advance = Advance(
                    tripId: _trip.id!,
                    amount: amount,
                    date: selectedDate,
                    notes: notesController.text.trim().isEmpty 
                        ? null 
                        : notesController.text.trim(),
                    createdAt: DateTime.now(),
                  );

                  await ref.read(advancesProvider(_trip.id!).notifier).addAdvance(advance);
                  
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Advance of ₹${amount.toStringAsFixed(2)} recorded for ${dateFormat.format(selectedDate)}',
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ErrorHandler.showError(ctx, e);
                  }
                }
              },
              child: const Text('Add Advance'),
            ),
          ],
        ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAdvanceDialog(BuildContext context, Advance advance) {
    final amountController = TextEditingController(text: advance.amount.toStringAsFixed(0));
    final dateController = TextEditingController();
    final notesController = TextEditingController(text: advance.notes ?? '');
    DateTime selectedDate = advance.date;
    final dateFormat = DateFormat('MMM dd, yyyy');

    dateController.text = dateFormat.format(selectedDate);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: AppDesign.screenHorizontalPadding,
          vertical: AppDesign.screenVerticalPadding,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.cardBorderRadius),
        ),
        child: Padding(
          padding: EdgeInsets.all(AppDesign.screenHorizontalPadding * 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'View/Edit Advance',
                style: AppTextStyles.headline2Of(context),
                textAlign: TextAlign.center,
              ),
              const Gap(24),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: amountController,
                        decoration: InputDecoration(
                          labelText: 'Amount (₹)',
                          hintText: 'Enter advance amount',
                          prefixIcon: const Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        keyboardType: TextInputType.number,
                        style: AppTextStyles.bodyMediumOf(context),
                        enabled: _trip.status == 'Active',
                      ),
                      const Gap(16),
                      TextField(
                        controller: dateController,
                        decoration: InputDecoration(
                          labelText: 'Date',
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        readOnly: true,
                        onTap: _trip.status == 'Active' ? () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: _trip.startDate.subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate != null) {
                            selectedDate = pickedDate;
                            dateController.text = dateFormat.format(selectedDate);
                          }
                        } : null,
                        style: AppTextStyles.bodyMediumOf(context),
                      ),
                      const Gap(16),
                      TextField(
                        controller: notesController,
                        decoration: InputDecoration(
                          labelText: 'Notes (Optional)',
                          hintText: 'Add any additional notes',
                          prefixIcon: const Icon(Icons.note_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: AppDesign.borderOf(context)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
                            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                          ),
                        ),
                        maxLines: 3,
                        style: AppTextStyles.bodyMediumOf(context),
                        enabled: _trip.status == 'Active',
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_trip.status == 'Active')
                    TextButton(
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (context) => AlertDialog(
                            title: const Text('Delete Advance?'),
                            content: const Text(
                              'Are you sure you want to delete this advance entry?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );

                        if (confirmed == true && ctx.mounted) {
                          try {
                            await ref.read(advancesProvider(_trip.id!).notifier).deleteAdvance(advance.id!);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Advance deleted successfully')),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              ErrorHandler.showError(ctx, e);
                            }
                          }
                        }
                      },
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Delete'),
                    )
                  else
                    const SizedBox.shrink(),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                      if (_trip.status == 'Active') ...[
                        const Gap(8),
                        FilledButton(
                          onPressed: () async {
                            final amountText = amountController.text.trim();
                            if (amountText.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter an amount'),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                              return;
                            }

                            final amount = double.tryParse(amountText);
                            if (amount == null || amount <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter a valid amount'),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                              return;
                            }

                            // Update advance
                            try {
                              final updatedAdvance = advance.copyWith(
                                amount: amount,
                                date: selectedDate,
                                notes: notesController.text.trim().isEmpty 
                                    ? null 
                                    : notesController.text.trim(),
                              );

                              await ref.read(advancesProvider(_trip.id!).notifier).updateAdvance(updatedAdvance);
                              
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Advance updated successfully'),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                ErrorHandler.showError(ctx, e);
                              }
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToAddExpense(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => AddExpenseOptionsDialog(
        heads: ExpenseConstants.heads,
        onOptionSelected: (head, subHead, isAiScan) async {
          if (isAiScan) {
            _processAiScan(context);
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ExpenseFormScreen(
                  tripId: _trip.id!,
                  initialHead: head,
                  initialSubHead: subHead,
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _processAiScan(BuildContext context) async {
    final activeKeyAsync = ref.read(activeGeminiKeyProvider);
    final apiKey = activeKeyAsync.value?.apiKey;

    if (apiKey == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please configure an active Gemini API key in Profile settings first.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    // Show selection dialog for AI Scan source
    final parentContext = context;
    final List<String>? selectedPaths =
        await showModalBottomSheet<List<String>>(
          context: context,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Gap(12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppDesign.borderOf(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Gap(12),
                Text(
                  'AI Scan Source',
                  style: AppTextStyles.headline2Of(context).copyWith(
                    fontSize: 18,
                  ),
                ),
                const Gap(16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppDesign.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
                    ),
                    child: Icon(
                      Icons.document_scanner_outlined,
                      color: AppDesign.primary,
                    ),
                  ),
                  title: Text(
                    'Smart Scan (Camera or Gallery)',
                    style: AppTextStyles.bodyMediumOf(context),
                  ),
                  onTap: () async {
                    final cameraGranted = await PermissionUtils.requestCamera(parentContext);
                    if (!cameraGranted || !parentContext.mounted) return;
                    final galleryGranted = await PermissionUtils.requestGallery(parentContext);
                    if (!galleryGranted || !parentContext.mounted) return;
                    final paths = await ImageUtils.scanDocument(parentContext);
                    if (ctx.mounted) Navigator.pop(ctx, paths);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppDesign.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppDesign.smallBorderRadius + 2),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      color: AppDesign.primary,
                    ),
                  ),
                  title: Text(
                    'Upload PDF Document',
                    style: AppTextStyles.bodyMediumOf(context),
                  ),
                  onTap: () async {
                    final granted = await PermissionUtils.requestStorageForFiles(parentContext);
                    if (!granted || !parentContext.mounted) return;
                    final pdfPath = await ImageUtils.pickPdfFile();
                    if (pdfPath == null || !parentContext.mounted) return;
                    // Each page becomes an image; large PDFs ask first (page limit).
                    final paths = await PdfImport.toImages(parentContext, [pdfPath]);
                    if (ctx.mounted) Navigator.pop(ctx, paths ?? const <String>[]);
                  },
                ),
                const Gap(20),
              ],
            ),
          ),
        );

    if (selectedPaths == null || selectedPaths.isEmpty) return;

    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(AppDesign.screenHorizontalPadding * 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const Gap(16),
                Text(
                  'AI Analyzing Bill...',
                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final modelAsync = ref.read(geminiModelProvider);
    final selectedModel = modelAsync.value;

    final geminiService = GeminiService();
    // All pages are sent (the service caps at 6) so multi-page tickets and
    // folios are read the same way every time.
    final result = await geminiService.analyzeBill(
      apiKey: apiKey,
      imagePaths: selectedPaths,
      availableHeads: ExpenseConstants.heads,
      availableSubHeads: ExpenseConstants.subHeads,
      tripLocations: _trip.cities,
      modelName: selectedModel,
    );

    if (!context.mounted) return;
    Navigator.pop(context); // Close loading dialog

    // The form applies the cleaned-up result and builds the remark itself,
    // exactly as it does for files shared into the app.
    final initialData = <String, dynamic>{
      'billPaths': selectedPaths,
      if (result != null)
        'aiResult': GeminiService.normalizeResult(
          result,
          tripCities: _trip.cities,
        ),
    };

    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ExpenseFormScreen(tripId: _trip.id!, initialData: initialData),
      ),
    );
  }

  Future<void> _navigateToExpenseDetail(BuildContext context, Expense expense) async {
    final shouldEdit = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => ExpenseDetailViewScreen(
          expense: expense,
          trip: _trip,
        ),
      ),
    );
    if (shouldEdit == true && _trip.status == 'Active' && context.mounted) {
      _navigateToEditExpense(context, expense);
    }
  }

  void _navigateToEditExpense(BuildContext context, Expense expense) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ExpenseFormScreen(tripId: _trip.id!, expense: expense),
      ),
    );
  }
}

class _StateTimeline extends StatelessWidget {
  final String currentStatus;
  final Trip trip;
  final DateFormat dateFormat;
  final Function(String) onStatusSelected;

  const _StateTimeline({
    required this.currentStatus,
    required this.trip,
    required this.dateFormat,
    required this.onStatusSelected,
  });

  @override
  Widget build(BuildContext context) {
    // Get status index: Active=0, Submitted=1, Settled=2
    int getStatusIndex(String status) {
      switch (status) {
        case 'Active':
          return 0;
        case 'Submitted':
          return 1;
        case 'Settled':
          return 2;
        default:
          return 0;
      }
    }

    final currentIndex = getStatusIndex(currentStatus);
    final states = ['Active', 'Submitted', 'Settled'];

    // Get timestamp for each state
    DateTime? getStateTimestamp(String status) {
      switch (status) {
        case 'Active':
          return trip.lastModifiedAt;
        case 'Submitted':
          return trip.submittedAt;
        case 'Settled':
          // For settled, use submittedAt if available, otherwise lastModifiedAt
          return trip.submittedAt ?? trip.lastModifiedAt;
        default:
          return null;
      }
    }

    // Check if a state is selectable
    bool checkIsSelectable(int index) {
      // Can select next state (forward one step)
      if (index == currentIndex + 1) return true;
      // Can select any previous state (backward multiple steps)
      if (index < currentIndex) return true;
      return false;
    }

    final primaryColor = Theme.of(context).colorScheme.primary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Shared vertical timeline line
        Column(
          children: states.asMap().entries.map((entry) {
            final index = entry.key;
            final isPast = index <= currentIndex;
            final isCurrent = states[index] == currentStatus;
            
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPast
                        ? primaryColor
                        : AppDesign.borderOf(context),
                    border: isCurrent
                        ? Border.all(color: primaryColor, width: 3)
                        : null,
                  ),
                  child: isPast && !isCurrent
                      ? const Icon(
                          Icons.check,
                          size: 16,
                          color: Colors.white,
                        )
                      : null,
                ),
                if (index < states.length - 1)
                  Container(
                    width: 2,
                    height: 60,
                    color: isPast ? primaryColor : AppDesign.borderOf(context),
                  ),
              ],
            );
          }).toList(),
        ),
        const Gap(16),
        // State details
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: states.asMap().entries.map((entry) {
              final index = entry.key;
              final status = entry.value;
              final isCurrent = status == currentStatus;
              final isSelectable = checkIsSelectable(index);
              final timestamp = getStateTimestamp(status);
              final isPast = index <= currentIndex;

              return InkWell(
                onTap: isSelectable ? () => onStatusSelected(status) : null,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: index == 0 ? 0 : 12,
                    bottom: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  status,
                                  style: AppTextStyles.bodyLargeOf(context).copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isSelectable || isCurrent
                                        ? AppDesign.textPrimaryOf(context)
                                        : AppDesign.textTertiaryOf(context),
                                  ),
                                ),
                                if (isCurrent) ...[
                                  const Gap(8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primaryColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Current',
                                      style: AppTextStyles.captionOf(context).copyWith(
                                        color: primaryColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (timestamp != null) ...[
                              const Gap(4),
                              Text(
                                dateFormat.format(timestamp),
                                style: AppTextStyles.bodySmallOf(context).copyWith(
                                  color: AppDesign.textSecondaryOf(context),
                                ),
                              ),
                            ] else if (!isPast) ...[
                              const Gap(4),
                              Text(
                                'Not yet updated',
                                style: AppTextStyles.bodySmallOf(context).copyWith(
                                  color: AppDesign.textTertiaryOf(context),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (isSelectable && !isCurrent)
                        Icon(
                          Icons.arrow_forward_ios,
                          size: 16,
                          color: primaryColor,
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// Helper class to combine expenses and advances in a single list
class _ListItemWrapper {
  final Expense? expense;
  final Advance? advance;
  final bool isExpense;

  _ListItemWrapper.expense(this.expense)
      : advance = null,
        isExpense = true;

  _ListItemWrapper.advance(this.advance)
      : expense = null,
        isExpense = false;
}

class _GroupedSummaryCard extends StatelessWidget {
  final double expenses;
  final double advances;
  final double totalDue;

  const _GroupedSummaryCard({
    required this.expenses,
    required this.advances,
    required this.totalDue,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDesign.cardDecoration(
        context: context,
        borderRadius: AppDesign.cardBorderRadius,
      ).copyWith(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatItem(
              context: context,
              value: '₹ ${NumberFormat('#,##,##0').format(expenses.round())}',
              label: 'Expenses',
              color: AppDesign.success,
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: AppDesign.borderOf(context),
          ),
          Expanded(
            child: _buildStatItem(
              context: context,
              value: '₹ ${NumberFormat('#,##,##0').format(advances.round())}',
              label: 'Advances',
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: AppDesign.borderOf(context),
          ),
          Expanded(
            child: _buildStatItem(
              context: context,
              value: '₹ ${NumberFormat('#,##,##0').format(totalDue.round())}',
              label: 'Total Due',
              color: totalDue < 0 ? AppDesign.error : AppDesign.success,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required BuildContext context,
    required String value,
    required String label,
    required Color color,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTextStyles.headline2Of(context).copyWith(
            fontSize: 20,
            height: 1.1,
            color: color,
          ),
        ),
        const Gap(4),
        Text(
          label,
          style: AppTextStyles.bodySmallOf(context).copyWith(
            fontWeight: FontWeight.w600,
            color: AppDesign.textSecondaryOf(context),
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
