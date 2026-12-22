import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate/core/controllers/booking_controller.dart';
import 'package:real_estate/core/controllers/construction_controller.dart';
import 'package:real_estate/core/controllers/site_controller.dart';
import 'package:real_estate/models/app_user.dart';
import 'package:real_estate/models/booking.dart';
import 'package:real_estate/models/construction.dart';
import 'package:real_estate/models/godown.dart';
import 'package:real_estate/models/labour.dart';
import 'package:real_estate/models/supplier.dart';
import 'package:real_estate/screens/dashboard/widgets/dashboard_section.dart';
import 'package:real_estate/screens/payments/payments_section.dart';
import 'package:real_estate/screens/reports/construction_cost_report_section.dart';
import 'package:real_estate/screens/reports/payables_report_section.dart';
import 'package:real_estate/screens/reports/report_filters.dart';

final _today = DateTime(2026, 12, 22);

ConstructionProject _house(
  String id, {
  String site = 's1',
  double budget = 1000000,
  double received = 0,
  List<(DateTime, String, double, double)> materials = const [],
  List<(DateTime, double)> labour = const [],
  List<(DateTime, String, double, double)> issued = const [],
}) {
  final booking = Booking(
    id: id,
    siteId: site,
    siteName: site == 's1' ? 'Green Meadows' : 'River Front',
    plotNumber: 'P$id',
    customer: Customer(name: 'Owner $id', mobile: '9000000000'),
    type: BookingType.withConstruction,
    plans: [
      const PaymentPlan(part: PaymentPart.plot, value: 500000, mode: PaymentMode.fullPayment),
      PaymentPlan(part: PaymentPart.construction, value: budget, mode: PaymentMode.fullPayment),
    ],
    payments: [
      if (received > 0)
        PaymentEntry(
          id: 'r$id',
          part: PaymentPart.construction,
          amount: received,
          date: DateTime(2026, 9, 1),
          method: PaymentMethod.bankTransfer,
        ),
    ],
    status: BookingStatus.approved,
    bookedOn: DateTime(2026, 8, 1),
    bookedBy: 'Priya',
  );
  final project = ConstructionProject(booking: booking, stages: []);
  var n = 0;
  for (final (date, name, quantity, rate) in materials) {
    n++;
    project.materials.add(
      MaterialEntry(
        id: '$id-m$n',
        date: date,
        name: name,
        quantity: quantity,
        unit: 'bags',
        rate: rate,
        history: [MaterialReceipt(id: '$id-r$n', date: date, quantity: quantity, rate: rate, addedAt: date)],
      ),
    );
  }
  for (final (date, share) in labour) {
    project.labour.add(
      LabourShare(attendanceId: 'a${n++}', date: date, workers: const [], crews: const [], houses: 1, total: share, share: share),
    );
  }
  for (final (date, name, quantity, rate) in issued) {
    project.issued.add(
      StockIssue(
        id: '$id-i${n++}',
        itemId: 'g1',
        name: name,
        unit: 'bags',
        quantity: quantity,
        rate: rate,
        amount: quantity * rate,
        date: date,
      ),
    );
  }
  return project;
}

void main() {
  group('ConstructionCostReport', () {
    final houses = [
      _house(
        'h1',
        received: 300000,
        materials: [(DateTime(2026, 12, 5), 'Cement', 100, 400), (DateTime(2026, 10, 2), 'Steel', 10, 6000)],
        labour: [(DateTime(2026, 12, 6), 15000), (DateTime(2026, 11, 20), 5000)],
        issued: [(DateTime(2026, 12, 7), ' cement ', 20, 400)],
      ),
      _house(
        'h2',
        site: 's2',
        budget: 50000,
        materials: [(DateTime(2026, 12, 1), 'Sand', 5, 12000)],
      ),
    ];

    test('all time: split, houses, sites, months and materials', () {
      final r = ConstructionCostReport.build(houses, const ReportFilter(), _today);
      expect(r.spent.materials, 40000 + 60000 + 60000);
      expect(r.spent.labour, 20000);
      expect(r.spent.godown, 8000);
      expect(r.spent.total, 188000);
      expect(r.budget, 1050000);
      expect(r.costToDate, 188000);
      expect(r.received, 300000);
      expect(r.houses.map((h) => h.project.id), ['h1', 'h2']);
      // h2 cost 60,000 on a 50,000 budget.
      expect(r.overBudget.map((h) => h.project.id), ['h2']);

      expect([for (final s in r.bySite) (s.name, s.houses, s.spent.total)], [
        ('Green Meadows', 1, 128000.0),
        ('River Front', 1, 60000.0),
      ]);
      expect([for (final (m, split) in r.byMonth) (monthLabel(m), split.materials, split.labour, split.godown)], [
        ('Dec 2026', 100000.0, 15000.0, 8000.0),
        ('Nov 2026', 0.0, 5000.0, 0.0),
        ('Oct 2026', 60000.0, 0.0, 0.0),
      ]);
      // Godown cement and house cement are one material, however typed.
      expect([for (final m in r.materials) (m.name, m.quantity, m.amount)], [
        ('Steel', 10.0, 60000.0),
        ('Sand', 5.0, 60000.0),
        ('Cement', 120.0, 48000.0),
      ]);
    });

    test('the period narrows spending; budget and cost to date stay as of today', () {
      final r = ConstructionCostReport.build(
        houses,
        const ReportFilter(period: ReportPeriod.thisMonth, siteId: 's1'),
        _today,
      );
      expect(r.houses.map((h) => h.project.id), ['h1']);
      expect(r.spent.total, 40000 + 15000 + 8000);
      expect(r.costToDate, 128000);
      expect(r.budget, 1000000);
    });
  });

  group('PayablesReport', () {
    final lines = [
      SupplierLine(
        source: PurchaseSource.godown,
        parentId: 's1',
        itemId: 'g1',
        label: 'Cement',
        typedName: 'balaji cements',
        date: DateTime(2026, 12, 3),
        amountPaise: 5000000,
        unpaidPaise: 2000000,
      ),
      SupplierLine(
        source: PurchaseSource.house,
        parentId: 'b1',
        itemId: 'm1',
        label: 'Steel',
        typedName: 'Balaji',
        date: DateTime(2026, 10, 3),
        amountPaise: 3000000,
        unpaidPaise: 0,
      ),
    ];
    final balaji = SupplierAccount(
      supplier: const Supplier(id: 'sp1', name: 'Balaji Cements', aliases: ['balaji']),
      name: 'Balaji Cements',
      lines: lines,
    );
    final payees = [
      const Payee(kind: PayeeKind.worker, id: 'w1', name: 'Ramu', details: '', billed: 30000, paid: 20000, due: 10000),
      const Payee(kind: PayeeKind.worker, id: 'w2', name: 'Somu', details: '', billed: 9000, paid: 9000, due: 0),
      const Payee(kind: PayeeKind.contractor, id: 'c1', name: 'Crew', details: '', billed: 80000, paid: 30000, due: 50000),
      Payee(kind: PayeeKind.supplier, id: 'sp1', name: 'Balaji Cements', details: '', billed: 80000, paid: 60000, due: 20000, account: balaji),
    ];
    PaymentRecord paid(DateTime date, PayeeKind kind, String payee, double amount, [PaymentMethod method = PaymentMethod.cash]) =>
        PaymentRecord(date: date, kind: kind, payee: payee, paidFor: '', method: method, reference: '', amount: amount);
    final records = [
      paid(DateTime(2026, 12, 10), PayeeKind.worker, 'Ramu', 20000),
      paid(DateTime(2026, 12, 12), PayeeKind.supplier, 'BALAJI', 30000, PaymentMethod.upi),
      paid(DateTime(2026, 10, 5), PayeeKind.supplier, 'Balaji Cements', 30000, PaymentMethod.upi),
      paid(DateTime(2026, 11, 1), PayeeKind.contractor, 'Crew', 30000),
      paid(DateTime(2026, 11, 2), PayeeKind.worker, 'Somu', 9000),
    ];

    test('all time: dues today, payments by month and method, supplier purchases', () {
      final r = PayablesReport.build(payees, records, const ReportFilter(), _today);
      expect(r.due, 80000);
      expect(r.owed.map((p) => p.id), ['c1', 'sp1', 'w1']);
      expect([for (final k in r.byKind) (k.kind, k.owed, k.due)], [
        (PayeeKind.worker, 1, 10000.0),
        (PayeeKind.contractor, 1, 50000.0),
        (PayeeKind.supplier, 1, 20000.0),
      ]);
      expect(r.paid, 119000);
      expect([for (final (m, p) in r.byMonth) (monthLabel(m), p[PayeeKind.worker], p[PayeeKind.supplier])], [
        ('Dec 2026', 20000.0, 30000.0),
        ('Nov 2026', 9000.0, 0.0),
        ('Oct 2026', 0.0, 30000.0),
      ]);
      expect(r.byMethod, [(PaymentMethod.cash, 3, 59000.0), (PaymentMethod.upi, 2, 60000.0)]);

      // Both payments count for Balaji, whichever of its names they carry.
      expect([for (final s in r.suppliers) (s.name, s.bills, s.purchased, s.paidInPeriod, s.due)], [
        ('Balaji Cements', 2, 80000.0, 60000.0, 20000.0),
      ]);
    });

    test('this month: payments and purchases in December, dues as of today', () {
      final r = PayablesReport.build(payees, records, const ReportFilter(period: ReportPeriod.thisMonth), _today);
      expect(r.paid, 50000);
      expect(r.purchased, 50000);
      expect(r.suppliers.single.paidInPeriod, 30000);
      expect(r.due, 80000);
    });
  });

  test('Construction cost and payables reports are Admin-only, under Reports', () {
    for (final section in [DashboardSection.constructionCostReport, DashboardSection.payablesReport]) {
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
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
    await tester.pumpAndSettle();
  }

  testWidgets('Construction cost report shows sample houses and opens one', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      final sites = SiteController.test();
      final construction = ConstructionController(BookingController(sites));
      ConstructionProject? opened;
      await pump(
        tester,
        size,
        ConstructionCostReportSection(
          construction: construction,
          sites: sites,
          wide: size.width > 900,
          today: _today,
          onOpenProject: (p) => opened = p,
        ),
      );
      for (final key in ['cost-split', 'cost-houses', 'cost-sites', 'cost-months', 'cost-materials']) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      final project = construction.projects.first;
      final row = find.byKey(ValueKey('cost-house-${project.id}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(row) + const Offset(30, 10));
      expect(opened?.id, project.id);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Payables report matches the Payments page totals', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      final sites = SiteController.test();
      final construction = ConstructionController(BookingController(sites));
      var openedPayments = false;
      await pump(
        tester,
        size,
        PayablesReportSection(
          construction: construction,
          wide: size.width > 900,
          today: _today,
          onOpenPayments: () => openedPayments = true,
        ),
      );
      for (final key in ['payables-kinds', 'payables-owed', 'payables-suppliers', 'payables-months', 'payables-methods']) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      final report = PayablesReport.build(
        Payee.all(construction),
        PaymentRecord.all(construction),
        const ReportFilter(),
        _today,
      );
      expect(report.due, Payee.all(construction).fold(0.0, (sum, p) => sum + p.due));
      expect(report.due, greaterThan(0));
      expect(report.paid, PaymentRecord.all(construction).fold(0.0, (sum, r) => sum + r.amount));

      await tester.ensureVisible(find.byKey(const ValueKey('payables-open-payments')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payables-open-payments')));
      expect(openedPayments, isTrue);
      expect(tester.takeException(), isNull);
    }
  });
}
