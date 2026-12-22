import 'package:flutter/material.dart';

import '../../core/controllers/construction_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/date_text.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../../models/construction.dart';
import '../../models/labour.dart';
import '../../models/supplier.dart';
import '../../widgets/app_form_sheet.dart';
import '../../widgets/list_table_switcher.dart';
import '../booking/widgets/booking_widgets.dart';
import '../construction/widgets/labour_forms.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import '../dashboard/widgets/dashboard_stats.dart';
import '../dashboard/widgets/report_table.dart';
import 'supplier_forms.dart';

/// Who is paid.
enum PayeeKind {
  worker('Workers', 'Worker', Icons.engineering_outlined),
  contractor('Contractors', 'Contractor', Icons.groups_2_outlined),
  supplier('Suppliers', 'Supplier', Icons.local_shipping_outlined);

  const PayeeKind(this.label, this.singular, this.icon);

  final String label;
  final String singular;
  final IconData icon;
}

/// Someone owed money, and what they earned or billed.
class Payee {
  final PayeeKind kind;
  final String id;
  final String name;
  final String details;
  final double billed;
  final double paid;
  final double due;

  /// Set for suppliers; its supplier is null when not on the list yet.
  final SupplierAccount? account;

  const Payee({
    required this.kind,
    required this.id,
    required this.name,
    required this.details,
    required this.billed,
    required this.paid,
    required this.due,
    this.account,
  });

  bool get unlisted => account != null && account!.supplier == null;

  /// Everyone owed by the company: in-house workers and contractors for the
  /// days marked, and suppliers for what was bought from them.
  static List<Payee> all(ConstructionController controller) {
    final books = controller.labour;
    return [
      for (final w in books.workers)
        Payee(
          kind: PayeeKind.worker,
          id: w.id,
          name: w.name,
          details: [w.trade.label, '${MoneyText.full(w.dailyWage)}/day', if (w.phone.isNotEmpty) w.phone].join(' · '),
          billed: books.earned(LabourKind.worker, w.id),
          paid: books.paid(w.id),
          due: books.due(LabourKind.worker, w.id),
        ),
      for (final c in books.contractors)
        Payee(
          kind: PayeeKind.contractor,
          id: c.id,
          name: c.name,
          details: [if (c.work.isNotEmpty) c.work, if (c.phone.isNotEmpty) c.phone].join(' · '),
          billed: books.earned(LabourKind.contractor, c.id),
          paid: books.paid(c.id),
          due: books.due(LabourKind.contractor, c.id),
        ),
      for (final a in controller.supplierAccounts)
        Payee(
          kind: PayeeKind.supplier,
          id: a.key,
          name: a.name,
          details: a.supplier == null
              ? 'Typed on purchases · not on your Suppliers list'
              : [
                  if (a.supplier!.supplies.isNotEmpty) a.supplier!.supplies,
                  if (a.supplier!.phone.isNotEmpty) a.supplier!.phone,
                ].join(' · '),
          billed: a.billed,
          paid: a.paid,
          due: a.due,
          account: a,
        ),
    ];
  }
}

/// One payment made, whoever it went to.
class PaymentRecord {
  final DateTime date;
  final PayeeKind kind;
  final String payee;

  /// What it paid for, e.g. "Cement · Green Meadows godown".
  final String paidFor;
  final PaymentMethod method;
  final String reference;
  final double amount;

  const PaymentRecord({
    required this.date,
    required this.kind,
    required this.payee,
    required this.paidFor,
    required this.method,
    required this.reference,
    required this.amount,
  });

  /// Every payment, newest first: wages, contractor payments, supplier
  /// payments made here, and those made on a godown item or house material.
  static List<PaymentRecord> all(ConstructionController controller) {
    final books = controller.labour;
    final records = <PaymentRecord>[
      for (final p in books.payments)
        PaymentRecord(
          date: p.date,
          kind: p.kind == LabourKind.worker ? PayeeKind.worker : PayeeKind.contractor,
          payee: (p.kind == LabourKind.worker ? books.workerById(p.targetId)?.name : books.contractorById(p.targetId)?.name) ?? '—',
          paidFor: p.kind == LabourKind.worker ? 'Wages' : 'Crew',
          method: p.method,
          reference: p.reference,
          amount: p.amount,
        ),
    ];
    final parts = <String, int>{};
    for (final godown in controller.godowns) {
      for (final p in godown.payments) {
        if (p.supplierPaymentId case final id?) {
          parts[id] = (parts[id] ?? 0) + 1;
          continue;
        }
        final item = godown.itemById(p.itemId);
        records.add(
          PaymentRecord(
            date: p.date,
            kind: PayeeKind.supplier,
            payee: (item?.supplier.isNotEmpty ?? false) ? item!.supplier : 'Supplier',
            paidFor: '${item?.name ?? 'Item'} · ${godown.siteName} godown',
            method: p.method,
            reference: p.reference,
            amount: p.amount,
          ),
        );
      }
    }
    for (final project in controller.projects) {
      for (final p in project.payments.where((p) => p.kind == ExpenseKind.material)) {
        if (p.supplierPaymentId case final id?) {
          parts[id] = (parts[id] ?? 0) + 1;
          continue;
        }
        final material = project.materialById(p.targetId);
        records.add(
          PaymentRecord(
            date: p.date,
            kind: PayeeKind.supplier,
            payee: (material?.supplier.isNotEmpty ?? false) ? material!.supplier : 'Supplier',
            paidFor: '${material?.name ?? 'Material'} · Plot ${project.booking.plotNumber}',
            method: p.method,
            reference: p.reference,
            amount: p.amount,
          ),
        );
      }
    }
    for (final p in controller.supplierPayments) {
      final count = parts[p.id] ?? 0;
      records.add(
        PaymentRecord(
          date: p.date,
          kind: PayeeKind.supplier,
          payee: controller.supplierById(p.supplierId)?.name ?? '—',
          paidFor: [
            if (p.openingAmount > 0) 'Opening balance',
            if (count > 0) '$count ${count == 1 ? 'purchase' : 'purchases'}',
          ].join(' + '),
          method: p.method,
          reference: p.reference,
          amount: p.amount,
        ),
      );
    }
    return records..sort((a, b) => b.date.compareTo(a.date));
  }
}

/// PaymentsSection (Admin and Site Manager) is one place to pay everyone the
/// company owes: in-house workers and contractors for the days marked, and
/// suppliers for what was bought into the godowns and for the houses. It
/// also lists every payment made.
class PaymentsSection extends StatefulWidget {
  final ConstructionController controller;
  final bool wide;

  /// Who is paying, kept with supplier payments.
  final String userName;

  const PaymentsSection({super.key, required this.controller, required this.wide, this.userName = ''});

  @override
  State<PaymentsSection> createState() => _PaymentsSectionState();
}

enum _View { due, history }

class _PaymentsSectionState extends State<PaymentsSection> {
  _View _view = _View.due;
  PayeeKind? _kind;
  bool _showSettled = false;

  ConstructionController get _controller => widget.controller;

  Future<void> _pay(Payee payee) async {
    switch (payee.kind) {
      case PayeeKind.supplier:
        final account = payee.account!;
        if (account.supplier == null) return showSupplierEditor(context, _controller, name: account.name);
        return showSupplierPayment(context, _controller, account, paidBy: widget.userName);
      case PayeeKind.worker:
      case PayeeKind.contractor:
        final kind = payee.kind == PayeeKind.worker ? LabourKind.worker : LabourKind.contractor;
        return showAppForm(
          context,
          LabourPaymentForm(
            kind: kind,
            targetId: payee.id,
            targetName: payee.name,
            due: payee.due,
            newId: _controller.newId('lp'),
            onSubmit: (payment) async {
              if (!await runSave(context, () => _controller.addLabourPayment(payment)) || !mounted) return;
              Navigator.of(context).pop();
              showAppMessage(context, '${MoneyText.full(payment.amount)} paid to ${payee.name}.');
            },
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final payees = Payee.all(_controller);
    double dueOf(PayeeKind kind) => payees.where((p) => p.kind == kind).fold(0.0, (sum, p) => sum + p.due);
    int owedOf(PayeeKind kind) => payees.where((p) => p.kind == kind && p.due > 0).length;
    final totalDue = PayeeKind.values.fold(0.0, (sum, k) => sum + dueOf(k));
    final gap = SizedBox(height: widget.wide ? 16 : 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatCardGrid(
          columns: widget.wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.error,
              label: 'Total Due',
              value: MoneyText.short(totalDue),
              caption: '${payees.where((p) => p.due > 0).length} to pay',
            ),
            for (final (kind, color) in [
              (PayeeKind.worker, AppColors.primary),
              (PayeeKind.contractor, AppColors.accentGold),
              (PayeeKind.supplier, AppColors.primaryBright),
            ])
              StatCard(
                icon: kind.icon,
                color: color,
                label: '${kind.label} Due',
                value: MoneyText.short(dueOf(kind)),
                caption: '${owedOf(kind)} owed',
              ),
          ],
        ),
        gap,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (view, label, icon) in [
              (_View.due, 'To Pay', Icons.pending_actions_rounded),
              (_View.history, 'History', Icons.history_rounded),
            ])
              ChoiceChip(
                key: ValueKey('payments-view-${view.name}'),
                avatar: Icon(icon, size: 18),
                label: Text(label),
                selected: _view == view,
                onSelected: (_) => setState(() => _view = view),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_view == _View.due) _due(payees) else _history(),
      ],
    );
  }

  Widget _due(List<Payee> payees) {
    final open = _showSettled ? payees : payees.where((p) => p.due > 0 || p.unlisted).toList();
    final shown = open.where((p) => _kind == null || p.kind == _kind).toList()
      ..sort((a, b) {
        final byDue = b.due.compareTo(a.due);
        return byDue != 0 ? byDue : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterChips<PayeeKind>(
          keyPrefix: 'payee-kind',
          selected: _kind,
          onSelected: (kind) => setState(() => _kind = kind),
          options: [
            (null, 'All', open.length),
            for (final kind in PayeeKind.values) (kind, kind.label, open.where((p) => p.kind == kind).length),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            key: const ValueKey('payments-show-settled'),
            label: const Text('Show settled'),
            selected: _showSettled,
            onSelected: (v) => setState(() => _showSettled = v),
          ),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          EmptyNote(
            icon: Icons.task_alt_rounded,
            text: _showSettled ? 'Nobody here yet.' : 'Nothing to pay. Everyone is settled.',
          )
        else
          CardWrap(children: [for (final p in shown) _PayeeCard(payee: p, onPay: () => _pay(p))]),
      ],
    );
  }

  Widget _history() {
    final all = PaymentRecord.all(_controller);
    final shown = all.where((r) => _kind == null || r.kind == _kind).toList();
    final total = shown.fold(0.0, (sum, r) => sum + r.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterChips<PayeeKind>(
          keyPrefix: 'payee-kind',
          selected: _kind,
          onSelected: (kind) => setState(() => _kind = kind),
          options: [
            (null, 'All', all.length),
            for (final kind in PayeeKind.values) (kind, kind.label, all.where((r) => r.kind == kind).length),
          ],
        ),
        const SizedBox(height: 12),
        DashboardPanel(
          key: const ValueKey('payments-history'),
          title: 'Payments Made',
          subtitle: '${shown.length} payments · ${MoneyText.full(total)}',
          child: ListTableSwitcher(
            id: 'payments-history',
            empty: shown.isEmpty ? const EmptyNote(icon: Icons.receipt_long_outlined, text: 'No payments yet.') : null,
            list: (_) => Column(children: [for (final r in shown) _RecordRow(record: r)]),
            table: (_) => ReportTable(
              minWidth: 820,
              columns: const [
                ReportColumn('Date', flex: 0.9),
                ReportColumn('Paid To', flex: 1.5),
                ReportColumn('Type', flex: 0.9),
                ReportColumn('For', flex: 1.7),
                ReportColumn('Method', flex: 1),
                ReportColumn('Reference', flex: 1),
                ReportColumn('Amount', flex: 1, numeric: true),
              ],
              rows: [
                for (final r in shown)
                  [
                    ReportTable.text(DateText.shortDate(r.date)),
                    ReportTable.text(r.payee, bold: true),
                    ReportTable.text(r.kind.singular),
                    ReportTable.text(r.paidFor.isEmpty ? ReportTable.blank : r.paidFor),
                    ReportTable.text(r.method.label),
                    ReportTable.text(r.reference.isEmpty ? ReportTable.blank : r.reference),
                    ReportTable.text(MoneyText.full(r.amount), bold: true, color: AppColors.error),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PayeeCard extends StatelessWidget {
  final Payee payee;
  final VoidCallback onPay;

  const _PayeeCard({required this.payee, required this.onPay});

  @override
  Widget build(BuildContext context) {
    final p = payee;
    return Container(
      key: ValueKey('payee-${p.kind.name}-${p.id}'),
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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(12)),
                child: Icon(p.kind.icon, size: 20, color: AppColors.brandDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall.copyWith(
                        color: AppColors.textPrimaryLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      [p.kind.singular, if (p.details.isNotEmpty) p.details].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (label, value, color) in [
                (p.kind == PayeeKind.supplier ? 'Billed' : 'Earned', p.billed, null),
                ('Paid', p.paid, AppColors.success),
                ('Due', p.due, p.due > 0 ? AppColors.error : null),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppTypography.caption.copyWith(color: AppColors.textMutedLight)),
                      Text(
                        MoneyText.full(value),
                        style: AppTypography.bodySmall.copyWith(
                          color: color ?? AppColors.textPrimaryLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: p.unlisted
                ? TextButton.icon(
                    key: ValueKey('payee-add-${p.id}'),
                    onPressed: onPay,
                    icon: const Icon(Icons.add_business_outlined, size: 18),
                    label: const Text('Add to Suppliers'),
                  )
                : FilledButton.icon(
                    key: ValueKey('payee-pay-${p.kind.name}-${p.id}'),
                    onPressed: p.due > 0 ? onPay : null,
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Pay'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  final PaymentRecord record;

  const _RecordRow({required this.record});

  @override
  Widget build(BuildContext context) {
    final r = record;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(r.kind.icon, size: 18, color: AppColors.error),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.payee,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w600),
                ),
                Text(
                  [
                    DateText.shortDate(r.date),
                    if (r.paidFor.isNotEmpty) r.paidFor,
                    r.method.label,
                    if (r.reference.isNotEmpty) r.reference,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(color: AppColors.textMutedLight),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            MoneyText.full(r.amount),
            style: AppTypography.titleSmall.copyWith(color: AppColors.error, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
