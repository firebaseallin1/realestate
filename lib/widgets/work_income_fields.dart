import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/money_text.dart';
import '../models/work.dart';
import '../widgets/app_dropdown.dart';
import '../widgets/app_text_field.dart';

/// WorkIncomeFields asks how someone earns: work type, company or business,
/// monthly income and whether they need a home loan. All optional. Used by
/// the lead form, the enquiry form a visitor fills in and the booking
/// form's customer details ([keyPrefix] 'lead', 'enquiry' or 'customer').
class WorkIncomeFields extends StatelessWidget {
  final String keyPrefix;
  final WorkType? workType;
  final ValueChanged<WorkType?> onWorkTypeChanged;
  final TextEditingController workplace;
  final TextEditingController income;
  final bool? needsLoan;
  final ValueChanged<bool?> onNeedsLoanChanged;

  /// Visitors read "your", staff read "their".
  final bool visitor;

  const WorkIncomeFields({
    super.key,
    required this.keyPrefix,
    required this.workType,
    required this.onWorkTypeChanged,
    required this.workplace,
    required this.income,
    required this.needsLoan,
    required this.onNeedsLoanChanged,
    this.visitor = false,
  });

  @override
  Widget build(BuildContext context) {
    final business = workType == WorkType.business || workType == WorkType.selfEmployed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 12),
          child: Row(
            children: [
              Icon(Icons.work_outline_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Work & Income',
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.textPrimaryLight,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(
                        text: '  (optional)',
                        style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // '' for not given, as a dropdown shows null as nothing chosen.
        AppDropdown<String>(
          key: ValueKey('$keyPrefix-work-type'),
          label: 'Work Type',
          value: workType?.name ?? '',
          prefixIcon: const Icon(Icons.badge_outlined),
          items: [
            const AppDropdownOption(value: '', title: 'Not given'),
            for (final type in WorkType.values)
              AppDropdownOption(
                value: type.name,
                title: type.label,
                icon: Icon(type.icon, size: 20, color: AppColors.primary),
              ),
          ],
          onChanged: (name) => onWorkTypeChanged(name == null || name.isEmpty ? null : WorkType.values.byName(name)),
        ),
        AppTextField(
          key: ValueKey('$keyPrefix-workplace'),
          controller: workplace,
          label: business ? 'Business Name' : 'Company / Business',
          hintText: business ? 'e.g. Sri Lakshmi Textiles' : 'e.g. Infosys, Govt. Hospital',
          prefixIcon: const Icon(Icons.apartment_outlined),
        ),
        AppTextField(
          key: ValueKey('$keyPrefix-income'),
          controller: income,
          label: 'Monthly Income in ₹',
          hintText: 'e.g. 75,000',
          keyboardType: TextInputType.number,
          prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
          validator: (v) => (v?.trim() ?? '').isEmpty || MoneyText.parse(v) != null ? null : 'Enter an amount.',
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            visitor ? 'Will you need a home loan?' : 'Home Loan',
            style: AppTypography.labelMedium.copyWith(color: AppColors.textSecondaryLight, fontWeight: FontWeight.w600),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in const [null, true, false])
                ChoiceChip(
                  key: ValueKey('$keyPrefix-loan-${value ?? 'unknown'}'),
                  label: Text(loanLabel(value)),
                  selected: value == needsLoan,
                  onSelected: (_) => onNeedsLoanChanged(value),
                  selectedColor: AppColors.mint,
                  showCheckmark: false,
                  side: BorderSide(color: value == needsLoan ? AppColors.primary : AppColors.lightBorder),
                  labelStyle: AppTypography.bodySmall.copyWith(
                    color: value == needsLoan ? AppColors.brandDeep : AppColors.textSecondaryLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
