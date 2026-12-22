import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate/core/api/api_client.dart';
import 'package:real_estate/core/controllers/booking_controller.dart';
import 'package:real_estate/core/controllers/construction_controller.dart';
import 'package:real_estate/core/controllers/site_controller.dart';
import 'package:real_estate/core/controllers/user_controller.dart';
import 'package:real_estate/models/booking.dart';
import 'package:real_estate/models/construction.dart';
import 'package:real_estate/models/labour.dart';
import 'package:real_estate/screens/dashboard/dashboard_screen.dart';

class _Setup {
  final BookingController bookings;
  final ConstructionController construction;
  final UserController users;

  _Setup(this.bookings, this.construction, this.users);
}

_Setup _controllers() {
  final bookings = BookingController(SiteController.test());
  return _Setup(bookings, ConstructionController(bookings), UserController.test());
}

Future<_Setup> _pump(WidgetTester tester, Size size, String username, {required _Setup setup}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      onGenerateRoute: (settings) => MaterialPageRoute(
        settings: RouteSettings(arguments: setup.users.findByUsername(username)),
        builder: (_) => DashboardScreen(
          userController: setup.users,
          bookingController: setup.bookings,
          constructionController: setup.construction,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return setup;
}

Future<void> _openMenu(WidgetTester tester, String name) async {
  final item = find.byKey(ValueKey('menu-$name'));
  if (item.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(item.last);
  await tester.pumpAndSettle();
  await tester.tap(item.last);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(find.descendant(of: field, matching: find.byType(TextFormField)), text);
  await tester.pump();
}

Future<void> _clearSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Crew _crew({int members = 6, double amount = 4800}) =>
    Crew(contractorId: 'c1', name: 'Sri Ganesh Centering', members: members, amount: amount);

Matcher _fails(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  const phone = Size(360, 780);
  const desktop = Size(1440, 1000);

  group('Labour books', () {
    test('A sheet is shared equally by its houses, the odd paisa to the first', () {
      AttendanceSheet sheet(int houses, double amount) => AttendanceSheet(
        id: 'x',
        siteId: 's1',
        siteName: 'Site',
        date: DateTime(2026, 11, 2),
        houses: [for (var i = 0; i < houses; i++) SheetHouse(bookingId: 'h$i', plotNumber: '$i')],
        workers: const [],
        crews: [Crew(contractorId: 'c', name: 'C', members: 1, amount: amount)],
      );
      final three = sheet(3, 100.01);
      expect([for (final h in three.houses) three.shareOf(h.bookingId)], [33.34, 33.34, 33.33]);
      expect(sheet(1, 900).shareOf('h0'), 900);
      expect(three.shareOf('elsewhere'), 0);
    });

    test('Marking attendance charges the house; a worker is on one sheet a day', () async {
      final c = _controllers().construction;
      final house = c.projectById('b3')!;
      final before = house.labourCost;

      await c.saveAttendance(
        null,
        siteId: 's1',
        date: DateTime(2026, 11, 2),
        bookingIds: const ['b3'],
        workerIds: const ['w1', 'w4'],
        crews: [_crew()],
        markedBy: 'Suresh',
      );
      expect(house.labourCost, before + 900 + 800 + 4800);
      final sheet = c.labour.attendance.last;
      expect(sheet.headcount, 8);
      expect(sheet.markedBy, 'Suresh');
      expect(c.labour.earned(LabourKind.contractor, 'c1'), 4800 * 2);

      await expectLater(
        c.saveAttendance(null, siteId: 's1', date: DateTime(2026, 11, 2), bookingIds: const ['b3'], workerIds: const ['w1'], crews: const []),
        _fails('WORKER_BUSY'),
      );
      await expectLater(
        c.saveAttendance(null, siteId: 's1', date: DateTime(2026, 11, 3), bookingIds: const ['b3'], workerIds: const [], crews: const []),
        _fails('VALIDATION_FAILED'),
      );
      await expectLater(
        c.saveAttendance(null, siteId: 's1', date: DateTime(2026, 11, 3), bookingIds: const [], workerIds: const ['w1'], crews: const []),
        _fails('VALIDATION_FAILED'),
      );
    });

    test('Houses must be on the site; left workers cannot be marked', () async {
      final s = _controllers();
      s.bookings.approve('b2'); // On site s7.
      final c = s.construction;
      await expectLater(
        c.saveAttendance(null, siteId: 's1', date: DateTime(2026, 11, 3), bookingIds: const ['b3', 'b2'], workerIds: const ['w1'], crews: const []),
        _fails('OTHER_SITE'),
      );
      final raju = c.labour.workerById('w1')!;
      await c.updateLabourWorker(
        LabourWorker(id: raju.id, name: raju.name, trade: raju.trade, dailyWage: raju.dailyWage, active: false),
      );
      await expectLater(
        c.saveAttendance(null, siteId: 's1', date: DateTime(2026, 11, 3), bookingIds: const ['b3'], workerIds: const ['w1'], crews: const []),
        _fails('UNKNOWN_WORKER'),
      );
      expect(c.labourSites(s.users.findByUsername('incharge')!).map((site) => site.id), ['s1']);
    });

    test('A new day amount counts from the next day; days marked keep theirs', () async {
      final c = _controllers().construction;
      final raju = c.labour.workerById('w1')!;
      await c.updateLabourWorker(LabourWorker(id: raju.id, name: raju.name, trade: raju.trade, dailyWage: 1000));
      expect(c.labour.earned(LabourKind.worker, 'w1'), 2700); // 3 days still at ₹900

      // Changing a sheet keeps Raju's ₹900 on it.
      final sheet = c.labour.sheetById('a3')!;
      await c.saveAttendance('a3', siteId: 's1', date: sheet.date, bookingIds: const ['b3'], workerIds: const ['w1', 'w3', 'w4'], crews: const []);
      expect(c.labour.sheetById('a3')!.workers.firstWhere((w) => w.workerId == 'w1').wage, 900);
      expect(c.labour.sheetById('a3')!.total, 900 + 600 + 800);
      expect(c.projectById('b3')!.labour.where((l) => l.attendanceId == 'a3').single.share, 2300);
    });

    test('Wages are paid up to what was earned; sheets cannot go below what is paid', () async {
      final c = _controllers().construction;
      LabourPayment pay(LabourKind kind, String id, double amount) =>
          LabourPayment(id: 'p', kind: kind, targetId: id, amount: amount, date: DateTime(2026, 11, 5), method: PaymentMethod.cash);

      // Raju earned 2,700 and was paid 1,800.
      await expectLater(c.addLabourPayment(pay(LabourKind.worker, 'w1', 901)), _fails('MORE_THAN_DUE'));
      await c.addLabourPayment(pay(LabourKind.worker, 'w1', 900));
      expect(c.labour.due(LabourKind.worker, 'w1'), 0);
      await c.addLabourPayment(pay(LabourKind.contractor, 'c1', 4800));
      expect(c.labour.dueTotal, c.labour.earnedTotal - c.labour.paidTotal);

      // Removing a day Raju was paid for would leave him overpaid.
      await expectLater(c.deleteAttendance('a3'), _fails('BELOW_PAID'));
      expect(c.labour.sheetById('a3'), isNotNull);
      final crewDay = c.labour.sheetById('a2')!;
      await expectLater(
        c.saveAttendance('a2', siteId: 's1', date: crewDay.date, bookingIds: const ['b3'], workerIds: const ['w1', 'w2', 'w3', 'w4'], crews: const []),
        _fails('BELOW_PAID'),
      );
      expect(c.labour.sheetById('a2')!.crews, isNotEmpty);
    });
  });

  testWidgets('Site Manager adds a worker and a contractor, and pays wages', (tester) async {
    for (final size in [desktop, phone]) {
      final s = await _pump(tester, size, 'manager', setup: _controllers());
      await _openMenu(tester, 'labourBooks');
      expect(find.byKey(const ValueKey('labour-workers')), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('add-worker')));
      await _tap(tester, find.byKey(const ValueKey('worker-submit')));
      expect(find.text('Please enter a name.'), findsOneWidget);
      await _type(tester, 'worker-name', 'Ramesh');
      await _tap(tester, find.byKey(const ValueKey('worker-trade')));
      await tester.tap(find.text('Carpenter').last);
      await tester.pumpAndSettle();
      await _type(tester, 'worker-wage', '850');
      await _tap(tester, find.byKey(const ValueKey('worker-submit')));
      final ramesh = s.construction.labour.workers.firstWhere((w) => w.name == 'Ramesh');
      expect(ramesh.dailyWage, 850);
      expect(ramesh.trade, WorkerTrade.carpenter);
      await _clearSnackBar(tester);

      await _tap(tester, find.byKey(const ValueKey('add-contractor')));
      await _type(tester, 'contractor-name', 'Balaji Painters');
      await _type(tester, 'contractor-work', 'Painting');
      await _tap(tester, find.byKey(const ValueKey('contractor-submit')));
      expect(s.construction.labour.contractors.map((c) => c.name), contains('Balaji Painters'));
      await _clearSnackBar(tester);

      // Raju is due ₹900.
      await _tap(tester, find.byKey(const ValueKey('worker-pay-w1')));
      await _type(tester, 'labour-pay-amount', '901');
      await _tap(tester, find.byKey(const ValueKey('labour-pay-submit')));
      expect(find.text('More than the ₹900 due.'), findsOneWidget);
      await _type(tester, 'labour-pay-amount', '900');
      await _tap(tester, find.byKey(const ValueKey('labour-pay-submit')));
      expect(s.construction.labour.due(LabourKind.worker, 'w1'), 0);
      await _clearSnackBar(tester);
    }
  });

  testWidgets('Site Incharge marks workers and a contractor crew for their site', (tester) async {
    for (final size in [desktop, phone]) {
      final s = await _pump(tester, size, 'incharge', setup: _controllers());
      await _openMenu(tester, 'labor');
      expect(find.byKey(const ValueKey('attendance-a2')), findsOneWidget);
      final house = s.construction.projectById('b3')!;
      final before = house.labourCost;

      await _tap(tester, find.byKey(const ValueKey('mark-attendance')));
      await _tap(tester, find.byKey(const ValueKey('attendance-submit')));
      expect(find.text('Mark at least one worker or contractor present.'), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('attendance-worker-w1')));
      await _tap(tester, find.byKey(const ValueKey('attendance-worker-w3')));
      await _tap(tester, find.byKey(const ValueKey('attendance-add-crew')));
      await _tap(tester, find.byKey(const ValueKey('attendance-crew-contractor-0')));
      await tester.tap(find.text('Sri Ganesh Centering').last);
      await tester.pumpAndSettle();
      await _type(tester, 'attendance-crew-members-0', '5');
      await _type(tester, 'attendance-crew-amount-0', '4000');
      expect(find.text('₹5,500'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('attendance-submit')));

      final sheet = s.construction.labour.attendance.last;
      expect(sheet.workers.map((w) => w.name), ['Lakshmi', 'Raju']);
      expect(sheet.crews.single.members, 5);
      expect(sheet.total, 5500);
      expect(house.labourCost, before + 5500);
      expect(find.byKey(ValueKey('attendance-${sheet.id}')), findsOneWidget);
      await _clearSnackBar(tester);

      // Raju is now busy today.
      await _tap(tester, find.byKey(const ValueKey('mark-attendance')));
      final chip = tester.widget<FilterChip>(find.byKey(const ValueKey('attendance-worker-w1')));
      expect(chip.onSelected, isNull);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }
  });
}
