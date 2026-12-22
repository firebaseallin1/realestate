import 'package:flutter/material.dart';

import '../../core/controllers/construction_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/date_text.dart';
import '../../core/utils/money_text.dart';
import '../../models/supplier.dart';
import '../booking/widgets/booking_widgets.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import 'supplier_forms.dart';

/// SuppliersSection (Admin and Site Manager) is the list of material
/// suppliers: their details, opening balance, what was bought from them and
/// what is due. Names typed on purchases that are not on the list are shown
/// below, to add.
class SuppliersSection extends StatelessWidget {
  final ConstructionController controller;
  final bool wide;
  final String userName;

  const SuppliersSection({super.key, required this.controller, required this.wide, this.userName = ''});

  @override
  Widget build(BuildContext context) {
    final accounts = controller.supplierAccounts;
    final listed = accounts.where((a) => a.supplier != null).toList();
    final unlisted = accounts.where((a) => a.supplier == null).toList();
    final gap = SizedBox(height: wide ? 16 : 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (listed.isEmpty)
          const EmptyNote(
            icon: Icons.local_shipping_outlined,
            text: 'No suppliers yet. Add the suppliers you buy material from, with any opening balance.',
          )
        else
          CardWrap(
            children: [
              for (final account in listed)
                _SupplierCard(
                  account: account,
                  onEdit: () => showSupplierEditor(context, controller, supplier: account.supplier),
                  onPay: account.due > 0
                      ? () => showSupplierPayment(context, controller, account, paidBy: userName)
                      : null,
                ),
            ],
          ),
        if (unlisted.isNotEmpty) ...[
          gap,
          DashboardPanel(
            key: const ValueKey('suppliers-unlisted'),
            title: 'Not on Your List',
            subtitle: 'Names typed on purchases. Add them, or add the spelling to a supplier as another name.',
            child: Column(
              children: [
                for (final account in unlisted)
                  ListTile(
                    key: ValueKey('unlisted-${supplierKey(account.name)}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.help_outline_rounded),
                    title: Text(account.name),
                    subtitle: Text(
                      '${account.lines.length} ${account.lines.length == 1 ? 'purchase' : 'purchases'} · '
                      '${MoneyText.full(account.billed)} billed · ${MoneyText.full(account.due)} due',
                    ),
                    trailing: TextButton(
                      onPressed: () => showSupplierEditor(context, controller, name: account.name),
                      child: const Text('Add'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SupplierCard extends StatelessWidget {
  final SupplierAccount account;
  final VoidCallback onEdit;
  final VoidCallback? onPay;

  const _SupplierCard({required this.account, required this.onEdit, required this.onPay});

  @override
  Widget build(BuildContext context) {
    final supplier = account.supplier!;
    final lastPurchase = account.lines.isEmpty
        ? null
        : account.lines.map((l) => l.date).reduce((a, b) => a.isAfter(b) ? a : b);
    final details = [
      if (supplier.supplies.isNotEmpty) supplier.supplies,
      if (supplier.phone.isNotEmpty) supplier.phone,
      if (supplier.gstin.isNotEmpty) 'GSTIN ${supplier.gstin}',
    ].join(' · ');

    return Container(
      key: ValueKey('supplier-${supplier.id}'),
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
                child: Icon(Icons.local_shipping_outlined, size: 20, color: AppColors.brandDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      supplier.name,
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight),
                      ),
                  ],
                ),
              ),
              if (!supplier.active)
                BookingChip(label: 'Not buying', icon: Icons.pause_circle_outline, color: AppColors.textMutedLight),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            [
              '${account.lines.length} ${account.lines.length == 1 ? 'purchase' : 'purchases'}',
              if (lastPurchase != null) 'last ${DateText.shortDate(lastPurchase)}',
              if (supplier.openingBalance > 0) 'opening ${MoneyText.full(supplier.openingBalance)}',
              if (supplier.aliases.isNotEmpty) 'also "${supplier.aliases.join('", "')}"',
            ].join(' · '),
            style: AppTypography.caption.copyWith(color: AppColors.textMutedLight),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (label, value, color) in [
                ('Billed', account.billed, null),
                ('Paid', account.paid, AppColors.success),
                ('Due', account.due, account.due > 0 ? AppColors.error : null),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                key: ValueKey('supplier-edit-${supplier.id}'),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: ValueKey('supplier-pay-${supplier.id}'),
                onPressed: onPay,
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: const Text('Pay'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
