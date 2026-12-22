import 'package:flutter/material.dart';

import '../../core/controllers/lead_controller.dart';
import '../../core/controllers/site_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_text.dart';
import '../../models/lead.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import '../dashboard/widgets/dashboard_stats.dart';
import '../dashboard/widgets/report_table.dart';
import 'report_filters.dart';

/// Leads from one source or for one executive, by outcome.
class LeadRow {
  final String name;
  int total = 0;
  int won = 0;
  int lost = 0;

  /// Open leads whose next follow-up is past.
  int overdue = 0;

  LeadRow(this.name);

  int get open => total - won - lost;

  double get conversion => total == 0 ? 0 : won / total;
}

/// New leads in one month and how many of them were won.
class LeadMonth {
  final DateTime month;
  int total = 0;
  int won = 0;

  LeadMonth(this.month);
}

/// LeadsReport sums leads for a [ReportFilter]. Leads count by the day they
/// came in. Overdue follow-ups are today's state, so they ignore the period
/// and follow only the site and executive.
class LeadsReport {
  /// Leads that came in during the period, newest first.
  final List<Lead> leads;

  /// Open leads with a follow-up date already past, most overdue first.
  final List<Lead> overdue;

  const LeadsReport._(this.leads, this.overdue);

  /// Shown for leads nobody looks after.
  static const unassigned = 'Unassigned';

  factory LeadsReport.build(
    List<Lead> all,
    ReportFilter filter,
    DateTime today,
  ) {
    bool matches(Lead l) =>
        (filter.siteId == null || l.siteId == filter.siteId) &&
        (filter.person == null || ownerOf(l) == filter.person);

    final mine = all.where(matches).toList();
    final leads =
        mine.where((l) => filter.includes(l.createdAt, today)).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final overdue = mine.where((l) => isOverdue(l, today)).toList()
      ..sort((a, b) => a.nextFollowUp!.compareTo(b.nextFollowUp!));
    return LeadsReport._(leads, overdue);
  }

  static String ownerOf(Lead l) =>
      l.ownerName.isEmpty ? unassigned : l.ownerName;

  static bool isOverdue(Lead l, DateTime today) =>
      !l.status.isClosed &&
      l.nextFollowUp != null &&
      l.nextFollowUp!.isBefore(today);

  int count(LeadStatus status) => leads.where((l) => l.status == status).length;

  int get won => count(LeadStatus.won);

  int get lost => count(LeadStatus.lost);

  int get open => leads.length - won - lost;

  double get conversion => leads.isEmpty ? 0 : won / leads.length;

  List<LeadRow> _group(
    String Function(Lead) keyOf,
    DateTime today, {
    bool countOverdue = false,
  }) {
    final rows = <String, LeadRow>{};
    for (final l in leads) {
      final row = rows.putIfAbsent(keyOf(l), () => LeadRow(keyOf(l)))
        ..total += 1;
      if (l.status == LeadStatus.won) row.won++;
      if (l.status == LeadStatus.lost) row.lost++;
    }
    if (countOverdue) {
      for (final l in overdue) {
        rows.putIfAbsent(keyOf(l), () => LeadRow(keyOf(l))).overdue++;
      }
    }
    return rows.values.toList()..sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      return byTotal != 0 ? byTotal : a.name.compareTo(b.name);
    });
  }

  List<LeadRow> bySource(DateTime today) =>
      _group((l) => l.source.label, today);

  List<LeadRow> byPerson(DateTime today) =>
      _group(ownerOf, today, countOverdue: true);

  /// Every month from the first lead to the last, newest first.
  List<LeadMonth> get byMonth {
    if (leads.isEmpty) return const [];
    final months = {
      for (final m in monthsBetween(
        leads.last.createdAt,
        leads.first.createdAt,
      ))
        m: LeadMonth(m),
    };
    for (final l in leads) {
      final month = months[DateTime(l.createdAt.year, l.createdAt.month)]!
        ..total += 1;
      if (l.status == LeadStatus.won) month.won++;
    }
    return months.values.toList();
  }
}

/// LeadsReportSection: the Admin's leads and conversion report.
class LeadsReportSection extends StatefulWidget {
  final LeadController leads;
  final SiteController sites;
  final bool wide;
  final ValueChanged<Lead> onOpenLead;

  /// For tests; defaults to today.
  final DateTime? today;

  const LeadsReportSection({
    super.key,
    required this.leads,
    required this.sites,
    required this.wide,
    required this.onOpenLead,
    this.today,
  });

  @override
  State<LeadsReportSection> createState() => _LeadsReportSectionState();
}

class _LeadsReportSectionState extends State<LeadsReportSection> {
  ReportFilter _filter = const ReportFilter();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.leads, widget.sites]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final now = widget.today ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final all = widget.leads.leads;
    final report = LeadsReport.build(all, _filter, today);
    final gap = SizedBox(height: widget.wide ? 16 : 12);
    final people = {for (final l in all) LeadsReport.ownerOf(l)}.toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportFilterBar(
          filter: _filter,
          onChanged: (f) => setState(() => _filter = f),
          sites: [for (final s in widget.sites.sites) (s.id, s.name)],
          people: people,
          today: today,
        ),
        gap,
        StatCardGrid(
          columns: widget.wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.contact_phone_outlined,
              color: AppColors.primary,
              label: 'Leads',
              value: '${report.leads.length}',
              caption: '${report.count(LeadStatus.newLead)} still new',
            ),
            StatCard(
              icon: Icons.emoji_events_outlined,
              color: AppColors.success,
              label: 'Won',
              value: '${report.won}',
              caption: '${(report.conversion * 100).round()}% converted',
            ),
            StatCard(
              icon: Icons.forum_outlined,
              color: AppColors.accentGold,
              label: 'Open',
              value: '${report.open}',
              caption: '${report.lost} lost',
            ),
            StatCard(
              icon: Icons.alarm_rounded,
              color: AppColors.error,
              label: 'Overdue Follow-ups',
              value: '${report.overdue.length}',
              caption: 'As of today',
            ),
          ],
        ),
        gap,
        _funnel(report),
        gap,
        _summary(
          'leads-by-source',
          'By Source',
          'Source',
          report.bySource(today),
          report,
          showOverdue: false,
        ),
        gap,
        _summary(
          'leads-by-person',
          'By Sales Executive',
          'Sales Executive',
          report.byPerson(today),
          report,
        ),
        gap,
        _months(report),
        gap,
        _overdue(report, today),
      ],
    );
  }

  Widget _funnel(LeadsReport report) {
    final total = report.leads.length;
    return DashboardPanel(
      key: const ValueKey('leads-by-status'),
      title: 'Where Leads Stand',
      subtitle: 'Leads from the period by their stage now',
      child: ReportTable(
        minWidth: 480,
        columns: const [
          ReportColumn('Stage', flex: 1.6),
          ReportColumn('Leads', numeric: true),
          ReportColumn('Share', flex: 1.1, numeric: true),
        ],
        rows: total == 0
            ? const []
            : [
                for (final status in LeadStatus.values)
                  [
                    ReportTable.pill(status.label, status.color),
                    ReportTable.text('${report.count(status)}'),
                    ReportTable.percent(report.count(status) / total),
                  ],
              ],
        totals: total == 0
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('$total', bold: true),
                const SizedBox.shrink(),
              ],
      ),
    );
  }

  Widget _summary(
    String key,
    String title,
    String label,
    List<LeadRow> rows,
    LeadsReport report, {
    bool showOverdue = true,
  }) {
    return DashboardPanel(
      key: ValueKey(key),
      title: title,
      subtitle: showOverdue
          ? 'Leads from the period; overdue follow-ups as of today'
          : 'Leads from the period',
      child: ReportTable(
        minWidth: showOverdue ? 820 : 720,
        columns: [
          ReportColumn(label, flex: 1.8),
          const ReportColumn('Leads', numeric: true),
          const ReportColumn('Open', numeric: true),
          const ReportColumn('Won', numeric: true),
          const ReportColumn('Lost', numeric: true),
          if (showOverdue) const ReportColumn('Overdue', numeric: true),
          const ReportColumn('Converted', flex: 1.1, numeric: true),
        ],
        rows: [
          for (final r in rows)
            [
              ReportTable.text(r.name, bold: true),
              ReportTable.text('${r.total}'),
              ReportTable.text('${r.open}'),
              ReportTable.text('${r.won}', color: AppColors.success),
              ReportTable.text(
                '${r.lost}',
                color: AppColors.textSecondaryLight,
              ),
              if (showOverdue)
                ReportTable.text(
                  '${r.overdue}',
                  color: r.overdue > 0 ? AppColors.error : null,
                ),
              ReportTable.percent(r.conversion),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.leads.length}', bold: true),
                ReportTable.text('${report.open}', bold: true),
                ReportTable.text('${report.won}', bold: true),
                ReportTable.text('${report.lost}', bold: true),
                if (showOverdue)
                  ReportTable.text('${report.overdue.length}', bold: true),
                ReportTable.percent(report.conversion, bold: true),
              ],
      ),
    );
  }

  Widget _months(LeadsReport report) {
    final months = report.byMonth;
    return DashboardPanel(
      key: const ValueKey('leads-by-month'),
      title: 'Month by Month',
      subtitle: 'New leads each month, and how many of them were won',
      child: ReportTable(
        minWidth: 520,
        columns: const [
          ReportColumn('Month', flex: 1.4),
          ReportColumn('New Leads', numeric: true),
          ReportColumn('Won', numeric: true),
          ReportColumn('Converted', flex: 1.1, numeric: true),
        ],
        rows: [
          for (final m in months)
            [
              ReportTable.text(monthLabel(m.month), bold: true),
              ReportTable.text('${m.total}'),
              ReportTable.text('${m.won}', color: AppColors.success),
              ReportTable.percent(m.total == 0 ? 0 : m.won / m.total),
            ],
        ],
      ),
    );
  }

  Widget _overdue(LeadsReport report, DateTime today) {
    final rows = report.overdue;
    return DashboardPanel(
      key: const ValueKey('leads-overdue'),
      title: 'Overdue Follow-ups',
      subtitle: rows.isEmpty
          ? 'Nobody is waiting on a call'
          : '${rows.length} open leads · tap one to open it',
      child: ReportTable(
        minWidth: 860,
        rowKeys: [for (final l in rows) ValueKey('leads-overdue-${l.id}')],
        onRowTap: (i) => widget.onOpenLead(rows[i]),
        columns: const [
          ReportColumn('Lead', flex: 1.5),
          ReportColumn('Mobile', flex: 1.2),
          ReportColumn('Sales Executive', flex: 1.4),
          ReportColumn('Stage', flex: 1.2),
          ReportColumn('Was Due', flex: 1.1),
          ReportColumn('Days Late', numeric: true),
        ],
        rows: [
          for (final l in rows)
            [
              ReportTable.text(l.name, bold: true),
              ReportTable.text(l.mobile, color: AppColors.textSecondaryLight),
              ReportTable.text(LeadsReport.ownerOf(l)),
              ReportTable.pill(l.status.label, l.status.color),
              ReportTable.text(DateText.shortDate(l.nextFollowUp!)),
              ReportTable.text(
                '${today.difference(l.nextFollowUp!).inDays}',
                bold: true,
                color: AppColors.error,
              ),
            ],
        ],
      ),
    );
  }
}
