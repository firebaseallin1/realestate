import 'package:flutter/material.dart';

import '../../core/controllers/construction_controller.dart';
import '../../core/controllers/site_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../../models/construction.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import '../dashboard/widgets/dashboard_stats.dart';
import '../dashboard/widgets/report_table.dart';
import 'report_filters.dart';

/// Materials, labour and godown stock spent in a period.
class CostSplit {
  double materials = 0;
  double labour = 0;
  double godown = 0;

  double get total => materials + labour + godown;

  void add(CostSplit other) {
    materials += other.materials;
    labour += other.labour;
    godown += other.godown;
  }
}

/// One house: what it cost in the period, and where it stands overall.
class HouseCost {
  final ConstructionProject project;
  final CostSplit spent;

  HouseCost(this.project, this.spent);

  Booking get booking => project.booking;

  double get budget => project.budget;

  /// Everything spent on it so far, whatever the period.
  double get costToDate => project.totalCost;

  /// Paid by the customer towards construction so far.
  double get received => booking.paidFor(PaymentPart.construction);

  double get usedRatio => budget == 0 ? 0 : costToDate / budget;
}

/// One site's houses added up.
class SiteCost {
  final String name;
  int houses = 0;
  final CostSplit spent = CostSplit();
  double budget = 0;
  double costToDate = 0;

  SiteCost(this.name);

  double get usedRatio => budget == 0 ? 0 : costToDate / budget;
}

/// One material over every house, received directly or from the godown.
class MaterialCost {
  final String name;
  final String unit;
  double quantity = 0;
  double amount = 0;

  MaterialCost(this.name, this.unit);
}

/// ConstructionCostReport adds up what houses cost for a [ReportFilter]:
/// materials received at the house, its share of labour and stock taken
/// from the godown, each counted on its own day. Budget, cost to date and
/// money received are as of today.
class ConstructionCostReport {
  final List<HouseCost> houses;
  final Map<DateTime, CostSplit> _months;
  final Map<String, MaterialCost> _materials;

  ConstructionCostReport._(this.houses, this._months, this._materials);

  factory ConstructionCostReport.build(
    List<ConstructionProject> projects,
    ReportFilter filter,
    DateTime today,
  ) {
    final months = <DateTime, CostSplit>{};
    final materials = <String, MaterialCost>{};
    CostSplit month(DateTime d) =>
        months.putIfAbsent(DateTime(d.year, d.month), CostSplit.new);
    MaterialCost material(String name, String unit) {
      final key =
          '${name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase()}|${unit.trim().toLowerCase()}';
      return materials.putIfAbsent(
        key,
        () => MaterialCost(name.trim(), unit.trim()),
      );
    }

    final houses = <HouseCost>[];
    for (final p in projects) {
      if (filter.siteId != null && p.booking.siteId != filter.siteId) continue;
      final spent = CostSplit();
      for (final m in p.materials) {
        for (final r in m.receipts) {
          if (!filter.includes(r.date, today)) continue;
          spent.materials += r.amount;
          month(r.date).materials += r.amount;
          material(m.name, m.unit)
            ..quantity += r.quantity
            ..amount += r.amount;
        }
      }
      for (final l in p.labour) {
        if (!filter.includes(l.date, today)) continue;
        spent.labour += l.share;
        month(l.date).labour += l.share;
      }
      for (final i in p.issued) {
        if (!filter.includes(i.date, today)) continue;
        spent.godown += i.amount;
        month(i.date).godown += i.amount;
        material(i.name, i.unit)
          ..quantity += i.quantity
          ..amount += i.amount;
      }
      houses.add(HouseCost(p, spent));
    }
    houses.sort((a, b) {
      final bySpent = b.spent.total.compareTo(a.spent.total);
      return bySpent != 0
          ? bySpent
          : a.booking.plotNumber.compareTo(b.booking.plotNumber);
    });
    return ConstructionCostReport._(houses, months, materials);
  }

  CostSplit get spent {
    final total = CostSplit();
    for (final h in houses) {
      total.add(h.spent);
    }
    return total;
  }

  double get budget => houses.fold(0, (sum, h) => sum + h.budget);

  double get costToDate => houses.fold(0, (sum, h) => sum + h.costToDate);

  double get received => houses.fold(0, (sum, h) => sum + h.received);

  /// Houses whose cost so far is above their budget.
  List<HouseCost> get overBudget =>
      houses.where((h) => h.budget > 0 && h.costToDate > h.budget).toList();

  List<SiteCost> get bySite {
    final sites = <String, SiteCost>{};
    for (final h in houses) {
      final site =
          sites.putIfAbsent(
              h.booking.siteName,
              () => SiteCost(h.booking.siteName),
            )
            ..houses += 1
            ..budget += h.budget
            ..costToDate += h.costToDate;
      site.spent.add(h.spent);
    }
    return sites.values.toList()
      ..sort((a, b) => b.spent.total.compareTo(a.spent.total));
  }

  /// Every month from the first cost to the last, newest first.
  List<(DateTime, CostSplit)> get byMonth {
    if (_months.isEmpty) return const [];
    final keys = _months.keys.toList()..sort();
    return [
      for (final m in monthsBetween(keys.first, keys.last))
        (m, _months[m] ?? CostSplit()),
    ];
  }

  /// Materials by what they cost, dearest first.
  List<MaterialCost> get materials =>
      _materials.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
}

String _quantity(double q) =>
    q == q.roundToDouble() ? '${q.round()}' : q.toStringAsFixed(2);

/// ConstructionCostReportSection: the Admin's construction cost report.
class ConstructionCostReportSection extends StatefulWidget {
  final ConstructionController construction;
  final SiteController sites;
  final bool wide;
  final ValueChanged<ConstructionProject> onOpenProject;

  /// For tests; defaults to today.
  final DateTime? today;

  const ConstructionCostReportSection({
    super.key,
    required this.construction,
    required this.sites,
    required this.wide,
    required this.onOpenProject,
    this.today,
  });

  @override
  State<ConstructionCostReportSection> createState() =>
      _ConstructionCostReportSectionState();
}

class _ConstructionCostReportSectionState
    extends State<ConstructionCostReportSection> {
  ReportFilter _filter = const ReportFilter();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.construction, widget.sites]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final now = widget.today ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final report = ConstructionCostReport.build(
      widget.construction.projects,
      _filter,
      today,
    );
    final spent = report.spent;
    final gap = SizedBox(height: widget.wide ? 16 : 12);
    final over = report.overBudget.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportFilterBar(
          filter: _filter,
          onChanged: (f) => setState(() => _filter = f),
          sites: [for (final s in widget.sites.sites) (s.id, s.name)],
          today: today,
        ),
        gap,
        StatCardGrid(
          columns: widget.wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.home_work_outlined,
              color: AppColors.primary,
              label: 'Houses',
              value: '${report.houses.length}',
              caption: over == 0 ? 'None over budget' : '$over over budget',
            ),
            StatCard(
              icon: Icons.construction_rounded,
              color: AppColors.error,
              label: 'Spent',
              value: MoneyText.short(spent.total),
              caption: 'In the period',
            ),
            StatCard(
              icon: Icons.account_balance_outlined,
              color: AppColors.primaryBright,
              label: 'Budget',
              value: MoneyText.short(report.budget),
              caption: '${MoneyText.short(report.costToDate)} spent to date',
            ),
            StatCard(
              icon: Icons.payments_rounded,
              color: AppColors.success,
              label: 'Received',
              value: MoneyText.short(report.received),
              caption: 'From customers for construction',
            ),
          ],
        ),
        gap,
        _split(spent),
        gap,
        _houses(report),
        gap,
        _sites(report),
        gap,
        _months(report),
        gap,
        _materials(report),
      ],
    );
  }

  Widget _split(CostSplit spent) {
    return DashboardPanel(
      key: const ValueKey('cost-split'),
      title: 'Where the Money Went',
      subtitle: 'Spent in the period',
      child: ReportTable(
        minWidth: 480,
        columns: const [
          ReportColumn('Cost', flex: 1.8),
          ReportColumn('Amount', flex: 1.4, numeric: true),
          ReportColumn('Share', flex: 1.1, numeric: true),
        ],
        rows: spent.total == 0
            ? const []
            : [
                for (final (label, amount) in [
                  ('Materials received at houses', spent.materials),
                  ('Labour', spent.labour),
                  ('Stock from godowns', spent.godown),
                ])
                  [
                    ReportTable.text(label, bold: true),
                    ReportTable.text(MoneyText.full(amount)),
                    ReportTable.percent(amount / spent.total),
                  ],
              ],
        totals: spent.total == 0
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text(MoneyText.full(spent.total), bold: true),
                const SizedBox.shrink(),
              ],
      ),
    );
  }

  Widget _houses(ConstructionCostReport report) {
    final rows = report.houses;
    final spent = report.spent;
    return DashboardPanel(
      key: const ValueKey('cost-houses'),
      title: 'By House',
      subtitle: 'Spent in the period; budget and cost to date as of today · tap one to open it',
      child: ReportTable(
        minWidth: 1240,
        rowKeys: [for (final h in rows) ValueKey('cost-house-${h.project.id}')],
        onRowTap: (i) => widget.onOpenProject(rows[i].project),
        columns: const [
          ReportColumn('House', flex: 1.8),
          ReportColumn('Site', flex: 1.4),
          ReportColumn('Progress', flex: 1, numeric: true),
          ReportColumn('Materials', flex: 1.2, numeric: true),
          ReportColumn('Labour', flex: 1.2, numeric: true),
          ReportColumn('Godown', flex: 1.2, numeric: true),
          ReportColumn('Spent', flex: 1.2, numeric: true),
          ReportColumn('Budget', flex: 1.2, numeric: true),
          ReportColumn('Cost to Date', flex: 1.2, numeric: true),
          ReportColumn('Used', flex: 1, numeric: true),
        ],
        rows: [
          for (final h in rows)
            [
              ReportTable.text(
                '${h.booking.customer.name} · ${h.booking.plotNumber}',
                bold: true,
              ),
              ReportTable.text(
                h.booking.siteName,
                color: AppColors.textSecondaryLight,
              ),
              ReportTable.text('${h.project.progress}%'),
              ReportTable.text(MoneyText.full(h.spent.materials)),
              ReportTable.text(MoneyText.full(h.spent.labour)),
              ReportTable.text(MoneyText.full(h.spent.godown)),
              ReportTable.text(MoneyText.full(h.spent.total), bold: true),
              ReportTable.text(
                h.budget == 0 ? ReportTable.blank : MoneyText.full(h.budget),
              ),
              ReportTable.text(
                MoneyText.full(h.costToDate),
                color: h.budget > 0 && h.costToDate > h.budget
                    ? AppColors.error
                    : null,
              ),
              ReportTable.percent(h.usedRatio.clamp(0, 1)),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                const SizedBox.shrink(),
                const SizedBox.shrink(),
                ReportTable.text(MoneyText.full(spent.materials), bold: true),
                ReportTable.text(MoneyText.full(spent.labour), bold: true),
                ReportTable.text(MoneyText.full(spent.godown), bold: true),
                ReportTable.text(MoneyText.full(spent.total), bold: true),
                ReportTable.text(MoneyText.full(report.budget), bold: true),
                ReportTable.text(MoneyText.full(report.costToDate), bold: true),
                ReportTable.percent(
                  report.budget == 0
                      ? 0
                      : (report.costToDate / report.budget).clamp(0, 1),
                  bold: true,
                ),
              ],
      ),
    );
  }

  Widget _sites(ConstructionCostReport report) {
    final rows = report.bySite;
    final spent = report.spent;
    return DashboardPanel(
      key: const ValueKey('cost-sites'),
      title: 'By Site',
      subtitle: 'Spent in the period; budget and cost to date as of today',
      child: ReportTable(
        minWidth: 1000,
        columns: const [
          ReportColumn('Site', flex: 1.8),
          ReportColumn('Houses', numeric: true),
          ReportColumn('Materials', flex: 1.2, numeric: true),
          ReportColumn('Labour', flex: 1.2, numeric: true),
          ReportColumn('Godown', flex: 1.2, numeric: true),
          ReportColumn('Spent', flex: 1.2, numeric: true),
          ReportColumn('Budget', flex: 1.2, numeric: true),
          ReportColumn('Used', flex: 1, numeric: true),
        ],
        rows: [
          for (final s in rows)
            [
              ReportTable.text(s.name, bold: true),
              ReportTable.text('${s.houses}'),
              ReportTable.text(MoneyText.full(s.spent.materials)),
              ReportTable.text(MoneyText.full(s.spent.labour)),
              ReportTable.text(MoneyText.full(s.spent.godown)),
              ReportTable.text(MoneyText.full(s.spent.total), bold: true),
              ReportTable.text(MoneyText.full(s.budget)),
              ReportTable.percent(s.usedRatio.clamp(0, 1)),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.houses.length}', bold: true),
                ReportTable.text(MoneyText.full(spent.materials), bold: true),
                ReportTable.text(MoneyText.full(spent.labour), bold: true),
                ReportTable.text(MoneyText.full(spent.godown), bold: true),
                ReportTable.text(MoneyText.full(spent.total), bold: true),
                ReportTable.text(MoneyText.full(report.budget), bold: true),
                ReportTable.percent(
                  report.budget == 0
                      ? 0
                      : (report.costToDate / report.budget).clamp(0, 1),
                  bold: true,
                ),
              ],
      ),
    );
  }

  Widget _months(ConstructionCostReport report) {
    final months = report.byMonth;
    final spent = report.spent;
    return DashboardPanel(
      key: const ValueKey('cost-months'),
      title: 'Month by Month',
      subtitle: 'What houses cost each month',
      child: ReportTable(
        minWidth: 720,
        columns: const [
          ReportColumn('Month', flex: 1.3),
          ReportColumn('Materials', flex: 1.2, numeric: true),
          ReportColumn('Labour', flex: 1.2, numeric: true),
          ReportColumn('Godown', flex: 1.2, numeric: true),
          ReportColumn('Total', flex: 1.2, numeric: true),
        ],
        rows: [
          for (final (month, split) in months)
            [
              ReportTable.text(monthLabel(month), bold: true),
              ReportTable.text(MoneyText.full(split.materials)),
              ReportTable.text(MoneyText.full(split.labour)),
              ReportTable.text(MoneyText.full(split.godown)),
              ReportTable.text(MoneyText.full(split.total), bold: true),
            ],
        ],
        totals: months.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text(MoneyText.full(spent.materials), bold: true),
                ReportTable.text(MoneyText.full(spent.labour), bold: true),
                ReportTable.text(MoneyText.full(spent.godown), bold: true),
                ReportTable.text(MoneyText.full(spent.total), bold: true),
              ],
      ),
    );
  }

  Widget _materials(ConstructionCostReport report) {
    final rows = report.materials;
    final total = rows.fold(0.0, (sum, m) => sum + m.amount);
    return DashboardPanel(
      key: const ValueKey('cost-materials'),
      title: 'Materials Used',
      subtitle: 'Received at houses or taken from godowns in the period',
      child: ReportTable(
        minWidth: 640,
        columns: const [
          ReportColumn('Material', flex: 1.8),
          ReportColumn('Quantity', flex: 1.2, numeric: true),
          ReportColumn('Amount', flex: 1.3, numeric: true),
          ReportColumn('Share', flex: 1.1, numeric: true),
        ],
        rows: [
          for (final m in rows)
            [
              ReportTable.text(m.name, bold: true),
              ReportTable.text('${_quantity(m.quantity)} ${m.unit}'),
              ReportTable.text(MoneyText.full(m.amount)),
              ReportTable.percent(total == 0 ? 0 : m.amount / total),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                const SizedBox.shrink(),
                ReportTable.text(MoneyText.full(total), bold: true),
                const SizedBox.shrink(),
              ],
      ),
    );
  }
}
