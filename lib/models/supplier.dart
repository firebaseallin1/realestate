import '../core/api/json.dart';
import 'booking.dart';
import 'construction.dart';
import 'godown.dart';

/// The same supplier, however it was typed: "Sri Sai  Traders" and
/// "sri sai traders".
String supplierKey(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Supplier is someone material is bought from. Purchases name a supplier as
/// typed; those whose name (or one of [aliases]) matches, ignoring case and
/// spaces, are theirs.
class Supplier {
  final String id;
  final String name;
  final String phone;
  final String gstin;

  /// What they supply, e.g. "Cement, steel".
  final String supplies;

  /// Owed to them from before purchases were kept in the app.
  final double openingBalance;

  /// Other names their purchases were typed with, as keys.
  final List<String> aliases;
  final bool active;

  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.gstin = '',
    this.supplies = '',
    this.openingBalance = 0,
    this.aliases = const [],
    this.active = true,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) => Supplier(
    id: json['id'] as String,
    name: json['name'] as String,
    phone: json['phone'] as String? ?? '',
    gstin: json['gstin'] as String? ?? '',
    supplies: json['supplies'] as String? ?? '',
    openingBalance: fromPaise(json['openingBalancePaise'] as num? ?? 0),
    aliases: [for (final a in json['aliases'] as List<dynamic>? ?? const []) a as String],
    active: json['active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'phone': phone,
    'gstin': gstin,
    'supplies': supplies,
    'openingBalancePaise': toPaise(openingBalance),
    'aliases': aliases,
    'active': active,
  };

  /// The names their purchases may be typed with.
  Set<String> get keys => {supplierKey(name), ...aliases};

  Supplier copyWith({String? name, List<String>? aliases}) => Supplier(
    id: id,
    name: name ?? this.name,
    phone: phone,
    gstin: gstin,
    supplies: supplies,
    openingBalance: openingBalance,
    aliases: aliases ?? this.aliases,
    active: active,
  );
}

/// SupplierPayment is money paid to a supplier from Payments. [openingAmount]
/// went to their opening balance; the rest was recorded on their unpaid
/// godown items and house materials, oldest first.
class SupplierPayment {
  final String id;
  final String supplierId;
  final double amount;
  final double openingAmount;
  final DateTime date;
  final PaymentMethod method;
  final String reference;
  final String paidBy;

  const SupplierPayment({
    required this.id,
    required this.supplierId,
    required this.amount,
    required this.date,
    required this.method,
    this.openingAmount = 0,
    this.reference = '',
    this.paidBy = '',
  });

  factory SupplierPayment.fromJson(Map<String, dynamic> json) => SupplierPayment(
    id: json['id'] as String,
    supplierId: json['supplierId'] as String,
    amount: fromPaise(json['amountPaise'] as num),
    openingAmount: fromPaise(json['openingPaise'] as num? ?? 0),
    date: dayFromJson(json['date'] as String),
    method: PaymentMethod.values.byName(json['method'] as String),
    reference: json['reference'] as String? ?? '',
    paidBy: json['paidBy'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'amountPaise': toPaise(amount),
    'date': dayToJson(date),
    'method': method.name,
    'reference': reference,
  };
}

/// Where a purchase owed to a supplier is kept.
enum PurchaseSource { godown, house }

/// SupplierLine is one delivery on a godown item or house material: what it
/// cost and what is still unpaid on it.
class SupplierLine {
  final PurchaseSource source;

  /// The godown's site, or the house's booking.
  final String parentId;
  final String itemId;

  /// e.g. "Cement · Green Meadows godown" or "Steel · Plot 4".
  final String label;
  final String typedName;
  final DateTime date;
  final int amountPaise;
  final int unpaidPaise;

  const SupplierLine({
    required this.source,
    required this.parentId,
    required this.itemId,
    required this.label,
    required this.typedName,
    required this.date,
    required this.amountPaise,
    required this.unpaidPaise,
  });

  String get key => supplierKey(typedName);
}

/// SupplierAccount is everything bought from one supplier and what is still
/// due to them. [supplier] is null for a name typed on purchases that is not
/// on the Suppliers list yet.
class SupplierAccount {
  final Supplier? supplier;
  final String name;
  final List<SupplierLine> lines;
  final double openingBalance;
  final double openingPaid;

  const SupplierAccount({
    required this.supplier,
    required this.name,
    required this.lines,
    this.openingBalance = 0,
    this.openingPaid = 0,
  });

  String get key => supplier?.id ?? 'name:${supplierKey(name)}';

  double get billed => _rupees(toPaise(openingBalance) + lines.fold<int>(0, (sum, l) => sum + l.amountPaise));
  double get due =>
      _rupees(toPaise(openingBalance) - toPaise(openingPaid) + lines.fold<int>(0, (sum, l) => sum + l.unpaidPaise));
  double get paid => _rupees(toPaise(billed) - toPaise(due));
  double get openingDue => _rupees(toPaise(openingBalance) - toPaise(openingPaid));

  /// What the payment goes to, in order: each item's unpaid amount for this
  /// supplier, oldest delivery first.
  List<({PurchaseSource source, String parentId, String itemId, int duePaise})> get payOrder {
    final byItem = <String, ({PurchaseSource source, String parentId, String itemId, int duePaise, DateTime first})>{};
    for (final line in lines.where((l) => l.unpaidPaise > 0)) {
      final id = '${line.source.name}:${line.itemId}';
      final held = byItem[id];
      byItem[id] = (
        source: line.source,
        parentId: line.parentId,
        itemId: line.itemId,
        duePaise: (held?.duePaise ?? 0) + line.unpaidPaise,
        first: held == null || line.date.isBefore(held.first) ? line.date : held.first,
      );
    }
    final items = byItem.values.toList()..sort((a, b) => a.first.compareTo(b.first));
    return [for (final i in items) (source: i.source, parentId: i.parentId, itemId: i.itemId, duePaise: i.duePaise)];
  }

  static double _rupees(int paise) => fromPaise(paise);
}

/// SupplierLedger works out what each supplier is owed, as the server does.
/// Every godown item and house material is split into its deliveries, each
/// from the supplier typed on it. Payments made from Payments name a
/// supplier and go to that supplier's deliveries first; the rest (paid on
/// the item itself) go to the oldest delivery first.
class SupplierLedger {
  SupplierLedger._();

  static List<SupplierAccount> build({
    required List<Supplier> suppliers,
    required List<SupplierPayment> payments,
    required List<Godown> godowns,
    required List<ConstructionProject> projects,
  }) {
    final keysOf = {for (final s in suppliers) s.id: s.keys};
    final lines = <SupplierLine>[];

    for (final godown in godowns) {
      for (final item in godown.items) {
        final receipts = item.history.isNotEmpty
            ? item.history
            : [MaterialReceipt(id: item.id, date: item.date, quantity: item.purchased, rate: item.rate, supplier: item.supplier, addedAt: item.date)];
        lines.addAll(
          _lines(
            receipts,
            toPaise(item.purchasedAmount),
            [for (final p in godown.payments.where((p) => p.itemId == item.id)) (toPaise(p.amount), p.supplierId)],
            keysOf,
            source: PurchaseSource.godown,
            parentId: godown.siteId,
            itemId: item.id,
            label: '${item.name} · ${godown.siteName} godown',
          ),
        );
      }
    }
    for (final project in projects) {
      for (final material in project.materials) {
        lines.addAll(
          _lines(
            material.receipts,
            toPaise(material.amount),
            [
              for (final p in project.payments.where((p) => p.kind == ExpenseKind.material && p.targetId == material.id))
                (toPaise(p.amount), p.supplierId),
            ],
            keysOf,
            source: PurchaseSource.house,
            parentId: project.id,
            itemId: material.id,
            label: '${material.name} · Plot ${project.booking.plotNumber}, ${project.booking.siteName}',
          ),
        );
      }
    }

    final accounts = <SupplierAccount>[];
    final claimed = <String>{};
    for (final supplier in suppliers) {
      final keys = supplier.keys;
      claimed.addAll(keys);
      accounts.add(
        SupplierAccount(
          supplier: supplier,
          name: supplier.name,
          lines: lines.where((l) => keys.contains(l.key)).toList(),
          openingBalance: supplier.openingBalance,
          openingPaid: payments.where((p) => p.supplierId == supplier.id).fold(0.0, (sum, p) => sum + p.openingAmount),
        ),
      );
    }
    // Names typed on purchases that are not on the list, first spelling kept.
    final unlisted = <String, List<SupplierLine>>{};
    for (final line in lines) {
      if (line.key.isEmpty || claimed.contains(line.key)) continue;
      unlisted.putIfAbsent(line.key, () => []).add(line);
    }
    for (final group in unlisted.values) {
      accounts.add(SupplierAccount(supplier: null, name: group.first.typedName.trim(), lines: group));
    }
    return accounts;
  }

  static List<SupplierLine> _lines(
    List<MaterialReceipt> receipts,
    int totalPaise,
    List<(int, String?)> paid,
    Map<String, Set<String>> keysOf, {
    required PurchaseSource source,
    required String parentId,
    required String itemId,
    required String label,
  }) {
    final amounts = fitLines([for (final r in receipts) toPaise(r.amount)], totalPaise);
    final unpaid = unpaidLines([for (final r in receipts) supplierKey(r.supplier)], amounts, paid, keysOf);
    return [
      for (var i = 0; i < receipts.length; i++)
        SupplierLine(
          source: source,
          parentId: parentId,
          itemId: itemId,
          label: label,
          typedName: receipts[i].supplier,
          date: receipts[i].date,
          amountPaise: amounts[i],
          unpaidPaise: unpaid[i],
        ),
    ];
  }

  /// Amounts that add up to [totalPaise]: a house material's total is its
  /// quantity at the latest rate, so the deliveries may not add up to it.
  /// The difference goes to the latest; deliveries past the total get nothing.
  static List<int> fitLines(List<int> amounts, int totalPaise) {
    var left = totalPaise;
    final fitted = [
      for (final amount in amounts)
        () {
          final take = amount.clamp(0, left < 0 ? 0 : left);
          left -= take;
          return take;
        }(),
    ];
    if (left > 0 && fitted.isNotEmpty) fitted[fitted.length - 1] += left;
    return fitted;
  }

  /// What is unpaid on each delivery. Payments naming a supplier go to that
  /// supplier's deliveries first; the rest go to the oldest first.
  static List<int> unpaidLines(
    List<String> keys,
    List<int> amounts,
    List<(int, String?)> payments,
    Map<String, Set<String>> keysOf,
  ) {
    final unpaid = [...amounts];
    var pool = 0;
    final bySupplier = <String, int>{};
    for (final (amount, supplierId) in payments) {
      if (supplierId == null) {
        pool += amount;
      } else {
        bySupplier[supplierId] = (bySupplier[supplierId] ?? 0) + amount;
      }
    }
    for (final MapEntry(key: supplierId, value: amount) in bySupplier.entries) {
      final theirs = keysOf[supplierId] ?? const <String>{};
      var left = amount;
      for (var i = 0; i < unpaid.length && left > 0; i++) {
        if (!theirs.contains(keys[i])) continue;
        final take = left < unpaid[i] ? left : unpaid[i];
        unpaid[i] -= take;
        left -= take;
      }
      pool += left;
    }
    for (var i = 0; i < unpaid.length && pool > 0; i++) {
      final take = pool < unpaid[i] ? pool : unpaid[i];
      unpaid[i] -= take;
      pool -= take;
    }
    return unpaid;
  }
}
