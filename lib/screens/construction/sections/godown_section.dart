import 'package:flutter/material.dart';

import '../../../core/controllers/construction_controller.dart';
import '../../../core/services/material_bill_reader.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/app_user.dart';
import '../../../models/construction.dart';
import '../../../models/godown.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_form_sheet.dart';
import '../../../widgets/list_table_switcher.dart';
import '../../booking/widgets/booking_widgets.dart';
import '../../dashboard/widgets/dashboard_panel.dart';
import '../../dashboard/widgets/dashboard_stats.dart';
import '../../dashboard/widgets/report_table.dart';
import '../widgets/bill_scan.dart';
import '../widgets/construction_forms.dart';
import '../widgets/godown_forms.dart';
import '../widgets/material_bill_form.dart';

/// GodownSection is the Godown Stock page: each site's godown, picked at the
/// top. Material bought in bulk (cement, sand, steel) comes in by hand or
/// from a scanned bill, is issued to the houses on that site, and its
/// suppliers are paid here rather than by each house.
class GodownSection extends StatefulWidget {
  final ConstructionController controller;
  final AppUser user;
  final bool wide;

  const GodownSection({super.key, required this.controller, required this.user, required this.wide});

  @override
  State<GodownSection> createState() => _GodownSectionState();
}

class _GodownSectionState extends State<GodownSection> {
  String? _siteId;
  bool _readingBill = false;

  ConstructionController get _controller => widget.controller;

  /// The picked godown, or the first one.
  Godown? _godown(List<Godown> godowns) {
    for (final g in godowns) {
      if (g.siteId == _siteId) return g;
    }
    return godowns.firstOrNull;
  }

  /// Houses on [godown]'s site this user works on.
  List<ConstructionProject> _housesOf(Godown godown) => [
    for (final p in _controller.projectsFor(widget.user))
      if (p.booking.siteId == godown.siteId) p,
  ]..sort((a, b) => a.booking.plotNumber.compareTo(b.booking.plotNumber));

  // Actions

  Future<void> _addPurchase(Godown godown) {
    return showAppForm(
      context,
      MaterialForm(
        newId: _controller.newId('gp'),
        title: 'Buy into Godown',
        subtitle: '${godown.siteName} godown',
        onSubmit: (item) async {
          if (!await runSave(context, () => _controller.addGodownPurchase(godown.siteId, item)) || !mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, '${MoneyText.plain(item.quantity)} ${item.unit} of ${item.name} added to the godown.');
        },
      ),
    );
  }

  Future<void> _scanBill(Godown godown, {required bool camera}) => scanMaterialBill(
    context,
    controller: _controller,
    camera: camera,
    earlierBill: (file) => godown.earlierBill(file: file),
    save: (bill, items, allowDuplicate) =>
        _controller.addGodownBill(godown.siteId, bill, items, allowDuplicate: allowDuplicate),
    onReading: (reading) {
      if (mounted) setState(() => _readingBill = reading);
    },
  );

  Future<void> _issue(Godown godown, {String? itemId}) {
    final houses = _housesOf(godown);
    return showAppForm(
      context,
      IssueStockForm(
        godown: godown,
        houses: houses,
        itemId: itemId,
        onSubmit: (request) async {
          final saved = await runSave(
            context,
            () => _controller.issueStock(
              godown.siteId,
              itemId: request.itemId,
              bookingId: request.bookingId,
              quantity: request.quantity,
              date: request.date,
              note: request.note,
              issuedBy: widget.user.name,
            ),
          );
          if (!saved || !mounted) return;
          Navigator.of(context).pop();
          final item = godown.itemById(request.itemId);
          final house = houses.where((h) => h.id == request.bookingId).firstOrNull;
          showAppMessage(
            context,
            '${MoneyText.plain(request.quantity)} ${item?.unit ?? ''} of ${item?.name ?? 'stock'} '
            'issued to Plot ${house?.booking.plotNumber ?? ''}.',
          );
        },
      ),
    );
  }

  Future<void> _pay(Godown godown, GodownItem item) {
    return showAppForm(
      context,
      GodownPaymentForm(
        item: item,
        due: godown.dueFor(item.id),
        newId: _controller.newId('gpay'),
        onSubmit: (payment) async {
          if (!await runSave(context, () => _controller.addGodownPayment(godown.siteId, payment)) || !mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, '${MoneyText.full(payment.amount)} paid for ${item.name}.');
        },
      ),
    );
  }

  Future<void> _history(Godown godown, GodownItem item) {
    return showDialog<void>(
      context: context,
      builder: (context) => Theme(
        data: AppTheme.lightTheme,
        child: Dialog(
          key: const ValueKey('godown-history'),
          backgroundColor: AppColors.pureWhite,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600, maxHeight: 680),
            child: _ItemHistory(listenable: _controller, godown: godown, itemId: item.id),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final godowns = _controller.godowns;
    final godown = _godown(godowns);
    if (godown == null) {
      return const EmptyNote(
        icon: Icons.warehouse_outlined,
        text: 'No sites yet. Each site gets a godown for the houses built on it.',
      );
    }
    final wide = widget.wide;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPicker(godowns, godown),
        const SizedBox(height: 12),
        StatCardGrid(
          columns: wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.inventory_2_outlined,
              color: AppColors.primary,
              label: 'Stock Value',
              value: MoneyText.short(godown.stockValue),
              caption: '${godown.items.where((i) => i.stock > 0).length} materials in stock',
            ),
            StatCard(
              icon: Icons.local_shipping_outlined,
              color: AppColors.accentGold,
              label: 'Issued to Houses',
              value: MoneyText.short(godown.issuedTotal),
              caption: '${godown.issues.length} issues',
            ),
            StatCard(
              icon: Icons.north_east_rounded,
              color: AppColors.success,
              label: 'Paid to Suppliers',
              value: MoneyText.short(godown.paidTotal),
              caption: 'Of ${MoneyText.short(godown.purchasedTotal)} bought',
            ),
            StatCard(
              icon: Icons.pending_actions_rounded,
              color: AppColors.error,
              label: 'Due to Suppliers',
              value: MoneyText.short(godown.dueTotal),
              caption: 'Unpaid godown bills',
            ),
          ],
        ),
        SizedBox(height: wide ? 16 : 12),
        DashboardPanel(
          title: 'Stock',
          subtitle: 'Bought in, issued to houses, and what is left',
          child: _StockList(
            godown: godown,
            tools: _buildTools(godown),
            onIssue: (item) => _issue(godown, itemId: item.id),
            onPay: (item) => _pay(godown, item),
            onHistory: (item) => _history(godown, item),
          ),
        ),
        SizedBox(height: wide ? 16 : 12),
        DashboardPanel(
          title: 'Issued to Houses',
          subtitle: 'Stock sent from this godown, newest first',
          child: _IssueList(issues: godown.issues),
        ),
      ],
    );
  }

  /// The godown picker: one godown per site.
  Widget _buildPicker(List<Godown> godowns, Godown godown) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: AppDropdown<String>(
        key: const ValueKey('godown-site'),
        label: 'Godown',
        value: godown.siteId,
        prefixIcon: const Icon(Icons.warehouse_outlined),
        items: [
          for (final g in godowns)
            AppDropdownOption(
              value: g.siteId,
              title: '${g.siteName} Godown',
              subtitle: '${g.items.where((i) => i.stock > 0).length} materials in stock',
            ),
        ],
        onChanged: (siteId) => setState(() => _siteId = siteId),
      ),
    );
  }

  Widget _buildTools(Godown godown) {
    Widget fit(Widget button) => IntrinsicWidth(child: button);
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          fit(
            AppButton.primary(
              key: const ValueKey('godown-issue'),
              text: 'Issue to House',
              width: null,
              height: 40,
              icon: const Icon(Icons.local_shipping_outlined, color: AppColors.pureWhite, size: 18),
              onPressed: godown.items.any((i) => i.stock > 0) ? () => _issue(godown) : null,
            ),
          ),
          fit(
            AppButton.outline(
              key: const ValueKey('godown-purchase'),
              text: 'Add Purchase',
              width: null,
              height: 40,
              icon: Icon(Icons.add_box_outlined, color: AppColors.primary, size: 18),
              onPressed: () => _addPurchase(godown),
            ),
          ),
          fit(
            AppButton.outline(
              key: const ValueKey('godown-bill-upload'),
              text: MaterialBillReader.canCapture || _controller.readsBillsOnServer
                  ? 'Scan Bill (PDF / Photo)'
                  : 'Scan Bill (PDF)',
              width: null,
              height: 40,
              icon: Icon(Icons.document_scanner_outlined, color: AppColors.primary, size: 18),
              onPressed: _readingBill ? null : () => _scanBill(godown, camera: false),
            ),
          ),
          if (MaterialBillReader.canCapture)
            fit(
              AppButton.outline(
                key: const ValueKey('godown-bill-camera'),
                text: 'Photograph Bill',
                width: null,
                height: 40,
                icon: Icon(Icons.photo_camera_outlined, color: AppColors.primary, size: 18),
                onPressed: _readingBill ? null : () => _scanBill(godown, camera: true),
              ),
            ),
          if (_readingBill)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                ),
                const SizedBox(width: 8),
                Text('Reading the bill…', style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight)),
              ],
            ),
        ],
      ),
    );
  }
}

/// The godown's materials: in stock, bought and issued, and what is owed.
class _StockList extends StatelessWidget {
  final Godown godown;
  final Widget tools;
  final ValueChanged<GodownItem> onIssue;
  final ValueChanged<GodownItem> onPay;
  final ValueChanged<GodownItem> onHistory;

  const _StockList({
    required this.godown,
    required this.tools,
    required this.onIssue,
    required this.onPay,
    required this.onHistory,
  });

  Widget _actions(GodownItem item, double size) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: ValueKey('godown-issue-${item.id}'),
        tooltip: 'Issue to House',
        onPressed: item.stock > 0 ? () => onIssue(item) : null,
        icon: Icon(Icons.local_shipping_outlined, size: size, color: item.stock > 0 ? AppColors.primary : null),
      ),
      IconButton(
        key: ValueKey('godown-pay-${item.id}'),
        tooltip: 'Pay Supplier',
        onPressed: godown.dueFor(item.id) > 0 ? () => onPay(item) : null,
        icon: Icon(Icons.payments_outlined, size: size, color: godown.dueFor(item.id) > 0 ? AppColors.primary : null),
      ),
      IconButton(
        key: ValueKey('godown-history-${item.id}'),
        tooltip: 'Purchases',
        onPressed: () => onHistory(item),
        icon: Icon(Icons.history_rounded, size: size, color: AppColors.primary),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final items = godown.items;
    return ListTableSwitcher(
      id: 'godown-stock',
      leading: tools,
      empty: items.isEmpty
          ? const EmptyNote(
              icon: Icons.warehouse_outlined,
              text: 'The godown is empty. Add a purchase, or scan a supplier\'s bill.',
            )
          : null,
      list: (_) => CardWrap(
        minCardWidth: 320,
        gap: 12,
        children: [for (final item in items) _buildCard(item)],
      ),
      table: (_) => ReportTable(
        minWidth: 1100,
        columns: const [
          ReportColumn('Material', flex: 1.8),
          ReportColumn('In Stock', flex: 1),
          ReportColumn('Bought', flex: 0.9),
          ReportColumn('Issued', flex: 0.9),
          ReportColumn('Latest Rate', flex: 0.9, numeric: true),
          ReportColumn('Stock Value', flex: 1, numeric: true),
          ReportColumn('Due', flex: 0.9, numeric: true),
          ReportColumn('', flex: 1.2, numeric: true),
        ],
        rowKeys: [for (final item in items) ValueKey('godown-row-${item.id}')],
        rows: [
          for (final item in items)
            [
              ReportTable.text(item.name, bold: true),
              ReportTable.text(
                '${MoneyText.plain(item.stock)} ${item.unit}',
                bold: true,
                color: item.stock > 0 ? AppColors.success : AppColors.error,
              ),
              ReportTable.text('${MoneyText.plain(item.purchased)} ${item.unit}'),
              ReportTable.text('${MoneyText.plain(item.issued)} ${item.unit}'),
              ReportTable.text(MoneyText.exact(item.rate)),
              ReportTable.text(MoneyText.full(item.stockValue)),
              ReportTable.text(MoneyText.full(godown.dueFor(item.id)), color: AppColors.error),
              FittedBox(fit: BoxFit.scaleDown, child: _actions(item, 18)),
            ],
        ],
      ),
    );
  }

  Widget _buildCard(GodownItem item) {
    final share = item.purchased <= 0 ? 0.0 : (item.stock / item.purchased).clamp(0.0, 1.0);
    return Container(
      key: ValueKey('godown-item-${item.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall.copyWith(
                        color: AppColors.textPrimaryLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [
                        'Latest ${MoneyText.exact(item.rate)}/${item.unit}',
                        if (item.supplier.isNotEmpty) item.supplier,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight),
                    ),
                  ],
                ),
              ),
              BookingChip(
                label: '${MoneyText.plain(item.stock)} ${item.unit} left',
                icon: Icons.inventory_2_outlined,
                color: item.stock > 0 ? AppColors.success : AppColors.error,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              backgroundColor: AppColors.mint.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation(AppColors.primary),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Figure('Bought', '${MoneyText.plain(item.purchased)} ${item.unit}'),
              _Figure('Issued', '${MoneyText.plain(item.issued)} ${item.unit}'),
              _Figure('Due', MoneyText.full(godown.dueFor(item.id)), color: AppColors.error),
            ],
          ),
          Align(alignment: Alignment.centerRight, child: _actions(item, 20)),
        ],
      ),
    );
  }
}

/// Stock sent to houses, newest first.
class _IssueList extends StatelessWidget {
  final List<StockIssue> issues;

  const _IssueList({required this.issues});

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) {
      return const EmptyNote(icon: Icons.local_shipping_outlined, text: 'Nothing issued to houses yet.');
    }
    final sorted = [...issues]..sort((a, b) => b.date.compareTo(a.date));
    return ListTableSwitcher(
      id: 'godown-issues',
      list: (_) => Column(children: [for (final issue in sorted) IssueRow(issue: issue, showHouse: true)]),
      table: (_) => ReportTable(
        minWidth: 900,
        columns: const [
          ReportColumn('Date', flex: 0.9),
          ReportColumn('Material', flex: 1.5),
          ReportColumn('Quantity', flex: 1),
          ReportColumn('To House', flex: 1.5),
          ReportColumn('Rate', flex: 0.8, numeric: true),
          ReportColumn('Amount', flex: 1, numeric: true),
          ReportColumn('By', flex: 1.1),
        ],
        rowKeys: [for (final issue in sorted) ValueKey('issue-row-${issue.id}')],
        rows: [
          for (final issue in sorted)
            [
              ReportTable.text(DateText.shortDate(issue.date)),
              ReportTable.text(issue.name, bold: true),
              ReportTable.text('${MoneyText.plain(issue.quantity)} ${issue.unit}'),
              ReportTable.text('Plot ${issue.plotNumber} · ${issue.customerName}'),
              ReportTable.text(MoneyText.exact(issue.rate)),
              ReportTable.text(MoneyText.full(issue.amount), bold: true),
              ReportTable.text(issue.issuedBy.isEmpty ? ReportTable.blank : issue.issuedBy),
            ],
        ],
      ),
    );
  }
}

/// One issue of godown stock: what, how much, when, and to which house.
class IssueRow extends StatelessWidget {
  final StockIssue issue;

  /// The godown shows which house it went to; a house does not need to.
  final bool showHouse;

  const IssueRow({super.key, required this.issue, this.showHouse = false});

  @override
  Widget build(BuildContext context) {
    final details = [
      DateText.shortDate(issue.date),
      if (showHouse) 'Plot ${issue.plotNumber}',
      'at ${MoneyText.exact(issue.rate)}',
      if (issue.issuedBy.isNotEmpty) 'by ${issue.issuedBy}',
      if (issue.note.isNotEmpty) issue.note,
    ].join(' · ');

    return Padding(
      key: ValueKey('issue-${issue.id}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.accentGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.local_shipping_outlined, size: 18, color: AppColors.accentGold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${MoneyText.plain(issue.quantity)} ${issue.unit} ${issue.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textPrimaryLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(color: AppColors.textMutedLight),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            MoneyText.full(issue.amount),
            style: AppTypography.titleSmall.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Every purchase of one godown item, newest first, with its bill.
class _ItemHistory extends StatelessWidget {
  final Listenable listenable;
  final Godown godown;
  final String itemId;

  const _ItemHistory({required this.listenable, required this.godown, required this.itemId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final item = godown.itemById(itemId);
        if (item == null) return const SizedBox.shrink();
        final purchases = item.history.reversed.toList();
        final issues = godown.issues.where((i) => i.itemId == itemId).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: AppTypography.titleLarge.copyWith(
                            color: AppColors.textPrimaryLight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${MoneyText.plain(item.purchased)} ${item.unit} bought · '
                          '${MoneyText.plain(item.issued)} issued · ${MoneyText.plain(item.stock)} left',
                          style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: AppColors.textSecondaryLight),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.lightBorder),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  _heading('Purchases'),
                  for (final receipt in purchases) _purchaseRow(context, receipt, item.unit),
                  if (issues.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _heading('Issued to Houses'),
                    for (final issue in issues) IssueRow(issue: issue, showHouse: true),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight, fontWeight: FontWeight.w700),
    ),
  );

  Widget _purchaseRow(BuildContext context, MaterialReceipt receipt, String unit) {
    final bill = godown.billById(receipt.billId ?? '');
    final details = [
      DateText.shortDate(receipt.date),
      if (receipt.supplier.isNotEmpty) receipt.supplier,
      if (receipt.billNumber.isNotEmpty) 'Bill ${receipt.billNumber}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${MoneyText.plain(receipt.quantity)} $unit at ${MoneyText.exact(receipt.rate)}',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textPrimaryLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(details, style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight)),
              ],
            ),
          ),
          Text(
            MoneyText.full(receipt.amount),
            style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w700),
          ),
          if (bill != null)
            TextButton(onPressed: () => showBillFile(context, bill.file), child: const Text('View Bill')),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _Figure(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, style: AppTypography.caption.copyWith(color: AppColors.textMutedLight)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.bodyMedium.copyWith(
                color: color ?? AppColors.textPrimaryLight,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
