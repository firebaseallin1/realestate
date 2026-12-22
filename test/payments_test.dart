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
import 'package:real_estate/models/supplier.dart';
import 'package:real_estate/screens/dashboard/dashboard_screen.dart';
import 'package:real_estate/screens/payments/payments_section.dart';

typedef _Setup = ({BookingController bookings, ConstructionController construction, UserController users});

_Setup _controllers() {
  final bookings = BookingController(SiteController.test());
  return (bookings: bookings, construction: ConstructionController(bookings), users: UserController.test());
}

Future<void> _pump(WidgetTester tester, Size size, String username, _Setup setup) async {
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
}

Future<void> _openMenu(WidgetTester tester, String name) async {
  final item = find.byKey(ValueKey('menu-$name'));
  if (item.evaluate().isEmpty) {
    final drawer = find.byKey(const ValueKey('open-menu'));
    if (drawer.evaluate().isNotEmpty) {
      await tester.tap(drawer);
      await tester.pumpAndSettle();
    }
  }
  if (item.evaluate().isEmpty) {
    final group = find.byKey(ValueKey('menu-group-${name == 'payments' ? 'transactions' : 'masters'}'));
    await tester.ensureVisible(group.last);
    await tester.pumpAndSettle();
    await tester.tap(group.last);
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

const desktop = Size(1440, 1000);
const phone = Size(390, 844);

SupplierAccount _account(ConstructionController c, String name) => c.supplierAccounts.firstWhere((a) => a.name == name);

void main() {
  group('Supplier dues', () {
    test('Payments naming a supplier go to their deliveries; the rest to the oldest', () {
      final keysOf = {
        'a': {'sri sai'},
        'b': {'ganesh'},
      };
      // Sri Sai ₹100, Ganesh ₹50, Sri Sai ₹30 on one item.
      final keys = ['sri sai', 'ganesh', 'sri sai'];
      final amounts = [10000, 5000, 3000];
      expect(SupplierLedger.unpaidLines(keys, amounts, [(6000, null)], keysOf), [4000, 5000, 3000]);
      expect(SupplierLedger.unpaidLines(keys, amounts, [(5000, 'b'), (11000, 'a')], keysOf), [0, 0, 2000]);
      // Ganesh paid on the item, then Sri Sai named for their ₹130 from Payments.
      expect(SupplierLedger.unpaidLines(keys, amounts, [(5000, null), (13000, 'a')], keysOf), [0, 0, 0]);
      // A supplier whose deliveries have since changed: what is left pays the oldest.
      expect(SupplierLedger.unpaidLines(keys, amounts, [(2000, 'gone')], keysOf), [8000, 5000, 3000]);
    });

    test('Deliveries are fitted to the total, the difference to the latest', () {
      expect(SupplierLedger.fitLines([10000, 5000], 18000), [10000, 8000]);
      expect(SupplierLedger.fitLines([10000, 5000], 12000), [10000, 2000]);
      expect(SupplierLedger.fitLines([10000, 5000], 8000), [8000, 0]);
    });

    test('Each supplier is owed their purchases and opening balance; unknown names are listed', () async {
      final c = _controllers().construction;
      // Seeded: Sri Sai's cement is paid, ₹25,000 opening; Vizag's steel ₹55,000 unpaid.
      expect(_account(c, 'Sri Sai Traders').due, 25000);
      expect(_account(c, 'Vizag Steels Dealer').due, 55000);
      final bricks = _account(c, 'Lakshmi Bricks');
      expect((bricks.supplier, bricks.billed, bricks.due), (null, 160000, 0));

      // Bought into the godown from Sri Sai, typed differently.
      final house = c.projects.single;
      final siteId = house.booking.siteId;
      await c.addGodownPurchase(
        siteId,
        MaterialEntry(id: 'x', date: DateTime(2026, 11, 1), name: 'Cement', quantity: 100, unit: 'bags', rate: 400, supplier: ' sri sai  TRADERS'),
      );
      expect(_account(c, 'Sri Sai Traders').due, 65000);

      Future<void> pay(String supplierId, double amount, [String id = 'pay']) => c.paySupplier(
        SupplierPayment(id: id, supplierId: supplierId, amount: amount, date: DateTime(2026, 11, 5), method: PaymentMethod.upi),
      );
      await expectLater(
        pay('sp1', 65001),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'More than the ₹65,000 due.')),
      );
      // The opening balance first, then the godown cement.
      await pay('sp1', 30000, 'p1');
      expect(c.supplierPayments.single.openingAmount, 25000);
      final godown = c.godownOf(siteId)!;
      expect(godown.payments.single.amount, 5000);
      expect(godown.payments.single.supplierPaymentId, 'p1');
      expect(_account(c, 'Sri Sai Traders').due, 35000);

      // Vizag's steel on the house.
      await pay('sp2', 55000, 'p2');
      expect(house.materialDue('m2'), 0);
      expect(house.payments.last.supplierId, 'sp2');
      await expectLater(
        pay('sp2', 1),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Nothing is due to Vizag Steels Dealer.')),
      );
    });

    test('Names stay with one supplier; a renamed one keeps the old name', () async {
      final c = _controllers().construction;
      await expectLater(
        c.addSupplier(const Supplier(id: 'n', name: 'vizag  steels dealer')),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'DUPLICATE_SUPPLIER')),
      );
      await c.addSupplier(const Supplier(id: 'n', name: 'Lakshmi Brick Works', aliases: ['Lakshmi Bricks']));
      expect(_account(c, 'Lakshmi Brick Works').billed, 160000);
      expect(c.supplierAccounts.where((a) => a.supplier == null), isEmpty);

      await c.updateSupplier(c.supplierById('sp2')!.copyWith(name: 'Vizag Steel Traders'));
      expect(c.supplierById('sp2')!.aliases, ['vizag steels dealer']);
      expect(_account(c, 'Vizag Steel Traders').due, 55000);

      await c.paySupplier(
        SupplierPayment(id: 'p', supplierId: 'sp1', amount: 10000, date: DateTime(2026, 11, 5), method: PaymentMethod.cash),
      );
      final sriSai = c.supplierById('sp1')!;
      await expectLater(
        c.updateSupplier(
          Supplier(id: 'sp1', name: sriSai.name, openingBalance: 5000),
        ),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BELOW_PAID')),
      );
    });
  });

  testWidgets('Site Manager pays a worker and a supplier from Payments, and sees the history', (tester) async {
    for (final size in [desktop, phone]) {
      final setup = _controllers();
      await _pump(tester, size, 'manager', setup);
      await _openMenu(tester, 'payments');
      expect(find.byType(PaymentsSection), findsOneWidget);

      // Workers, the contractor and Vizag are owed; Sri Sai's opening balance too.
      expect(find.byKey(const ValueKey('payee-worker-w2')), findsOneWidget);
      expect(find.byKey(const ValueKey('payee-contractor-c1')), findsOneWidget);
      expect(find.byKey(const ValueKey('payee-supplier-sp2')), findsOneWidget);
      // Lakshmi Bricks is paid up but not on the list yet.
      expect(find.byKey(const ValueKey('payee-add-name:lakshmi bricks')), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('payee-kind-worker')));
      expect(find.byKey(const ValueKey('payee-supplier-sp2')), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('payee-pay-worker-w2')));
      await _tap(tester, find.byKey(const ValueKey('labour-pay-submit')));
      expect(setup.construction.labour.due(LabourKind.worker, 'w2'), 0);
      expect(find.byKey(const ValueKey('payee-worker-w2')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('payee-kind-supplier')));
      await _tap(tester, find.byKey(const ValueKey('payee-pay-supplier-sp1')));
      expect(find.textContaining('opening balance first'), findsOneWidget);
      await _type(tester, 'supplier-pay-amount', '25001');
      await _tap(tester, find.byKey(const ValueKey('supplier-pay-submit')));
      expect(find.text('More than the ₹25,000 due.'), findsOneWidget);
      await _type(tester, 'supplier-pay-amount', '25000');
      await _type(tester, 'supplier-pay-reference', 'NEFT 42');
      await _tap(tester, find.byKey(const ValueKey('supplier-pay-submit')));
      expect(setup.construction.supplierPayments.single.paidBy, 'Ravi Kumar');
      expect(find.byKey(const ValueKey('payee-supplier-sp1')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('payments-view-history')));
      final history = find.byKey(const ValueKey('payments-history'));
      expect(find.descendant(of: history, matching: find.text('Sri Sai Traders')), findsWidgets);
      expect(find.descendant(of: history, matching: find.textContaining('Opening balance')), findsOneWidget);
      expect(find.descendant(of: history, matching: find.text('Venkatesh')), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('payee-kind-all')));
      expect(find.descendant(of: history, matching: find.text('Venkatesh')), findsOneWidget);
      // Paid on the house before: Vizag's steel.
      expect(find.descendant(of: history, matching: find.textContaining('TMT Steel')), findsOneWidget);
    }
  });

  testWidgets('Suppliers are kept under Masters; a name typed on purchases can be added', (tester) async {
    final setup = _controllers();
    await _pump(tester, desktop, 'manager', setup);
    await _openMenu(tester, 'suppliers');
    expect(find.byKey(const ValueKey('supplier-sp1')), findsOneWidget);
    expect(find.byKey(const ValueKey('suppliers-unlisted')), findsOneWidget);

    await _tap(tester, find.descendant(of: find.byKey(const ValueKey('unlisted-lakshmi bricks')), matching: find.text('Add')));
    await _type(tester, 'supplier-phone', '9000011111');
    await _type(tester, 'supplier-gstin', '123');
    await _tap(tester, find.byKey(const ValueKey('supplier-submit')));
    expect(find.text('A GSTIN has 15 letters and digits.'), findsOneWidget);
    await _type(tester, 'supplier-gstin', '');
    await _tap(tester, find.byKey(const ValueKey('supplier-submit')));
    expect(find.byKey(const ValueKey('suppliers-unlisted')), findsNothing);
    final added = setup.construction.suppliers.firstWhere((s) => s.name == 'Lakshmi Bricks');
    expect(added.phone, '9000011111');

    // Sales cannot see either page.
    final sales = _controllers();
    await _pump(tester, desktop, 'sales', sales);
    expect(find.byKey(const ValueKey('menu-payments')), findsNothing);
    expect(find.byKey(const ValueKey('menu-suppliers')), findsNothing);
  });
}
