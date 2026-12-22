import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate/core/api/api_client.dart';
import 'package:real_estate/core/controllers/booking_controller.dart';
import 'package:real_estate/core/controllers/construction_controller.dart';
import 'package:real_estate/core/controllers/site_controller.dart';
import 'package:real_estate/core/controllers/user_controller.dart';
import 'package:real_estate/models/booking.dart';
import 'package:real_estate/models/construction.dart';
import 'package:real_estate/models/godown.dart';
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

MaterialEntry _cement({double quantity = 100, double rate = 380}) => MaterialEntry(
  id: 'x',
  date: DateTime(2026, 11, 1),
  name: 'Cement (OPC 53)',
  quantity: quantity,
  unit: 'bags',
  rate: rate,
  supplier: 'Sri Sai Traders',
);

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

void main() {
  const phone = Size(360, 780);
  const desktop = Size(1440, 1000);

  group('Godown stock', () {
    test('Each site with a house has a godown; purchases merge at the latest rate', () async {
      final c = _controllers().construction;
      final godown = c.godownOf('s1')!;
      expect(godown.siteName, 'Kaira Green Meadows');
      expect(godown.items, isEmpty);

      await c.addGodownPurchase('s1', _cement(quantity: 100, rate: 380));
      await c.addGodownPurchase('s1', _cement(quantity: 50, rate: 400).copyWith(supplier: 'Balaji Cements'));
      final item = godown.items.single;
      expect(item.purchased, 150);
      expect(item.stock, 150);
      expect(item.rate, 400);
      expect(item.purchasedAmount, 38000 + 20000);
      expect(item.supplier, 'Balaji Cements');
      expect(item.history.length, 2);
    });

    test('Issues charge the house at the latest rate and never exceed stock', () async {
      final c = _controllers().construction;
      await c.addGodownPurchase('s1', _cement(quantity: 100, rate: 380));
      await c.addGodownPurchase('s1', _cement(quantity: 20, rate: 400));
      final godown = c.godownOf('s1')!;
      final itemId = godown.items.single.id;
      final house = c.projectById('b3')!;
      final dueBefore = house.totalDue;
      final costBefore = house.totalCost;

      await c.issueStock('s1', itemId: itemId, bookingId: 'b3', quantity: 30, date: DateTime(2026, 11, 3), issuedBy: 'Suresh');
      expect(godown.items.single.stock, 90);
      expect(house.issued.single.amount, 12000); // 30 bags at the latest ₹400
      expect(house.godownCost, 12000);
      expect(house.totalCost, costBefore + 12000);
      expect(house.totalDue, dueBefore); // Paid for at the godown, not by the house.

      await expectLater(
        c.issueStock('s1', itemId: itemId, bookingId: 'b3', quantity: 91, date: DateTime(2026, 11, 4)),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_ENOUGH_STOCK')),
      );
      expect(godown.items.single.stock, 90);
    });

    test('A house on another site uses its own godown', () async {
      final s = _controllers();
      s.bookings.approve('b2'); // On site s7.
      await s.construction.addGodownPurchase('s1', _cement());
      final itemId = s.construction.godownOf('s1')!.items.single.id;
      await expectLater(
        s.construction.issueStock('s1', itemId: itemId, bookingId: 'b2', quantity: 1, date: DateTime(2026, 11, 3)),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'OTHER_SITE')),
      );
      expect(s.construction.godowns.map((g) => g.siteId), containsAll(['s1', 's7']));
    });

    test('Suppliers are paid from the godown, up to what was bought', () async {
      final c = _controllers().construction;
      await c.addGodownPurchase('s1', _cement(quantity: 10, rate: 380));
      final godown = c.godownOf('s1')!;
      final itemId = godown.items.single.id;
      GodownPayment pay(double amount) =>
          GodownPayment(id: 'p', itemId: itemId, amount: amount, date: DateTime(2026, 11, 5), method: PaymentMethod.upi);

      await c.addGodownPayment('s1', pay(3000));
      expect(godown.dueFor(itemId), 800);
      await expectLater(
        c.addGodownPayment('s1', pay(801)),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'MORE_THAN_DUE')),
      );
      expect(godown.dueTotal, 800);
    });
  });

  testWidgets('Site Manager buys into the godown and issues to a house', (tester) async {
    for (final size in [desktop, phone]) {
      final s = await _pump(tester, size, 'manager', setup: _controllers());

      await _openMenu(tester, 'godownStock');
      expect(find.text('Kaira Green Meadows Godown'), findsWidgets);

      await _tap(tester, find.byKey(const ValueKey('godown-purchase')));
      await _type(tester, 'material-name', 'River Sand');
      await _type(tester, 'material-quantity', '10');
      await _tap(tester, find.byKey(const ValueKey('material-unit')));
      await tester.tap(find.text('loads').last);
      await tester.pumpAndSettle();
      await _type(tester, 'material-rate', '6500');
      await _tap(tester, find.byKey(const ValueKey('material-submit')));
      final godown = s.construction.godownOf('s1')!;
      expect(godown.items.single.stock, 10);
      await _clearSnackBar(tester);

      await _tap(tester, find.byKey(const ValueKey('godown-issue')));
      await _tap(tester, find.byKey(const ValueKey('issue-house')));
      await tester.tap(find.text('Plot 27').last);
      await tester.pumpAndSettle();
      await _type(tester, 'issue-quantity', '11');
      await _tap(tester, find.byKey(const ValueKey('issue-submit')));
      expect(find.text('Only 10 loads in stock.'), findsOneWidget);
      await _type(tester, 'issue-quantity', '4');
      await _tap(tester, find.byKey(const ValueKey('issue-submit')));

      expect(godown.items.single.stock, 6);
      final house = s.construction.projectById('b3')!;
      expect(house.issued.single.quantity, 4);
      expect(house.issued.single.amount, 26000);
      expect(house.issued.single.issuedBy, isNotEmpty);
      expect(find.byKey(ValueKey('issue-${house.issued.single.id}')), findsOneWidget);
      await _clearSnackBar(tester);
    }
  });

  testWidgets('Site Incharge takes stock for their house from its Materials tab', (tester) async {
    for (final size in [desktop, phone]) {
      final setup = _controllers();
      await setup.construction.addGodownPurchase('s1', _cement(quantity: 100, rate: 380));
      final s = await _pump(tester, size, 'incharge', setup: setup);

      await _openMenu(tester, 'materials');
      await _tap(tester, find.byKey(const ValueKey('project-b3')));
      await _tap(tester, find.byKey(const ValueKey('take-from-godown')));
      await _type(tester, 'issue-quantity', '25');
      await _tap(tester, find.byKey(const ValueKey('issue-submit')));

      final house = s.construction.projectById('b3')!;
      expect(house.issued.single.quantity, 25);
      expect(s.construction.godownOf('s1')!.items.single.stock, 75);
      expect(find.byKey(const ValueKey('from-godown')), findsOneWidget);
      await _clearSnackBar(tester);
    }
  });
}
