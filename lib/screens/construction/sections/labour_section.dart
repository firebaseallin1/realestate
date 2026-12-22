import 'package:flutter/material.dart';

import '../../../core/controllers/construction_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/labour.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_form_sheet.dart';
import '../../../widgets/list_table_switcher.dart';
import '../../booking/widgets/booking_widgets.dart';
import '../../dashboard/widgets/dashboard_panel.dart';
import '../../dashboard/widgets/dashboard_stats.dart';
import '../../dashboard/widgets/report_table.dart';
import '../widgets/labour_forms.dart';

/// LabourSection is the Workers & Contractors page: the company's in-house
/// workers with their day amounts, the labour contractors, what attendance
/// has earned each of them, and their payments. Wages are paid here, not by
/// each house.
class LabourSection extends StatelessWidget {
  final ConstructionController controller;
  final bool wide;

  const LabourSection({super.key, required this.controller, required this.wide});

  LabourBooks get _books => controller.labour;

  // Actions

  Future<void> _editWorker(BuildContext context, [LabourWorker? worker]) {
    return showAppForm(
      context,
      LabourWorkerForm(
        newId: controller.newId('w'),
        worker: worker,
        onSubmit: (saved) async {
          final ok = await runSave(
            context,
            () => worker == null ? controller.addLabourWorker(saved) : controller.updateLabourWorker(saved),
          );
          if (!ok || !context.mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, worker == null ? '${saved.name} added as ${saved.trade.label}.' : '${saved.name} updated.');
        },
      ),
    );
  }

  Future<void> _editContractor(BuildContext context, [Contractor? contractor]) {
    return showAppForm(
      context,
      ContractorForm(
        newId: controller.newId('c'),
        contractor: contractor,
        onSubmit: (saved) async {
          final ok = await runSave(
            context,
            () => contractor == null ? controller.addContractor(saved) : controller.updateContractor(saved),
          );
          if (!ok || !context.mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, contractor == null ? '${saved.name} added.' : '${saved.name} updated.');
        },
      ),
    );
  }

  Future<void> _pay(BuildContext context, LabourKind kind, String id, String name) {
    return showAppForm(
      context,
      LabourPaymentForm(
        kind: kind,
        targetId: id,
        targetName: name,
        due: _books.due(kind, id),
        newId: controller.newId('lp'),
        onSubmit: (payment) async {
          if (!await runSave(context, () => controller.addLabourPayment(payment)) || !context.mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, '${MoneyText.full(payment.amount)} paid to $name.');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: wide ? 16 : 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatCardGrid(
          columns: wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.engineering_outlined,
              color: AppColors.primary,
              label: 'Workers',
              value: '${_books.workers.where((w) => w.active).length}',
              caption: '${_books.contractors.where((c) => c.active).length} contractors',
            ),
            StatCard(
              icon: Icons.how_to_reg_outlined,
              color: AppColors.accentGold,
              label: 'Wages Earned',
              value: MoneyText.short(_books.earnedTotal),
              caption: '${_books.attendance.length} attendance sheets',
            ),
            StatCard(
              icon: Icons.north_east_rounded,
              color: AppColors.success,
              label: 'Paid',
              value: MoneyText.short(_books.paidTotal),
              caption: '${_books.payments.length} payments',
            ),
            StatCard(
              icon: Icons.pending_actions_rounded,
              color: AppColors.error,
              label: 'Wages Due',
              value: MoneyText.short(_books.dueTotal),
              caption: 'Earned, not yet paid',
            ),
          ],
        ),
        gap,
        DashboardPanel(
          key: const ValueKey('labour-workers'),
          title: 'In-house Workers',
          subtitle: 'Paid their day amount for each day marked present',
          child: _workers(context),
        ),
        gap,
        DashboardPanel(
          key: const ValueKey('labour-contractors'),
          title: 'Contractors',
          subtitle: 'Paid the amount entered for their crew each day',
          child: _contractors(context),
        ),
        gap,
        DashboardPanel(
          key: const ValueKey('labour-payments'),
          title: 'Payment History',
          subtitle: 'Wages and contractor payments, newest first',
          child: _payments(),
        ),
      ],
    );
  }

  Widget _addButton({required Key key, required String text, required VoidCallback onPressed}) => Align(
    alignment: Alignment.centerRight,
    child: IntrinsicWidth(
      child: AppButton.primary(
        key: key,
        text: text,
        width: null,
        height: 40,
        icon: const Icon(Icons.add_rounded, color: AppColors.pureWhite, size: 18),
        onPressed: onPressed,
      ),
    ),
  );

  Widget _actions({
    required String id,
    required String prefix,
    required double due,
    required VoidCallback onPay,
    required VoidCallback onEdit,
    double size = 18,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: ValueKey('$prefix-pay-$id'),
        tooltip: 'Pay',
        onPressed: due > 0 ? onPay : null,
        icon: Icon(Icons.payments_outlined, size: size, color: due > 0 ? AppColors.primary : null),
      ),
      IconButton(
        key: ValueKey('$prefix-edit-$id'),
        tooltip: 'Edit',
        onPressed: onEdit,
        icon: Icon(Icons.edit_outlined, size: size, color: AppColors.primary),
      ),
    ],
  );

  Widget _workers(BuildContext context) {
    final workers = _books.workers;
    Widget actions(LabourWorker w, {double size = 18}) => _actions(
      id: w.id,
      prefix: 'worker',
      due: _books.due(LabourKind.worker, w.id),
      onPay: () => _pay(context, LabourKind.worker, w.id, w.name),
      onEdit: () => _editWorker(context, w),
      size: size,
    );

    return ListTableSwitcher(
      id: 'labour-workers',
      leading: _addButton(key: const ValueKey('add-worker'), text: 'Add Worker', onPressed: () => _editWorker(context)),
      empty: workers.isEmpty
          ? const EmptyNote(icon: Icons.engineering_outlined, text: 'No workers yet. Add your in-house workers.')
          : null,
      list: (_) => CardWrap(
        minCardWidth: 320,
        gap: 12,
        children: [
          for (final w in workers)
            _PersonCard(
              key: ValueKey('worker-${w.id}'),
              name: w.name,
              details: [w.trade.label, '${MoneyText.full(w.dailyWage)}/day', if (w.phone.isNotEmpty) w.phone].join(' · '),
              active: w.active,
              figures: [
                ('Days', '${_books.daysWorked(w.id)}', null),
                ('Earned', MoneyText.full(_books.earned(LabourKind.worker, w.id)), null),
                ('Paid', MoneyText.full(_books.paid(w.id)), AppColors.success),
                ('Due', MoneyText.full(_books.due(LabourKind.worker, w.id)), AppColors.error),
              ],
              actions: actions(w, size: 20),
            ),
        ],
      ),
      table: (_) => ReportTable(
        minWidth: 1050,
        columns: const [
          ReportColumn('Worker', flex: 1.4),
          ReportColumn('Trade', flex: 1),
          ReportColumn('Phone', flex: 1.1),
          ReportColumn('Day Amount', flex: 0.9, numeric: true),
          ReportColumn('Days', flex: 0.6, numeric: true),
          ReportColumn('Earned', flex: 0.9, numeric: true),
          ReportColumn('Paid', flex: 0.9, numeric: true),
          ReportColumn('Due', flex: 0.9, numeric: true),
          ReportColumn('', flex: 0.9, numeric: true),
        ],
        rowKeys: [for (final w in workers) ValueKey('worker-row-${w.id}')],
        rows: [
          for (final w in workers)
            [
              ReportTable.text(w.active ? w.name : '${w.name} (left)', bold: true),
              ReportTable.text(w.trade.label),
              ReportTable.text(w.phone.isEmpty ? ReportTable.blank : w.phone),
              ReportTable.text(MoneyText.full(w.dailyWage)),
              ReportTable.text('${_books.daysWorked(w.id)}'),
              ReportTable.text(MoneyText.full(_books.earned(LabourKind.worker, w.id))),
              ReportTable.text(MoneyText.full(_books.paid(w.id)), color: AppColors.success),
              ReportTable.text(MoneyText.full(_books.due(LabourKind.worker, w.id)), color: AppColors.error),
              FittedBox(fit: BoxFit.scaleDown, child: actions(w)),
            ],
        ],
      ),
    );
  }

  Widget _contractors(BuildContext context) {
    final contractors = _books.contractors;
    Widget actions(Contractor c, {double size = 18}) => _actions(
      id: c.id,
      prefix: 'contractor',
      due: _books.due(LabourKind.contractor, c.id),
      onPay: () => _pay(context, LabourKind.contractor, c.id, c.name),
      onEdit: () => _editContractor(context, c),
      size: size,
    );

    return ListTableSwitcher(
      id: 'labour-contractors',
      leading: _addButton(
        key: const ValueKey('add-contractor'),
        text: 'Add Contractor',
        onPressed: () => _editContractor(context),
      ),
      empty: contractors.isEmpty
          ? const EmptyNote(icon: Icons.groups_2_outlined, text: 'No contractors yet. Add the labour contractors you use.')
          : null,
      list: (_) => CardWrap(
        minCardWidth: 320,
        gap: 12,
        children: [
          for (final c in contractors)
            _PersonCard(
              key: ValueKey('contractor-${c.id}'),
              name: c.name,
              details: [if (c.work.isNotEmpty) c.work, if (c.phone.isNotEmpty) c.phone].join(' · '),
              active: c.active,
              figures: [
                ('Days', '${_books.crewDays(c.id)} · ${_books.memberDays(c.id)} men', null),
                ('Earned', MoneyText.full(_books.earned(LabourKind.contractor, c.id)), null),
                ('Paid', MoneyText.full(_books.paid(c.id)), AppColors.success),
                ('Due', MoneyText.full(_books.due(LabourKind.contractor, c.id)), AppColors.error),
              ],
              actions: actions(c, size: 20),
            ),
        ],
      ),
      table: (_) => ReportTable(
        minWidth: 1050,
        columns: const [
          ReportColumn('Contractor', flex: 1.5),
          ReportColumn('Work', flex: 1.1),
          ReportColumn('Phone', flex: 1.1),
          ReportColumn('Days', flex: 0.6, numeric: true),
          ReportColumn('Man-days', flex: 0.8, numeric: true),
          ReportColumn('Earned', flex: 0.9, numeric: true),
          ReportColumn('Paid', flex: 0.9, numeric: true),
          ReportColumn('Due', flex: 0.9, numeric: true),
          ReportColumn('', flex: 0.9, numeric: true),
        ],
        rowKeys: [for (final c in contractors) ValueKey('contractor-row-${c.id}')],
        rows: [
          for (final c in contractors)
            [
              ReportTable.text(c.active ? c.name : '${c.name} (left)', bold: true),
              ReportTable.text(c.work.isEmpty ? ReportTable.blank : c.work),
              ReportTable.text(c.phone.isEmpty ? ReportTable.blank : c.phone),
              ReportTable.text('${_books.crewDays(c.id)}'),
              ReportTable.text('${_books.memberDays(c.id)}'),
              ReportTable.text(MoneyText.full(_books.earned(LabourKind.contractor, c.id))),
              ReportTable.text(MoneyText.full(_books.paid(c.id)), color: AppColors.success),
              ReportTable.text(MoneyText.full(_books.due(LabourKind.contractor, c.id)), color: AppColors.error),
              FittedBox(fit: BoxFit.scaleDown, child: actions(c)),
            ],
        ],
      ),
    );
  }

  Widget _payments() {
    final payments = [..._books.payments]..sort((a, b) => b.date.compareTo(a.date));
    if (payments.isEmpty) return const EmptyNote(icon: Icons.receipt_long_outlined, text: 'No payments yet.');
    String nameOf(LabourPayment p) =>
        (p.kind == LabourKind.worker ? _books.workerById(p.targetId)?.name : _books.contractorById(p.targetId)?.name) ??
        '—';

    return ListTableSwitcher(
      id: 'labour-payments',
      list: (_) => Column(
        children: [
          for (final p in payments)
            Padding(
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
                    child: Icon(p.kind.icon, size: 18, color: AppColors.error),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nameOf(p),
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textPrimaryLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            p.kind.label,
                            DateText.shortDate(p.date),
                            p.method.label,
                            if (p.reference.isNotEmpty) p.reference,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(color: AppColors.textMutedLight),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    MoneyText.full(p.amount),
                    style: AppTypography.titleSmall.copyWith(color: AppColors.error, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
        ],
      ),
      table: (_) => ReportTable(
        minWidth: 720,
        columns: const [
          ReportColumn('Paid To', flex: 1.6),
          ReportColumn('Type', flex: 1.3),
          ReportColumn('Date', flex: 0.9),
          ReportColumn('Method', flex: 1.1),
          ReportColumn('Reference', flex: 1.1),
          ReportColumn('Amount', flex: 1, numeric: true),
        ],
        rows: [
          for (final p in payments)
            [
              ReportTable.text(nameOf(p), bold: true),
              ReportTable.text(p.kind.label),
              ReportTable.text(DateText.shortDate(p.date)),
              ReportTable.text(p.method.label),
              ReportTable.text(p.reference.isEmpty ? ReportTable.blank : p.reference),
              ReportTable.text(MoneyText.full(p.amount), bold: true, color: AppColors.error),
            ],
        ],
      ),
    );
  }
}

/// A worker's or contractor's card: who they are, and what they earned and were paid.
class _PersonCard extends StatelessWidget {
  final String name;
  final String details;
  final bool active;
  final List<(String, String, Color?)> figures;
  final Widget actions;

  const _PersonCard({
    super.key,
    required this.name,
    required this.details,
    required this.active,
    required this.figures,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.mint,
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: AppTypography.titleMedium.copyWith(color: AppColors.brandDeep, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall.copyWith(
                        color: AppColors.textPrimaryLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight),
                      ),
                  ],
                ),
              ),
              if (!active) BookingChip(label: 'Left', icon: Icons.person_off_outlined, color: AppColors.textMutedLight),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (label, value, color) in figures)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppTypography.caption.copyWith(color: AppColors.textMutedLight)),
                      Text(
                        value,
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
          Align(alignment: Alignment.centerRight, child: actions),
        ],
      ),
    );
  }
}
