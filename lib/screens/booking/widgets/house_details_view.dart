import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/booking.dart';

/// HouseDetailsView lists what is being built for a With Construction
/// booking: area and rate, floors, type, finish, dates and notes. Only the
/// details that were filled in are shown.
class HouseDetailsView extends StatelessWidget {
  final HouseDetails house;

  const HouseDetailsView({super.key, required this.house});

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (house.builtUpSqft != null) ('Built-up Area', '${MoneyText.plain(house.builtUpSqft!)} sq.ft'),
      if (house.ratePerSqft != null) ('Rate per sq.ft', MoneyText.full(house.ratePerSqft!)),
      if (house.estimate != null) ('Rate × Area', MoneyText.full(house.estimate!)),
      if (house.floors.isNotEmpty) ('Floors', house.floors),
      if (house.houseType.isNotEmpty) ('House Type', house.houseType),
      if (house.specification != null) ('Specification', house.specification!.label),
      if (house.startDate != null) ('Start', DateText.shortDate(house.startDate!)),
      if (house.handoverDate != null) ('Handover', DateText.shortDate(house.handoverDate!)),
    ];

    return Column(
      key: const ValueKey('house-details'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(label, style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight))),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Text(
                    value,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimaryLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (house.notes.isNotEmpty) ...[
          Text('Additional Details', style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight)),
          const SizedBox(height: 4),
          Text(house.notes, style: AppTypography.bodyMedium.copyWith(color: AppColors.textPrimaryLight)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
