import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/date_text.dart';
import '../../widgets/app_dropdown.dart';

/// The span of days a report covers.
enum ReportPeriod {
  thisMonth('This Month'),
  lastMonth('Last Month'),
  last3Months('Last 3 Months'),
  thisYear('This Year'),
  allTime('All Time'),
  custom('Custom Range');

  const ReportPeriod(this.label);

  final String label;
}

/// ReportFilter is what a report is narrowed to: a period, one site and
/// one sales executive. Null [siteId] or [person] means all of them.
class ReportFilter {
  final ReportPeriod period;

  /// The days picked for [ReportPeriod.custom], both ends included.
  final DateTimeRange? custom;
  final String? siteId;
  final String? person;

  const ReportFilter({
    this.period = ReportPeriod.allTime,
    this.custom,
    this.siteId,
    this.person,
  });

  /// The first day in the period and the day after its last, or null for
  /// all time.
  (DateTime, DateTime)? rangeOn(DateTime today) {
    final y = today.year;
    final m = today.month;
    switch (period) {
      case ReportPeriod.thisMonth:
        return (DateTime(y, m), DateTime(y, m + 1));
      case ReportPeriod.lastMonth:
        return (DateTime(y, m - 1), DateTime(y, m));
      case ReportPeriod.last3Months:
        return (DateTime(y, m - 2), DateTime(y, m + 1));
      case ReportPeriod.thisYear:
        return (DateTime(y), DateTime(y + 1));
      case ReportPeriod.allTime:
        return null;
      case ReportPeriod.custom:
        final range = custom;
        if (range == null) return null;
        final start = range.start;
        final end = range.end;
        return (
          DateTime(start.year, start.month, start.day),
          DateTime(end.year, end.month, end.day + 1),
        );
    }
  }

  /// Whether [date] falls in the period.
  bool includes(DateTime date, DateTime today) {
    final range = rangeOn(today);
    if (range == null) return true;
    return !date.isBefore(range.$1) && date.isBefore(range.$2);
  }

  /// e.g. "1 Dec 2026 – 31 Dec 2026", or "All time".
  String describe(DateTime today) {
    final range = rangeOn(today);
    if (range == null) return 'All time';
    final last = range.$2.subtract(const Duration(days: 1));
    return '${DateText.shortDate(range.$1)} – ${DateText.shortDate(last)}';
  }

  ReportFilter copyWith({
    ReportPeriod? period,
    DateTimeRange? custom,
    String? Function()? siteId,
    String? Function()? person,
  }) {
    return ReportFilter(
      period: period ?? this.period,
      custom: custom ?? this.custom,
      siteId: siteId == null ? this.siteId : siteId(),
      person: person == null ? this.person : person(),
    );
  }
}

/// Months from [first] to [last], both included, newest first.
List<DateTime> monthsBetween(DateTime first, DateTime last) {
  final months = <DateTime>[];
  var month = DateTime(last.year, last.month);
  final stop = DateTime(first.year, first.month);
  while (!month.isBefore(stop)) {
    months.add(month);
    month = DateTime(month.year, month.month - 1);
  }
  return months;
}

/// e.g. "Dec 2026".
String monthLabel(DateTime month) =>
    DateText.shortDate(month).split(' ').skip(1).join(' ');

/// ReportFilterBar picks a report's period, site and sales executive.
/// A null [sites] or [people] leaves that filter out. Custom Range asks
/// for the days; cancelling keeps the period as it was.
class ReportFilterBar extends StatelessWidget {
  final ReportFilter filter;
  final ValueChanged<ReportFilter> onChanged;

  /// Sites as (id, name).
  final List<(String, String)>? sites;
  final List<String>? people;
  final String personLabel;
  final DateTime today;

  const ReportFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.sites,
    this.people,
    required this.today,
    this.personLabel = 'Sales Executive',
  });

  // Dropdowns hold no "all" value, so '' stands for it.
  static const _all = '';

  Future<void> _pickPeriod(BuildContext context, ReportPeriod period) async {
    if (period != ReportPeriod.custom) {
      onChanged(filter.copyWith(period: period));
      return;
    }
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 5),
      initialDateRange:
          filter.custom ??
          DateTimeRange(start: DateTime(today.year, today.month), end: today),
    );
    if (range != null) {
      onChanged(filter.copyWith(period: period, custom: range));
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget box(Widget child) => SizedBox(width: 230, child: child);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 0,
          children: [
            box(
              // Keyed by what is shown, so a cancelled Custom Range snaps back.
              KeyedSubtree(
                key: ValueKey(
                  'report-period-${filter.period.name}-${filter.custom}',
                ),
                child: AppDropdown<ReportPeriod>(
                  key: const ValueKey('report-period'),
                  label: 'Period',
                  value: filter.period,
                  items: [
                    for (final p in ReportPeriod.values)
                      AppDropdownOption(value: p, title: p.label),
                  ],
                  onChanged: (p) {
                    if (p != null) _pickPeriod(context, p);
                  },
                ),
              ),
            ),
            if (sites case final sites?)
              box(
                AppDropdown<String>(
                  key: const ValueKey('report-site'),
                  label: 'Site',
                  value: filter.siteId ?? _all,
                  items: [
                    const AppDropdownOption(value: _all, title: 'All sites'),
                    for (final (id, name) in sites)
                      AppDropdownOption(value: id, title: name),
                  ],
                  onChanged: (id) => onChanged(
                    filter.copyWith(
                      siteId: () => id == null || id == _all ? null : id,
                    ),
                  ),
                ),
              ),
            if (people case final people?)
              box(
                AppDropdown<String>(
                  key: const ValueKey('report-person'),
                  label: personLabel,
                  value: filter.person ?? _all,
                  items: [
                    const AppDropdownOption(value: _all, title: 'Everyone'),
                    for (final name in people)
                      AppDropdownOption(value: name, title: name),
                  ],
                  onChanged: (name) => onChanged(
                    filter.copyWith(
                      person: () => name == null || name == _all ? null : name,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Row(
          children: [
            Icon(
              Icons.date_range_rounded,
              size: 16,
              color: AppColors.textMutedLight,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                filter.describe(today),
                key: const ValueKey('report-range'),
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
