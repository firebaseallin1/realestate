import 'package:flutter/material.dart';

import '../../core/api/json.dart';
import '../../core/controllers/construction_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../../models/supplier.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import '../dashboard/widgets/dashboard_stats.dart';
import '../dashboard/widgets/report_table.dart';
import '../payments/payments_section.dart';
import 'report_filters.dart';

/// Dues of one kind of payee, as of today.
class KindDues {
  final PayeeKind kind;
  int owed = 0;
  double billed = 0;
  double paid = 0;
  double due = 0;

  KindDues(this.kind);
}

/// What one supplier billed in a period, and what they are owed today.
class SupplierPurchases {
  final String name;
  int bills = 0;
  double purchased = 0;
  double paidInPeriod = 0;
  final double due;

  SupplierPurchases(this.name, this.due);
}

/// PayablesReport: what the company owes workers, contractors and
/// suppliers today, and what it bought and paid in a [ReportFilter]'s
/// period. Supplier purchases count by the delivery day.
class PayablesReport {
  final List<Payee> payees;

  /// Payments made in the period, newest first.
  final List<PaymentRecord> payments;
  final List<SupplierPurchases> suppliers;

  const PayablesReport._(this.payees, this.payments, this.suppliers);

  factory PayablesReport.build(
    List<Payee> payees,
    List<PaymentRecord> records,
    ReportFilter filter,
    DateTime today,
  ) {
    final payments =
        records.where((r) => filter.includes(r.date, today)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final suppliers = <SupplierPurchases>[];
    for (final p in payees) {
      final account = p.account;
      if (p.kind != PayeeKind.supplier || account == null) continue;
      final row = SupplierPurchases(p.name, p.due);
      for (final line in account.lines) {
        if (!filter.includes(line.date, today)) continue;
        row
          ..bills += 1
          ..purchased += fromPaise(line.amountPaise);
      }
      // Payments on one item carry the name typed on it, so match any of
      // the supplier's names.
      final keys = account.supplier?.keys ?? {supplierKey(p.name)};
      row.paidInPeriod = payments
          .where(
            (r) =>
                r.kind == PayeeKind.supplier &&
                keys.contains(supplierKey(r.payee)),
          )
          .fold(0.0, (sum, r) => sum + r.amount);
      if (row.bills > 0 || row.due > 0 || row.paidInPeriod > 0) {
        suppliers.add(row);
      }
    }
    suppliers.sort((a, b) {
      final byBought = b.purchased.compareTo(a.purchased);
      return byBought != 0 ? byBought : b.due.compareTo(a.due);
    });
    return PayablesReport._(payees, payments, suppliers);
  }

  double get due => payees.fold(0, (sum, p) => sum + p.due);

  double get paid => payments.fold(0, (sum, r) => sum + r.amount);

  double get purchased => suppliers.fold(0, (sum, s) => sum + s.purchased);

  /// Everyone still owed, largest first.
  List<Payee> get owed =>
      payees.where((p) => p.due > 0).toList()
        ..sort((a, b) => b.due.compareTo(a.due));

  List<KindDues> get byKind => [
    for (final kind in PayeeKind.values)
      payees.where((p) => p.kind == kind).fold(KindDues(kind), (row, p) {
        if (p.due > 0) row.owed++;
        return row
          ..billed += p.billed
          ..paid += p.paid
          ..due += p.due;
      }),
  ];

  double paidTo(PayeeKind kind) =>
      payments.where((r) => r.kind == kind).fold(0, (sum, r) => sum + r.amount);

  /// Every month from the first payment to the last, newest first, with
  /// what each kind of payee was paid.
  List<(DateTime, Map<PayeeKind, double>)> get byMonth {
    if (payments.isEmpty) return const [];
    final months = {
      for (final m in monthsBetween(payments.last.date, payments.first.date))
        m: {for (final kind in PayeeKind.values) kind: 0.0},
    };
    for (final r in payments) {
      final month = months[DateTime(r.date.year, r.date.month)]!;
      month[r.kind] = month[r.kind]! + r.amount;
    }
    return [for (final e in months.entries) (e.key, e.value)];
  }

  /// Payments by how they were made: (method, payments, amount).
  List<(PaymentMethod, int, double)> get byMethod => [
    for (final method in PaymentMethod.values)
      if (payments.where((r) => r.method == method) case final rows
          when rows.isNotEmpty)
        (method, rows.length, rows.fold(0.0, (sum, r) => sum + r.amount)),
  ];
}

/// PayablesReportSection: the Admin's report of what is owed and paid.
class PayablesReportSection extends StatefulWidget {
  final ConstructionController construction;
  final bool wide;

  /// Opens Transactions › Payments, where dues are paid.
  final VoidCallback onOpenPayments;

  /// For tests; defaults to today.
  final DateTime? today;

  const PayablesReportSection({
    super.key,
    required this.construction,
    required this.wide,
    required this.onOpenPayments,
    this.today,
  });

  @override
  State<PayablesReportSection> createState() => _PayablesReportSectionState();
}

class _PayablesReportSectionState extends State<PayablesReportSection> {
  ReportFilter _filter = const ReportFilter();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.construction,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final now = widget.today ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final c = widget.construction;
    final report = PayablesReport.build(
      Payee.all(c),
      PaymentRecord.all(c),
      _filter,
      today,
    );
    final gap = SizedBox(height: widget.wide ? 16 : 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportFilterBar(
          filter: _filter,
          onChanged: (f) => setState(() => _filter = f),
          today: today,
        ),
        gap,
        StatCardGrid(
          columns: widget.wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.error,
              label: 'Total Due',
              value: MoneyText.short(report.due),
              caption: '${report.owed.length} to pay, as of today',
            ),
            StatCard(
              icon: Icons.payments_rounded,
              color: AppColors.success,
              label: 'Paid',
              value: MoneyText.short(report.paid),
              caption: '${report.payments.length} payments in the period',
            ),
            StatCard(
              icon: Icons.local_shipping_outlined,
              color: AppColors.primaryBright,
              label: 'Supplier Purchases',
              value: MoneyText.short(report.purchased),
              caption: 'Delivered in the period',
            ),
            StatCard(
              icon: Icons.engineering_outlined,
              color: AppColors.accentGold,
              label: 'Wages Paid',
              value: MoneyText.short(
                report.paidTo(PayeeKind.worker) +
                    report.paidTo(PayeeKind.contractor),
              ),
              caption: 'Workers and contractors',
            ),
          ],
        ),
        gap,
        _kinds(report),
        gap,
        _owed(report),
        gap,
        _suppliers(report),
        gap,
        _months(report),
        gap,
        _methods(report),
      ],
    );
  }

  Widget _kinds(PayablesReport report) {
    final rows = report.byKind;
    return DashboardPanel(
      key: const ValueKey('payables-kinds'),
      title: 'Dues Today',
      subtitle: 'Earned or billed so far, paid and still due',
      child: ReportTable(
        minWidth: 680,
        columns: const [
          ReportColumn('Payee', flex: 1.4),
          ReportColumn('Owed', numeric: true),
          ReportColumn('Earned / Billed', flex: 1.4, numeric: true),
          ReportColumn('Paid', flex: 1.3, numeric: true),
          ReportColumn('Due', flex: 1.3, numeric: true),
        ],
        rows: [
          for (final r in rows)
            [
              ReportTable.text(r.kind.label, bold: true),
              ReportTable.text('${r.owed}'),
              ReportTable.text(MoneyText.full(r.billed)),
              ReportTable.text(
                MoneyText.full(r.paid),
                color: AppColors.success,
              ),
              ReportTable.text(
                MoneyText.full(r.due),
                bold: true,
                color: r.due > 0 ? AppColors.error : null,
              ),
            ],
        ],
        totals: [
          ReportTable.text('Total', bold: true),
          ReportTable.text('${report.owed.length}', bold: true),
          ReportTable.text(
            MoneyText.full(rows.fold(0.0, (sum, r) => sum + r.billed)),
            bold: true,
          ),
          ReportTable.text(
            MoneyText.full(rows.fold(0.0, (sum, r) => sum + r.paid)),
            bold: true,
          ),
          ReportTable.text(MoneyText.full(report.due), bold: true),
        ],
      ),
    );
  }

  Widget _owed(PayablesReport report) {
    final rows = report.owed;
    return DashboardPanel(
      key: const ValueKey('payables-owed'),
      title: 'Who Is Owed',
      subtitle: rows.isEmpty ? 'Everyone is paid up' : 'Largest dues first',
      trailing: TextButton.icon(
        key: const ValueKey('payables-open-payments'),
        onPressed: widget.onOpenPayments,
        icon: const Icon(Icons.open_in_new_rounded, size: 18),
        label: const Text('Pay'),
      ),
      child: ReportTable(
        minWidth: 820,
        columns: const [
          ReportColumn('Name', flex: 1.6),
          ReportColumn('Type', flex: 1),
          ReportColumn('Details', flex: 1.8),
          ReportColumn('Earned / Billed', flex: 1.3, numeric: true),
          ReportColumn('Paid', flex: 1.2, numeric: true),
          ReportColumn('Due', flex: 1.2, numeric: true),
        ],
        rows: [
          for (final p in rows)
            [
              ReportTable.text(p.name, bold: true),
              ReportTable.text(
                p.kind.singular,
                color: AppColors.textSecondaryLight,
              ),
              ReportTable.text(
                p.details.isEmpty ? ReportTable.blank : p.details,
                color: AppColors.textSecondaryLight,
              ),
              ReportTable.text(MoneyText.full(p.billed)),
              ReportTable.text(
                MoneyText.full(p.paid),
                color: AppColors.success,
              ),
              ReportTable.text(
                MoneyText.full(p.due),
                bold: true,
                color: AppColors.error,
              ),
            ],
        ],
      ),
    );
  }

  Widget _suppliers(PayablesReport report) {
    final rows = report.suppliers;
    return DashboardPanel(
      key: const ValueKey('payables-suppliers'),
      title: 'Supplier Purchases',
      subtitle: 'Delivered and paid in the period; due as of today',
      child: ReportTable(
        minWidth: 720,
        columns: const [
          ReportColumn('Supplier', flex: 1.8),
          ReportColumn('Deliveries', numeric: true),
          ReportColumn('Purchased', flex: 1.3, numeric: true),
          ReportColumn('Paid', flex: 1.3, numeric: true),
          ReportColumn('Due Today', flex: 1.3, numeric: true),
        ],
        rows: [
          for (final s in rows)
            [
              ReportTable.text(s.name, bold: true),
              ReportTable.text('${s.bills}'),
              ReportTable.text(MoneyText.full(s.purchased)),
              ReportTable.text(
                MoneyText.full(s.paidInPeriod),
                color: AppColors.success,
              ),
              ReportTable.text(
                MoneyText.full(s.due),
                color: s.due > 0 ? AppColors.error : null,
              ),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text(
                  '${rows.fold(0, (sum, s) => sum + s.bills)}',
                  bold: true,
                ),
                ReportTable.text(MoneyText.full(report.purchased), bold: true),
                ReportTable.text(
                  MoneyText.full(
                    rows.fold(0.0, (sum, s) => sum + s.paidInPeriod),
                  ),
                  bold: true,
                ),
                ReportTable.text(
                  MoneyText.full(rows.fold(0.0, (sum, s) => sum + s.due)),
                  bold: true,
                ),
              ],
      ),
    );
  }

  Widget _months(PayablesReport report) {
    final months = report.byMonth;
    return DashboardPanel(
      key: const ValueKey('payables-months'),
      title: 'Payments Month by Month',
      subtitle: 'What was paid out each month',
      child: ReportTable(
        minWidth: 720,
        columns: [
          const ReportColumn('Month', flex: 1.3),
          for (final kind in PayeeKind.values)
            ReportColumn(kind.label, flex: 1.2, numeric: true),
          const ReportColumn('Total', flex: 1.2, numeric: true),
        ],
        rows: [
          for (final (month, paid) in months)
            [
              ReportTable.text(monthLabel(month), bold: true),
              for (final kind in PayeeKind.values)
                ReportTable.text(MoneyText.full(paid[kind]!)),
              ReportTable.text(
                MoneyText.full(paid.values.fold(0.0, (a, b) => a + b)),
                bold: true,
              ),
            ],
        ],
        totals: months.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                for (final kind in PayeeKind.values)
                  ReportTable.text(
                    MoneyText.full(report.paidTo(kind)),
                    bold: true,
                  ),
                ReportTable.text(MoneyText.full(report.paid), bold: true),
              ],
      ),
    );
  }

  Widget _methods(PayablesReport report) {
    final methods = report.byMethod;
    return DashboardPanel(
      key: const ValueKey('payables-methods'),
      title: 'Payments by Method',
      subtitle: 'Paid in the period',
      child: ReportTable(
        minWidth: 520,
        columns: const [
          ReportColumn('Method', flex: 1.6),
          ReportColumn('Payments', numeric: true),
          ReportColumn('Amount', flex: 1.4, numeric: true),
          ReportColumn('Share', flex: 1.1, numeric: true),
        ],
        rows: [
          for (final (method, count, amount) in methods)
            [
              ReportTable.text(method.label, bold: true),
              ReportTable.text('$count'),
              ReportTable.text(MoneyText.full(amount)),
              ReportTable.percent(report.paid == 0 ? 0 : amount / report.paid),
            ],
        ],
        totals: methods.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.payments.length}', bold: true),
                ReportTable.text(MoneyText.full(report.paid), bold: true),
                const SizedBox.shrink(),
              ],
      ),
    );
  }
}
