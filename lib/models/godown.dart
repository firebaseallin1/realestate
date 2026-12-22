import '../core/api/json.dart';
import 'booking.dart';
import 'construction.dart';
import 'site.dart';

/// GodownItem is one material held in a site's godown, e.g. Cement (OPC 53)
/// in bags. [purchased] is everything bought in; [stock] is what is left
/// after issues to houses. [rate] is the latest purchase rate, which issues
/// are charged at.
class GodownItem {
  final String id;
  final String name;
  final String unit;
  final double purchased;
  final double issued;
  final double rate;

  /// What every purchase cost together: what the suppliers are owed.
  final double purchasedAmount;

  /// The latest purchase's day and supplier.
  final DateTime date;
  final String supplier;

  /// Every purchase, oldest first.
  final List<MaterialReceipt> history;

  const GodownItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.purchased,
    required this.issued,
    required this.rate,
    required this.purchasedAmount,
    required this.date,
    this.supplier = '',
    this.history = const [],
  });

  factory GodownItem.fromJson(Map<String, dynamic> json) => GodownItem(
    id: json['id'] as String,
    name: json['name'] as String,
    unit: json['unit'] as String,
    purchased: (json['purchased'] as num).toDouble(),
    issued: (json['issued'] as num).toDouble(),
    rate: fromPaise(json['ratePaise'] as num),
    purchasedAmount: fromPaise(json['purchasedPaise'] as num),
    date: dayFromJson(json['date'] as String),
    supplier: json['supplier'] as String? ?? '',
    history: [
      for (final row in json['history'] as List<dynamic>? ?? const [])
        MaterialReceipt.fromJson(row as Map<String, dynamic>),
    ],
  );

  double get stock => _quantity(purchased - issued);

  /// What is in stock, at the latest rate.
  double get stockValue => (stock * toPaise(rate)).round() / 100;

  /// The same material, however it was typed.
  String get key => '${name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase()}|${unit.trim().toLowerCase()}';
}

/// StockIssue is stock sent from a godown to one house. The house carries
/// its cost, at the godown's latest purchase rate; the supplier is paid
/// from the godown, so nothing is due on the house.
class StockIssue {
  final String id;
  final String itemId;
  final String bookingId;
  final String plotNumber;
  final String customerName;
  final String name;
  final String unit;
  final double quantity;
  final double rate;
  final double amount;
  final DateTime date;
  final String note;
  final String issuedBy;

  const StockIssue({
    required this.id,
    required this.itemId,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.rate,
    required this.amount,
    required this.date,
    this.bookingId = '',
    this.plotNumber = '',
    this.customerName = '',
    this.note = '',
    this.issuedBy = '',
  });

  factory StockIssue.fromJson(Map<String, dynamic> json) => StockIssue(
    id: json['id'] as String,
    itemId: json['itemId'] as String,
    bookingId: json['bookingId'] as String? ?? '',
    plotNumber: json['plotNumber'] as String? ?? '',
    customerName: json['customerName'] as String? ?? '',
    name: json['name'] as String,
    unit: json['unit'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    rate: fromPaise(json['ratePaise'] as num),
    amount: fromPaise(json['amountPaise'] as num),
    date: dayFromJson(json['date'] as String),
    note: json['note'] as String? ?? '',
    issuedBy: json['issuedBy'] as String? ?? '',
  );
}

/// GodownPayment is money paid to a supplier for a godown item.
class GodownPayment {
  final String id;
  final String itemId;
  final double amount;
  final DateTime date;
  final PaymentMethod method;
  final String reference;

  /// Set when paid from Payments: the supplier it was paid to, and that payment.
  final String? supplierId;
  final String? supplierPaymentId;

  const GodownPayment({
    required this.id,
    required this.itemId,
    required this.amount,
    required this.date,
    required this.method,
    this.reference = '',
    this.supplierId,
    this.supplierPaymentId,
  });

  factory GodownPayment.fromJson(Map<String, dynamic> json) => GodownPayment(
    id: json['id'] as String,
    itemId: json['itemId'] as String,
    amount: fromPaise(json['amountPaise'] as num),
    date: dayFromJson(json['date'] as String),
    method: PaymentMethod.values.byName(json['method'] as String),
    reference: json['reference'] as String? ?? '',
    supplierId: json['supplierId'] as String?,
    supplierPaymentId: json['supplierPaymentId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'amountPaise': toPaise(amount),
    'date': dayToJson(date),
    'method': method.name,
    'reference': reference,
  };
}

/// Godown is a site's store of material bought in bulk (cement, sand,
/// steel) and issued to the houses on that site's plots. One per site.
class Godown {
  final String siteId;
  final String siteName;
  final List<GodownItem> items = [];
  final List<MaterialBill> bills = [];
  final List<GodownPayment> payments = [];
  final List<StockIssue> issues = [];

  Godown({required this.siteId, required this.siteName});

  factory Godown.fromJson(Map<String, dynamic> json) {
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) fromJson) => [
      for (final row in json[key] as List<dynamic>? ?? const []) fromJson(row as Map<String, dynamic>),
    ];

    return Godown(siteId: json['siteId'] as String, siteName: json['siteName'] as String)
      ..items.addAll(rows('items', GodownItem.fromJson))
      ..bills.addAll(rows('bills', MaterialBill.fromJson))
      ..payments.addAll(rows('payments', GodownPayment.fromJson))
      ..issues.addAll(rows('issues', StockIssue.fromJson));
  }

  /// Takes on the server's latest copy, staying the same object.
  void updateFrom(Godown latest) {
    void replace<T>(List<T> list, List<T> rows) {
      list
        ..clear()
        ..addAll(rows);
    }

    replace(items, latest.items);
    replace(bills, latest.bills);
    replace(payments, latest.payments);
    replace(issues, latest.issues);
  }

  GodownItem? itemById(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  MaterialBill? billById(String id) {
    for (final bill in bills) {
      if (bill.id == id) return bill;
    }
    return null;
  }

  double paidFor(String itemId) => payments.where((p) => p.itemId == itemId).fold(0, (sum, p) => sum + p.amount);

  double dueFor(String itemId) => _money((itemById(itemId)?.purchasedAmount ?? 0) - paidFor(itemId));

  double get stockValue => items.fold(0, (sum, i) => sum + i.stockValue);
  double get purchasedTotal => items.fold(0, (sum, i) => sum + i.purchasedAmount);
  double get paidTotal => payments.fold(0, (sum, p) => sum + p.amount);
  double get dueTotal => _money(purchasedTotal - paidTotal);
  double get issuedTotal => issues.fold(0, (sum, i) => sum + i.amount);

  /// A bill saved before that this looks like: the same file, or the same
  /// bill number from the same supplier.
  MaterialBill? earlierBill({SiteFile? file, String supplier = '', String billNumber = ''}) {
    String plain(String text) => text.trim().toLowerCase();
    final hash = file?.contentHash;
    for (final bill in bills) {
      if (hash != null && bill.file.contentHash == hash) return bill;
      if (plain(billNumber).isNotEmpty &&
          plain(bill.billNumber) == plain(billNumber) &&
          plain(bill.supplier) == plain(supplier)) {
        return bill;
      }
    }
    return null;
  }
}

double _quantity(double value) => (value * 1000).round() / 1000;
double _money(double amount) => (amount * 100).round() / 100;
