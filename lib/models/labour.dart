import 'package:flutter/material.dart';

import '../core/api/json.dart';
import 'booking.dart';
import 'construction.dart';

/// An in-house worker on the company's books, paid a day amount for each
/// day marked present.
class LabourWorker {
  final String id;
  final String name;
  final WorkerTrade trade;
  final double dailyWage;
  final String phone;

  /// Inactive workers stay on the books but cannot be marked present.
  final bool active;

  const LabourWorker({
    required this.id,
    required this.name,
    required this.trade,
    required this.dailyWage,
    this.phone = '',
    this.active = true,
  });

  factory LabourWorker.fromJson(Map<String, dynamic> json) => LabourWorker(
    id: json['id'] as String,
    name: json['name'] as String,
    trade: WorkerTrade.values.byName(json['trade'] as String),
    dailyWage: fromPaise(json['dailyWagePaise'] as num),
    phone: json['phone'] as String? ?? '',
    active: json['active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'trade': trade.name,
    'dailyWagePaise': toPaise(dailyWage),
    'phone': phone,
    'active': active,
  };
}

/// A labour contractor, who brings a crew and is paid by the day.
class Contractor {
  final String id;
  final String name;
  final String phone;

  /// What the crew does, e.g. "Centering".
  final String work;
  final bool active;

  const Contractor({required this.id, required this.name, this.phone = '', this.work = '', this.active = true});

  factory Contractor.fromJson(Map<String, dynamic> json) => Contractor(
    id: json['id'] as String,
    name: json['name'] as String,
    phone: json['phone'] as String? ?? '',
    work: json['work'] as String? ?? '',
    active: json['active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone, 'work': work, 'active': active};
}

/// A worker present on a sheet, at the day amount they had that day.
class PresentWorker {
  final String workerId;
  final String name;
  final WorkerTrade trade;
  final double wage;

  const PresentWorker({required this.workerId, required this.name, required this.trade, required this.wage});

  factory PresentWorker.fromJson(Map<String, dynamic> json) => PresentWorker(
    workerId: json['workerId'] as String,
    name: json['name'] as String,
    trade: WorkerTrade.values.byName(json['trade'] as String),
    wage: fromPaise(json['wagePaise'] as num),
  );
}

/// A contractor's crew for the day: how many came and what the day costs.
class Crew {
  final String contractorId;
  final String name;
  final int members;
  final double amount;

  const Crew({required this.contractorId, required this.name, required this.members, required this.amount});

  factory Crew.fromJson(Map<String, dynamic> json) => Crew(
    contractorId: json['contractorId'] as String,
    name: json['name'] as String,
    members: json['members'] as int,
    amount: fromPaise(json['amountPaise'] as num),
  );

  Map<String, dynamic> toJson() => {'contractorId': contractorId, 'members': members, 'amountPaise': toPaise(amount)};
}

/// A house an attendance sheet names.
class SheetHouse {
  final String bookingId;
  final String plotNumber;
  final String customerName;

  const SheetHouse({required this.bookingId, required this.plotNumber, this.customerName = ''});

  factory SheetHouse.fromJson(Map<String, dynamic> json) => SheetHouse(
    bookingId: json['bookingId'] as String,
    plotNumber: json['plotNumber'] as String? ?? '',
    customerName: json['customerName'] as String? ?? '',
  );

  String get label => customerName.isEmpty ? 'Plot $plotNumber' : 'Plot $plotNumber · $customerName';
}

/// One attendance sheet: who worked on a site on a day and the houses they
/// worked on, which share its cost equally. A worker is on one sheet a day.
class AttendanceSheet {
  final String id;
  final String siteId;
  final String siteName;
  final DateTime date;
  final List<SheetHouse> houses;
  final List<PresentWorker> workers;
  final List<Crew> crews;
  final String note;
  final String markedBy;

  const AttendanceSheet({
    required this.id,
    required this.siteId,
    required this.siteName,
    required this.date,
    required this.houses,
    required this.workers,
    required this.crews,
    this.note = '',
    this.markedBy = '',
  });

  factory AttendanceSheet.fromJson(Map<String, dynamic> json) => AttendanceSheet(
    id: json['id'] as String,
    siteId: json['siteId'] as String,
    siteName: json['siteName'] as String? ?? '',
    date: dayFromJson(json['date'] as String),
    houses: [for (final h in json['houses'] as List<dynamic>) SheetHouse.fromJson(h as Map<String, dynamic>)],
    workers: [for (final w in json['workers'] as List<dynamic>) PresentWorker.fromJson(w as Map<String, dynamic>)],
    crews: [for (final c in json['crews'] as List<dynamic>) Crew.fromJson(c as Map<String, dynamic>)],
    note: json['note'] as String? ?? '',
    markedBy: json['markedBy'] as String? ?? '',
  );

  double get workersTotal => workers.fold(0, (sum, w) => sum + w.wage);
  double get crewsTotal => crews.fold(0, (sum, c) => sum + c.amount);
  double get total => _rupees(toPaise(workersTotal) + toPaise(crewsTotal));

  /// Workers plus every crew member.
  int get headcount => workers.length + crews.fold<int>(0, (sum, c) => sum + c.members);

  /// [bookingId]'s share, as the server splits it: equal parts, the odd
  /// paise to the first houses.
  double shareOf(String bookingId) => shareFor(toPaise(workersTotal) + toPaise(crewsTotal), houses.length,
      houses.indexWhere((h) => h.bookingId == bookingId));

  static double shareFor(int totalPaise, int count, int index) {
    if (index < 0 || count == 0) return 0;
    final base = totalPaise ~/ count;
    return _rupees(base + (index < totalPaise - base * count ? 1 : 0));
  }

  static double _rupees(int paise) => paise / 100;
}

/// Who a labour payment pays.
enum LabourKind {
  worker('Worker Wages', Icons.engineering_outlined),
  contractor('Contractor Payment', Icons.groups_2_outlined);

  const LabourKind(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Wages paid to a worker, or a contractor paid for their crews.
class LabourPayment {
  final String id;
  final LabourKind kind;
  final String targetId;
  final double amount;
  final DateTime date;
  final PaymentMethod method;
  final String reference;

  const LabourPayment({
    required this.id,
    required this.kind,
    required this.targetId,
    required this.amount,
    required this.date,
    required this.method,
    this.reference = '',
  });

  factory LabourPayment.fromJson(Map<String, dynamic> json) => LabourPayment(
    id: json['id'] as String,
    kind: LabourKind.values.byName(json['kind'] as String),
    targetId: json['targetId'] as String,
    amount: fromPaise(json['amountPaise'] as num),
    date: dayFromJson(json['date'] as String),
    method: PaymentMethod.values.byName(json['method'] as String),
    reference: json['reference'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'targetId': targetId,
    'amountPaise': toPaise(amount),
    'date': dayToJson(date),
    'method': method.name,
    'reference': reference,
  };
}

/// The labour books: workers and contractors, the attendance marked for
/// them, and what they were paid. A Site Incharge gets the people and the
/// sheets of their sites, without payments.
class LabourBooks {
  final List<LabourWorker> workers;
  final List<Contractor> contractors;
  final List<AttendanceSheet> attendance;
  final List<LabourPayment> payments;

  LabourBooks({List<LabourWorker>? workers, List<Contractor>? contractors, List<AttendanceSheet>? attendance, List<LabourPayment>? payments})
    : workers = workers ?? [],
      contractors = contractors ?? [],
      attendance = attendance ?? [],
      payments = payments ?? [];

  factory LabourBooks.fromJson(Map<String, dynamic> json) {
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) fromJson) => [
      for (final row in json[key] as List<dynamic>? ?? const []) fromJson(row as Map<String, dynamic>),
    ];
    return LabourBooks(
      workers: rows('workers', LabourWorker.fromJson),
      contractors: rows('contractors', Contractor.fromJson),
      attendance: rows('attendance', AttendanceSheet.fromJson),
      payments: rows('payments', LabourPayment.fromJson),
    );
  }

  /// Takes on the server's latest copy, staying the same object.
  void updateFrom(LabourBooks latest) {
    void replace<T>(List<T> list, List<T> rows) {
      list
        ..clear()
        ..addAll(rows);
    }

    replace(workers, latest.workers);
    replace(contractors, latest.contractors);
    replace(attendance, latest.attendance);
    replace(payments, latest.payments);
  }

  void clear() => updateFrom(LabourBooks());

  LabourWorker? workerById(String id) => workers.where((w) => w.id == id).firstOrNull;
  Contractor? contractorById(String id) => contractors.where((c) => c.id == id).firstOrNull;
  AttendanceSheet? sheetById(String id) => attendance.where((s) => s.id == id).firstOrNull;

  /// [siteId]'s sheets, latest first.
  List<AttendanceSheet> sheetsOf(String siteId) =>
      attendance.where((s) => s.siteId == siteId).toList()..sort((a, b) => b.date.compareTo(a.date));

  /// Days [workerId] was marked present.
  int daysWorked(String workerId) => attendance.where((s) => s.workers.any((w) => w.workerId == workerId)).length;

  /// Days a contractor's crew came, and their members over those days.
  int crewDays(String contractorId) => attendance.where((s) => s.crews.any((c) => c.contractorId == contractorId)).length;
  int memberDays(String contractorId) => attendance.fold(
    0,
    (sum, s) => sum + s.crews.where((c) => c.contractorId == contractorId).fold<int>(0, (a, c) => a + c.members),
  );

  /// What attendance earned [id]: a worker's day amounts, or a contractor's crews.
  double earned(LabourKind kind, String id) => _round(
    attendance.fold(
      0,
      (sum, s) =>
          sum +
          (kind == LabourKind.worker
              ? s.workers.where((w) => w.workerId == id).fold<double>(0, (a, w) => a + w.wage)
              : s.crews.where((c) => c.contractorId == id).fold<double>(0, (a, c) => a + c.amount)),
    ),
  );

  double paid(String id) => _round(payments.where((p) => p.targetId == id).fold(0, (sum, p) => sum + p.amount));

  double due(LabourKind kind, String id) => _round(earned(kind, id) - paid(id));

  double get earnedTotal => _round(attendance.fold(0, (sum, s) => sum + s.total));
  double get paidTotal => _round(payments.fold(0, (sum, p) => sum + p.amount));
  double get dueTotal => _round(earnedTotal - paidTotal);

  /// The sheet that already has [workerId] on [date], other than [exceptSheetId].
  AttendanceSheet? sheetWith(String workerId, DateTime date, {String? exceptSheetId}) => attendance
      .where((s) => s.id != exceptSheetId && _sameDay(s.date, date) && s.workers.any((w) => w.workerId == workerId))
      .firstOrNull;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  static double _round(double rupees) => (rupees * 100).round() / 100;
}

/// A house's share of one attendance sheet. Wages are paid from the labour
/// books, so nothing on it is due on the house.
class LabourShare {
  final String attendanceId;
  final DateTime date;
  final List<String> workers;
  final List<({String name, int members})> crews;

  /// How many houses shared the sheet, and its whole cost.
  final int houses;
  final double total;
  final double share;

  const LabourShare({
    required this.attendanceId,
    required this.date,
    required this.workers,
    required this.crews,
    required this.houses,
    required this.total,
    required this.share,
  });

  factory LabourShare.fromJson(Map<String, dynamic> json) => LabourShare(
    attendanceId: json['attendanceId'] as String,
    date: dayFromJson(json['date'] as String),
    workers: List<String>.from(json['workers'] as List<dynamic>),
    crews: [
      for (final c in json['crews'] as List<dynamic>)
        (name: (c as Map<String, dynamic>)['name'] as String, members: c['members'] as int),
    ],
    houses: json['houses'] as int,
    total: fromPaise(json['totalPaise'] as num),
    share: fromPaise(json['sharePaise'] as num),
  );

  /// [bookingId]'s share of [sheet], as the server gives it.
  factory LabourShare.of(AttendanceSheet sheet, String bookingId) => LabourShare(
    attendanceId: sheet.id,
    date: sheet.date,
    workers: [for (final w in sheet.workers) w.name],
    crews: [for (final c in sheet.crews) (name: c.name, members: c.members)],
    houses: sheet.houses.length,
    total: sheet.total,
    share: sheet.shareOf(bookingId),
  );

  int get headcount => workers.length + crews.fold<int>(0, (sum, c) => sum + c.members);

  /// "Raju, Lakshmi · Ganesh Centering (6)".
  String get people => [
    if (workers.isNotEmpty) workers.join(', '),
    for (final c in crews) '${c.name} (${c.members})',
  ].join(' · ');
}
