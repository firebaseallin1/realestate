import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate/core/controllers/booking_controller.dart';
import 'package:real_estate/core/controllers/lead_controller.dart';
import 'package:real_estate/core/controllers/site_controller.dart';
import 'package:real_estate/models/app_user.dart';
import 'package:real_estate/models/booking.dart';
import 'package:real_estate/models/lead.dart';
import 'package:real_estate/screens/dashboard/widgets/dashboard_section.dart';
import 'package:real_estate/screens/reports/leads_report_section.dart';
import 'package:real_estate/screens/reports/report_filters.dart';
import 'package:real_estate/screens/reports/sales_report_section.dart';

final _today = DateTime(2026, 12, 22);

Booking _booking(
  String id, {
  required DateTime on,
  String site = 's1',
  String by = 'Priya',
  double value = 1000000,
  List<PaymentEntry> payments = const [],
  BookingStatus status = BookingStatus.approved,
  LoanDetails? loan,
}) {
  return Booking(
    id: id,
    siteId: site,
    siteName: site == 's1' ? 'Green Meadows' : 'River Front',
    plotNumber: 'P-$id',
    customer: Customer(name: 'Customer $id', mobile: '98480000$id'),
    type: BookingType.withoutConstruction,
    plans: [
      PaymentPlan(
        part: PaymentPart.plot,
        value: value,
        mode: loan == null ? PaymentMode.fullPayment : PaymentMode.loan,
        loan: loan,
      ),
    ],
    payments: payments,
    status: status,
    bookedOn: on,
    bookedBy: by,
  );
}

PaymentEntry _paid(
  String id,
  double amount,
  DateTime on, [
  PaymentMethod method = PaymentMethod.upi,
]) => PaymentEntry(
  id: id,
  part: PaymentPart.plot,
  amount: amount,
  date: on,
  method: method,
);

Lead _lead(
  String id, {
  required DateTime on,
  LeadSource source = LeadSource.walkIn,
  LeadStatus status = LeadStatus.newLead,
  String owner = 'Priya',
  String? site = 's1',
  DateTime? next,
}) {
  return Lead(
    id: id,
    name: 'Lead $id',
    mobile: '90000000$id',
    source: source,
    status: status,
    ownerName: owner,
    siteId: site,
    nextFollowUp: next,
    createdAt: on,
  );
}

void main() {
  group('ReportFilter', () {
    test(
      'periods cover whole months and years; custom includes its last day',
      () {
        (DateTime, DateTime)? range(ReportPeriod p, [DateTimeRange? custom]) =>
            ReportFilter(period: p, custom: custom).rangeOn(_today);

        expect(range(ReportPeriod.thisMonth), (
          DateTime(2026, 12),
          DateTime(2027),
        ));
        expect(range(ReportPeriod.lastMonth), (
          DateTime(2026, 11),
          DateTime(2026, 12),
        ));
        expect(range(ReportPeriod.last3Months), (
          DateTime(2026, 10),
          DateTime(2027),
        ));
        expect(range(ReportPeriod.thisYear), (DateTime(2026), DateTime(2027)));
        expect(range(ReportPeriod.allTime), isNull);

        final custom = ReportFilter(
          period: ReportPeriod.custom,
          custom: DateTimeRange(
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 10),
          ),
        );
        expect(custom.includes(DateTime(2026, 12, 10), _today), isTrue);
        expect(custom.includes(DateTime(2026, 12, 11), _today), isFalse);
        expect(custom.describe(_today), '1 Dec 2026 – 10 Dec 2026');
        expect(const ReportFilter().describe(_today), 'All time');
      },
    );

    test('January\'s last month is December of the year before', () {
      final range = const ReportFilter(period: ReportPeriod.lastMonth)
          .rangeOn(DateTime(2027, 1, 5));
      expect(range, (DateTime(2026, 12), DateTime(2027)));
    });
  });

  group('SalesReport', () {
    final bookings = [
      _booking(
        'b1',
        on: DateTime(2026, 12, 3),
        payments: [
          _paid('p1', 200000, DateTime(2026, 12, 3)),
          _paid('p2', 100000, DateTime(2026, 12, 15), PaymentMethod.cash),
        ],
      ),
      _booking(
        'b2',
        on: DateTime(2026, 10, 9),
        site: 's2',
        by: 'Ravi',
        value: 2000000,
        payments: [
          _paid('p3', 500000, DateTime(2026, 10, 9)),
          _paid('p4', 250000, DateTime(2026, 12, 1)),
        ],
        loan: const LoanDetails(bankName: 'SBI', amount: 1200000),
      ),
      _booking(
        'b3',
        on: DateTime(2026, 12, 20),
        status: BookingStatus.pending,
        value: 500000,
      ),
      _booking(
        'b4',
        on: DateTime(2026, 12, 5),
        status: BookingStatus.rejected,
        value: 9000000,
      ),
    ];

    test('all time: bookings, value, paid, collections and loans; rejected left out', () {
      final r = SalesReport.build(bookings, const ReportFilter(), _today);
      expect(r.bookings.map((b) => b.id), ['b3', 'b1', 'b2']);
      expect(r.pending, 1);
      expect(r.value, 3500000);
      expect(r.paid, 1050000);
      expect(r.balance, 2450000);
      expect(r.collected, 1050000);
      expect(r.loansPending, 1);
      expect(r.loanToCome, 1200000);

      expect(
        [for (final s in r.bySite) (s.name, s.bookings, s.value, s.paid)],
        [
          ('River Front', 1, 2000000.0, 750000.0),
          ('Green Meadows', 2, 1500000.0, 300000.0),
        ],
      );
      expect([for (final p in r.byPerson) p.name], ['Ravi', 'Priya']);

      // Months from October to December, the quiet November too.
      expect(
        [
          for (final m in r.byMonth)
            (monthLabel(m.month), m.bookings, m.value, m.collected),
        ],
        [
          ('Dec 2026', 2, 1500000.0, 550000.0),
          ('Nov 2026', 0, 0.0, 0.0),
          ('Oct 2026', 1, 2000000.0, 500000.0),
        ],
      );
      expect(r.byMethod, [
        (PaymentMethod.cash, 1, 100000.0),
        (PaymentMethod.upi, 3, 950000.0),
      ]);
    });

    test(
      'this month counts money received this month, even on older bookings',
      () {
        final r = SalesReport.build(
          bookings,
          const ReportFilter(period: ReportPeriod.thisMonth),
          _today,
        );
        expect(r.bookings.map((b) => b.id), ['b3', 'b1']);
        expect(r.value, 1500000);
        expect(r.paid, 300000);
        // b1's two payments and b2's December payment.
        expect(r.collected, 550000);
      },
    );

    test('site and executive narrow bookings and collections', () {
      final ravi = SalesReport.build(
        bookings,
        const ReportFilter(person: 'Ravi'),
        _today,
      );
      expect(ravi.bookings.map((b) => b.id), ['b2']);
      expect(ravi.collected, 750000);

      final s1 = SalesReport.build(
        bookings,
        const ReportFilter(siteId: 's1'),
        _today,
      );
      expect(s1.bookings.map((b) => b.id), ['b3', 'b1']);
      expect(s1.collected, 300000);
    });
  });

  group('LeadsReport', () {
    final leads = [
      _lead('1', on: DateTime(2026, 12, 2), status: LeadStatus.won),
      _lead(
        '2',
        on: DateTime(2026, 12, 10),
        source: LeadSource.qrCode,
        next: DateTime(2026, 12, 18),
      ),
      _lead(
        '3',
        on: DateTime(2026, 11, 4),
        source: LeadSource.qrCode,
        status: LeadStatus.lost,
        next: DateTime(2026, 12, 1),
      ),
      _lead(
        '4',
        on: DateTime(2026, 10, 20),
        owner: '',
        site: 's2',
        status: LeadStatus.interested,
        next: DateTime(2026, 11, 30),
      ),
      _lead(
        '5',
        on: DateTime(2026, 12, 21),
        owner: 'Ravi',
        next: DateTime(2026, 12, 22),
      ),
    ];

    test('all time: outcomes, conversion and overdue follow-ups', () {
      final r = LeadsReport.build(leads, const ReportFilter(), _today);
      expect(r.leads.length, 5);
      expect(r.won, 1);
      expect(r.lost, 1);
      expect(r.open, 3);
      expect(r.conversion, 0.2);
      // Lost leads and follow-ups due today are not overdue; oldest first.
      expect(r.overdue.map((l) => l.id), ['4', '2']);

      expect(
        [
          for (final s in r.bySource(_today))
            (s.name, s.total, s.won, s.lost, s.open),
        ],
        [('Walk-in', 3, 1, 0, 2), ('QR Enquiry', 2, 0, 1, 1)],
      );
      expect(
        [for (final p in r.byPerson(_today)) (p.name, p.total, p.overdue)],
        [('Priya', 3, 1), ('Ravi', 1, 0), (LeadsReport.unassigned, 1, 1)],
      );
      expect(
        [for (final m in r.byMonth) (monthLabel(m.month), m.total, m.won)],
        [('Dec 2026', 3, 1), ('Nov 2026', 1, 0), ('Oct 2026', 1, 0)],
      );
    });

    test(
      'the period narrows leads but overdue follow-ups stay as of today',
      () {
        final r = LeadsReport.build(
          leads,
          const ReportFilter(period: ReportPeriod.thisMonth),
          _today,
        );
        expect(r.leads.map((l) => l.id), ['5', '2', '1']);
        expect(r.overdue.map((l) => l.id), ['4', '2']);

        final unassigned = LeadsReport.build(
          leads,
          const ReportFilter(person: LeadsReport.unassigned),
          _today,
        );
        expect(unassigned.leads.map((l) => l.id), ['4']);
        final s2 = LeadsReport.build(
          leads,
          const ReportFilter(siteId: 's2'),
          _today,
        );
        expect(s2.overdue.map((l) => l.id), ['4']);
      },
    );
  });

  test('Sales and leads reports are Admin-only, under Reports', () {
    for (final section in [
      DashboardSection.salesReport,
      DashboardSection.leadsReport,
    ]) {
      expect(section.group, MenuGroup.reports);
      for (final role in UserRole.values) {
        expect(section.allows(role), role == UserRole.admin);
      }
    }
  });

  Future<void> pump(WidgetTester tester, Size size, Widget child) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Sales report shows sample bookings and opens one', (
    tester,
  ) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      final sites = SiteController.test();
      final bookings = BookingController(sites);
      Booking? opened;
      await pump(
        tester,
        size,
        SalesReportSection(
          bookings: bookings,
          sites: sites,
          wide: size.width > 900,
          today: _today,
          onOpenBooking: (b) => opened = b,
        ),
      );

      for (final key in [
        'sales-by-site',
        'sales-by-person',
        'sales-by-month',
        'sales-by-method',
        'sales-bookings',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      final first = bookings.bookings
          .where((b) => b.status != BookingStatus.rejected)
          .reduce((a, b) => a.bookedOn.isAfter(b.bookedOn) ? a : b);
      final row = find.byKey(ValueKey('sales-booking-${first.id}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(row) + const Offset(30, 10));
      expect(opened?.id, first.id);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Picking a period and a site narrows the sales report', (
    tester,
  ) async {
    final sites = SiteController.test();
    final bookings = BookingController(sites);
    await pump(
      tester,
      const Size(1440, 1000),
      SalesReportSection(
        bookings: bookings,
        sites: sites,
        wide: true,
        today: _today,
        onOpenBooking: (_) {},
      ),
    );
    final live = bookings.bookings
        .where((b) => b.status != BookingStatus.rejected)
        .length;
    expect(
      find.text('$live in the period · tap one to open it'),
      findsOneWidget,
    );

    // The sample bookings are from August to October 2026.
    await tester.tap(find.byKey(const ValueKey('report-period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This Month').last);
    await tester.pumpAndSettle();
    expect(find.text('0 in the period · tap one to open it'), findsOneWidget);
    expect(find.text('1 Dec 2026 – 31 Dec 2026'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('report-period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Time').last);
    await tester.pumpAndSettle();
    final site = sites.sites.first;
    final atSite = bookings.bookings
        .where((b) => b.status != BookingStatus.rejected && b.siteId == site.id)
        .length;
    await tester.tap(find.byKey(const ValueKey('report-site')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(site.name).last);
    await tester.pumpAndSettle();
    expect(
      find.text('$atSite in the period · tap one to open it'),
      findsOneWidget,
    );
  });

  testWidgets('Leads report shows sample leads and their overdue follow-ups', (
    tester,
  ) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      final sites = SiteController.test();
      final leads = LeadController();
      Lead? opened;
      await pump(
        tester,
        size,
        LeadsReportSection(
          leads: leads,
          sites: sites,
          wide: size.width > 900,
          onOpenLead: (l) => opened = l,
        ),
      );

      for (final key in [
        'leads-by-status',
        'leads-by-source',
        'leads-by-person',
        'leads-by-month',
        'leads-overdue',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      final today = DateTime.now();
      final overdue = leads.leads.where(
        (l) => LeadsReport.isOverdue(
          l,
          DateTime(today.year, today.month, today.day),
        ),
      );
      expect(overdue, isNotEmpty);
      final row = find.byKey(ValueKey('leads-overdue-${overdue.first.id}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(row) + const Offset(30, 10));
      expect(opened, isNotNull);
      expect(tester.takeException(), isNull);
    }
  });
}
