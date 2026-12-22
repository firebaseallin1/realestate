import 'package:flutter/material.dart';

import '../../core/controllers/booking_controller.dart';
import '../../core/controllers/site_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_text.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../dashboard/widgets/dashboard_panel.dart';
import '../dashboard/widgets/dashboard_stats.dart';
import '../dashboard/widgets/report_table.dart';
import 'report_filters.dart';

/// One row of a sales summary: a site, an executive or a month.
class SalesRow {
  final String name;
  int bookings = 0;
  double value = 0;
  double paid = 0;

  SalesRow(this.name);

  double get balance => value - paid;

  double get paidRatio => value == 0 ? 0 : (paid / value).clamp(0, 1);
}

/// Bookings and money received in one month.
class SalesMonth {
  final DateTime month;
  int bookings = 0;
  double value = 0;
  double collected = 0;

  SalesMonth(this.month);
}

/// SalesReport sums bookings and collections for a [ReportFilter].
/// Bookings count by the day they were booked; collections by the day the
/// money came in, whenever the booking was made. Rejected bookings are left
/// out; bookings still awaiting approval are counted and also shown apart.
class SalesReport {
  /// Matching bookings, newest first.
  final List<Booking> bookings;

  /// Money received in the period on bookings for the site and executive.
  final List<(Booking, PaymentEntry)> collections;

  const SalesReport._(this.bookings, this.collections);

  factory SalesReport.build(
    List<Booking> all,
    ReportFilter filter,
    DateTime today,
  ) {
    bool matches(Booking b) =>
        b.status != BookingStatus.rejected &&
        (filter.siteId == null || b.siteId == filter.siteId) &&
        (filter.person == null || b.bookedBy == filter.person);

    final live = all.where(matches).toList();
    final bookings =
        live.where((b) => filter.includes(b.bookedOn, today)).toList()
          ..sort((a, b) => b.bookedOn.compareTo(a.bookedOn));
    final collections = [
      for (final b in live)
        for (final p in b.payments)
          if (filter.includes(p.date, today)) (b, p),
    ]..sort((a, b) => b.$2.date.compareTo(a.$2.date));
    return SalesReport._(bookings, collections);
  }

  int get pending =>
      bookings.where((b) => b.status == BookingStatus.pending).length;

  double get value => bookings.fold(0, (sum, b) => sum + b.totalValue);

  /// Paid so far on the bookings made in the period.
  double get paid => bookings.fold(0, (sum, b) => sum + b.totalPaid);

  double get balance => value - paid;

  double get collected => collections.fold(0, (sum, c) => sum + c.$2.amount);

  /// Bookings with a bank loan still to pay out, and how much.
  int get loansPending => bookings.where(_loanToCome).length;

  double get loanToCome => bookings.fold(0, (sum, b) => sum + _loanLeft(b));

  static double _loanLeft(Booking b) => PaymentPart.values.fold(
    0.0,
    (sum, part) => sum + b.loanToComeFor(part).clamp(0, double.infinity),
  );

  static bool _loanToCome(Booking b) => _loanLeft(b) > 0;

  List<SalesRow> _group(String Function(Booking) keyOf) {
    final rows = <String, SalesRow>{};
    for (final b in bookings) {
      final row = rows.putIfAbsent(keyOf(b), () => SalesRow(keyOf(b)));
      row.bookings++;
      row.value += b.totalValue;
      row.paid += b.totalPaid;
    }
    return rows.values.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  List<SalesRow> get bySite => _group((b) => b.siteName);

  List<SalesRow> get byPerson =>
      _group((b) => b.bookedBy.isEmpty ? 'Not recorded' : b.bookedBy);

  /// Every month from the first booking or collection to the last, newest
  /// first, so quiet months show as zero.
  List<SalesMonth> get byMonth {
    final dates = [
      for (final b in bookings) b.bookedOn,
      for (final c in collections) c.$2.date,
    ];
    if (dates.isEmpty) return const [];
    dates.sort();
    final months = {
      for (final m in monthsBetween(dates.first, dates.last)) m: SalesMonth(m),
    };
    SalesMonth of(DateTime d) => months[DateTime(d.year, d.month)]!;
    for (final b in bookings) {
      of(b.bookedOn)
        ..bookings += 1
        ..value += b.totalValue;
    }
    for (final c in collections) {
      of(c.$2.date).collected += c.$2.amount;
    }
    return months.values.toList();
  }

  /// Collections by how they were paid: (method, payments, amount).
  List<(PaymentMethod, int, double)> get byMethod => [
    for (final method in PaymentMethod.values)
      if (collections.where((c) => c.$2.method == method) case final rows
          when rows.isNotEmpty)
        (method, rows.length, rows.fold(0.0, (sum, c) => sum + c.$2.amount)),
  ];
}

/// SalesReportSection: the Admin's bookings and collections report.
class SalesReportSection extends StatefulWidget {
  final BookingController bookings;
  final SiteController sites;
  final bool wide;
  final ValueChanged<Booking> onOpenBooking;

  /// For tests; defaults to today.
  final DateTime? today;

  const SalesReportSection({
    super.key,
    required this.bookings,
    required this.sites,
    required this.wide,
    required this.onOpenBooking,
    this.today,
  });

  @override
  State<SalesReportSection> createState() => _SalesReportSectionState();
}

class _SalesReportSectionState extends State<SalesReportSection> {
  ReportFilter _filter = const ReportFilter();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.bookings, widget.sites]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final now = widget.today ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final all = widget.bookings.bookings;
    final report = SalesReport.build(all, _filter, today);
    final gap = SizedBox(height: widget.wide ? 16 : 12);
    final people = {
      for (final b in all)
        if (b.bookedBy.isNotEmpty) b.bookedBy,
    }.toList()..sort();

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
              icon: Icons.event_available_rounded,
              color: AppColors.primary,
              label: 'Bookings',
              value: '${report.bookings.length}',
              caption: report.pending == 0
                  ? 'All approved'
                  : '${report.pending} awaiting approval',
            ),
            StatCard(
              icon: Icons.sell_rounded,
              color: AppColors.primaryBright,
              label: 'Booked Value',
              value: MoneyText.short(report.value),
              caption: '${MoneyText.short(report.paid)} paid on these',
            ),
            StatCard(
              icon: Icons.payments_rounded,
              color: AppColors.success,
              label: 'Collected',
              value: MoneyText.short(report.collected),
              caption: '${report.collections.length} payments received',
            ),
            StatCard(
              icon: Icons.pending_actions_rounded,
              color: AppColors.error,
              label: 'Balance Due',
              value: MoneyText.short(report.balance),
              caption: report.loansPending == 0
                  ? 'On these bookings'
                  : '${MoneyText.short(report.loanToCome)} loan to come (${report.loansPending})',
            ),
          ],
        ),
        gap,
        _summary('sales-by-site', 'By Site', 'Site', report.bySite, report),
        gap,
        _summary(
          'sales-by-person',
          'By Sales Executive',
          'Sales Executive',
          report.byPerson,
          report,
        ),
        gap,
        _months(report),
        gap,
        _methods(report),
        gap,
        _bookings(report),
      ],
    );
  }

  Widget _summary(
    String key,
    String title,
    String label,
    List<SalesRow> rows,
    SalesReport report,
  ) {
    return DashboardPanel(
      key: ValueKey(key),
      title: title,
      subtitle: 'Bookings made in the period, and what is paid on them',
      child: ReportTable(
        minWidth: 760,
        columns: [
          ReportColumn(label, flex: 2),
          const ReportColumn('Bookings', numeric: true),
          const ReportColumn('Value', flex: 1.3, numeric: true),
          const ReportColumn('Paid', flex: 1.3, numeric: true),
          const ReportColumn('Balance', flex: 1.3, numeric: true),
          const ReportColumn('Paid %', flex: 1.1, numeric: true),
        ],
        rows: [
          for (final r in rows)
            [
              ReportTable.text(r.name, bold: true),
              ReportTable.text('${r.bookings}'),
              ReportTable.text(MoneyText.full(r.value)),
              ReportTable.text(
                MoneyText.full(r.paid),
                color: AppColors.success,
              ),
              ReportTable.text(
                MoneyText.full(r.balance),
                color: r.balance > 0 ? AppColors.error : null,
              ),
              ReportTable.percent(r.paidRatio),
            ],
        ],
        totals: rows.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.bookings.length}', bold: true),
                ReportTable.text(MoneyText.full(report.value), bold: true),
                ReportTable.text(MoneyText.full(report.paid), bold: true),
                ReportTable.text(MoneyText.full(report.balance), bold: true),
                ReportTable.percent(
                  report.value == 0
                      ? 0
                      : (report.paid / report.value).clamp(0, 1),
                  bold: true,
                ),
              ],
      ),
    );
  }

  Widget _months(SalesReport report) {
    final months = report.byMonth;
    return DashboardPanel(
      key: const ValueKey('sales-by-month'),
      title: 'Month by Month',
      subtitle: 'Bookings made and money received each month',
      child: ReportTable(
        minWidth: 600,
        columns: const [
          ReportColumn('Month', flex: 1.4),
          ReportColumn('Bookings', numeric: true),
          ReportColumn('Booked Value', flex: 1.4, numeric: true),
          ReportColumn('Collected', flex: 1.4, numeric: true),
        ],
        rows: [
          for (final m in months)
            [
              ReportTable.text(monthLabel(m.month), bold: true),
              ReportTable.text('${m.bookings}'),
              ReportTable.text(MoneyText.full(m.value)),
              ReportTable.text(
                MoneyText.full(m.collected),
                color: AppColors.success,
              ),
            ],
        ],
        totals: months.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.bookings.length}', bold: true),
                ReportTable.text(MoneyText.full(report.value), bold: true),
                ReportTable.text(MoneyText.full(report.collected), bold: true),
              ],
      ),
    );
  }

  Widget _methods(SalesReport report) {
    final methods = report.byMethod;
    return DashboardPanel(
      key: const ValueKey('sales-by-method'),
      title: 'Collections by Method',
      subtitle: 'Money received in the period',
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
              ReportTable.text(
                MoneyText.full(amount),
                color: AppColors.success,
              ),
              ReportTable.percent(
                report.collected == 0 ? 0 : amount / report.collected,
              ),
            ],
        ],
        totals: methods.isEmpty
            ? null
            : [
                ReportTable.text('Total', bold: true),
                ReportTable.text('${report.collections.length}', bold: true),
                ReportTable.text(MoneyText.full(report.collected), bold: true),
                const SizedBox.shrink(),
              ],
      ),
    );
  }

  Widget _bookings(SalesReport report) {
    final rows = report.bookings;
    return DashboardPanel(
      key: const ValueKey('sales-bookings'),
      title: 'Bookings',
      subtitle: '${rows.length} in the period · tap one to open it',
      child: ReportTable(
        minWidth: 1100,
        rowKeys: [for (final b in rows) ValueKey('sales-booking-${b.id}')],
        onRowTap: (i) => widget.onOpenBooking(rows[i]),
        columns: const [
          ReportColumn('Date', flex: 1),
          ReportColumn('Customer', flex: 1.5),
          ReportColumn('Site · Plot', flex: 1.8),
          ReportColumn('Type', flex: 1.1),
          ReportColumn('Sales Executive', flex: 1.3),
          ReportColumn('Status', flex: 1.2),
          ReportColumn('Value', flex: 1.2, numeric: true),
          ReportColumn('Paid', flex: 1.2, numeric: true),
          ReportColumn('Balance', flex: 1.2, numeric: true),
        ],
        rows: [
          for (final b in rows)
            [
              ReportTable.text(DateText.shortDate(b.bookedOn)),
              ReportTable.text(b.customer.name, bold: true),
              ReportTable.text(
                '${b.siteName} · ${b.plotNumber}',
                color: AppColors.textSecondaryLight,
              ),
              ReportTable.text(
                b.type == BookingType.withConstruction
                    ? 'Plot + House'
                    : 'Plot',
                color: AppColors.textSecondaryLight,
              ),
              ReportTable.text(
                b.bookedBy.isEmpty ? ReportTable.blank : b.bookedBy,
              ),
              ReportTable.pill(b.status.label, b.status.color),
              ReportTable.text(MoneyText.full(b.totalValue)),
              ReportTable.text(
                MoneyText.full(b.totalPaid),
                color: AppColors.success,
              ),
              ReportTable.text(
                MoneyText.full(b.balance),
                color: b.balance > 0 ? AppColors.error : null,
              ),
            ],
        ],
      ),
    );
  }
}
