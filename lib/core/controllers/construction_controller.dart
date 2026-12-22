import 'package:flutter/foundation.dart';

import '../../models/app_user.dart';
import '../../models/booking.dart';
import '../../models/construction.dart';
import '../../models/godown.dart';
import '../../models/labour.dart';
import '../../models/site.dart';
import '../../models/supplier.dart';
import '../api/api_client.dart';
import '../api/json.dart';
import '../utils/date_text.dart';
import '../utils/money_text.dart';
import '../repositories/construction_repository.dart';
import '../utils/material_bill_parser.dart';
import 'booking_controller.dart';

/// ConstructionController holds the construction work for every approved
/// With Construction booking: stages, daily updates, materials and their
/// payments; each site's godown; and the labour books, with attendance marked
/// by site and wages paid from them. Site Incharges see only projects
/// assigned to them.
///
/// The app's [instance] loads from and saves to the server, which opens a
/// project when its booking is approved, and throws an ApiException if it
/// refuses a change. Other controllers work on sample data in memory, opening
/// a project the first time its booking is seen approved.
class ConstructionController extends ChangeNotifier {
  ConstructionController(this._bookings) : _repository = null {
    _bookings.addListener(notifyListeners);
    _seed();
  }

  ConstructionController._server(this._bookings) : _repository = ConstructionRepository() {
    _bookings.addListener(notifyListeners);
    // Site staff cannot see bookings, but an Admin approving one opens a house.
    _bookings.onServerChange = load;
  }

  static final ConstructionController instance = ConstructionController._server(BookingController.instance);

  final BookingController _bookings;
  final ConstructionRepository? _repository;
  final Map<String, ConstructionProject> _projects = {};

  /// Each site's godown, by site id.
  final Map<String, Godown> _godowns = {};

  /// The company's workers and contractors, attendance and wage payments.
  final LabourBooks labour = LabourBooks();

  /// Material suppliers, and what was paid to them from Payments.
  final List<Supplier> suppliers = [];
  final List<SupplierPayment> supplierPayments = [];
  int _nextId = 1;

  String _id(String prefix) => '$prefix${_nextId++}';

  @override
  void dispose() {
    _bookings.removeListener(notifyListeners);
    super.dispose();
  }

  /// Bookings that get a construction project.
  static bool qualifies(Booking b) => b.type == BookingType.withConstruction && b.status == BookingStatus.approved;

  /// Every project, opening new ones for newly approved bookings. The
  /// project always carries the latest copy of its booking.
  List<ConstructionProject> get projects {
    if (_repository != null) return _projects.values.toList();
    return [for (final booking in _bookings.bookings.where(qualifies)) _projectFor(booking)];
  }

  /// Fetches the projects this user may see from the server.
  Future<void> load() async {
    final repository = _repository;
    if (repository == null) return;
    final (latest, godowns, books) =
        await (repository.fetchProjects(), repository.fetchGodowns(), repository.fetchLabour()).wait;
    labour.updateFrom(books);
    _projects.removeWhere((id, _) => !latest.any((p) => p.id == id));
    latest.forEach(_keep);
    _godowns.removeWhere((siteId, _) => !godowns.any((g) => g.siteId == siteId));
    godowns.forEach(_keepGodown);
    notifyListeners();
  }

  /// Forgets everything on sign-out, so the next user cannot see it.
  void clear() {
    _projects.clear();
    _godowns.clear();
    labour.clear();
    suppliers.clear();
    supplierPayments.clear();
    notifyListeners();
  }

  void _keepGodown(Godown latest) {
    final existing = _godowns[latest.siteId];
    if (existing != null) {
      existing.updateFrom(latest);
    } else {
      _godowns[latest.siteId] = latest;
    }
  }

  /// Updates the project in place, so screens already holding it stay current.
  void _keep(ConstructionProject latest) {
    final existing = _projects[latest.id];
    if (existing != null) {
      existing.updateFrom(latest);
    } else {
      _projects[latest.id] = latest;
    }
  }

  Future<void> _save(Future<ConstructionProject> saving) async {
    _keep(await saving);
    notifyListeners();
  }

  ConstructionProject _projectFor(Booking booking) {
    final existing = _projects[booking.id];
    if (existing != null) return existing..booking = booking;
    return _projects[booking.id] = ConstructionProject(
      booking: booking,
      stages: [for (final name in ConstructionStage.defaultNames) ConstructionStage(id: _id('st'), name: name)],
    );
  }

  /// Projects [user] works on: all of them, or for a Site Incharge only
  /// those assigned to them.
  List<ConstructionProject> projectsFor(AppUser user) =>
      user.role == UserRole.siteIncharge ? projects.where((p) => p.inchargeId == user.id).toList() : projects;

  ConstructionProject? projectById(String bookingId) {
    if (_repository != null) return _projects[bookingId];
    final booking = _bookings.bookingById(bookingId);
    return booking != null && qualifies(booking) ? _projectFor(booking) : null;
  }

  Future<void> assignIncharge(String projectId, String? inchargeId) async {
    final repository = _repository;
    if (repository != null) return _save(repository.assignIncharge(projectId, inchargeId));
    projectById(projectId)?.inchargeId = inchargeId;
    notifyListeners();
  }

  Future<void> updateStage(
    String projectId,
    String stageId, {
    required StageStatus status,
    required int progress,
    String note = '',
  }) async {
    final repository = _repository;
    if (repository != null) return _save(repository.updateStage(projectId, stageId, status, progress, note));
    final stage = projectById(projectId)?.stageById(stageId);
    if (stage == null) return;
    // Completed means 100%; not started means 0%.
    stage
      ..status = status
      ..progress = switch (status) {
        StageStatus.completed => 100,
        StageStatus.notStarted => 0,
        StageStatus.inProgress => progress.clamp(1, 99),
      }
      ..note = note;
    notifyListeners();
  }

  Future<void> addDailyWork(String projectId, DailyWork work) async {
    final repository = _repository;
    if (repository != null) return _save(repository.addDailyWork(projectId, work));
    final project = projectById(projectId);
    if (project == null) return;
    project.dailyWork.add(work);
    // Work on a stage that had not started marks it in progress.
    final stage = project.stageById(work.stageId);
    if (stage != null && stage.status == StageStatus.notStarted) {
      stage
        ..status = StageStatus.inProgress
        ..progress = 5;
    }
    notifyListeners();
  }

  Future<void> addMaterial(String projectId, MaterialEntry material) async {
    final repository = _repository;
    if (repository != null) return _save(repository.addMaterial(projectId, material));
    projectById(projectId)?.receive([material], newId: () => _id('mr'));
    notifyListeners();
  }

  /// Whether bills are read by AI on the server, which handles scans and
  /// handwriting. Without a server they are read on the device.
  bool get readsBillsOnServer => _repository != null;

  /// Reads [file] on the server: the uploaded file, what was read, and notes.
  /// Throws an ApiException, e.g. AI_READING_OFF when the server has no AI
  /// reader set up.
  Future<(SiteFile, ParsedBill, String)> readBill(SiteFile file) => _repository!.readBill(file);

  /// Saves a scanned [bill] with the materials reviewed from it. A bill
  /// that looks scanned before is refused with DUPLICATE_BILL, unless
  /// [allowDuplicate].
  Future<void> addMaterialBill(
    String projectId,
    MaterialBill bill,
    List<MaterialEntry> materials, {
    bool allowDuplicate = false,
  }) async {
    final repository = _repository;
    if (repository != null) {
      return _save(repository.addMaterialBill(projectId, bill, materials, allowDuplicate: allowDuplicate));
    }
    final project = projectById(projectId);
    if (project == null) return;
    final earlier = allowDuplicate
        ? null
        : project.earlierBill(file: bill.file, supplier: bill.supplier, billNumber: bill.billNumber);
    if (earlier != null) {
      throw ApiException(
        'DUPLICATE_BILL',
        'This bill was already scanned on ${DateText.shortDate(earlier.scannedOn)}.',
      );
    }
    final saved = MaterialBill(
      id: bill.id,
      file: bill.file,
      date: bill.date,
      supplier: bill.supplier,
      billNumber: bill.billNumber,
      scannedAt: DateTime.now(),
    );
    project.bills.add(saved);
    project.receive(materials, newId: () => _id('mr'), bill: saved);
    notifyListeners();
  }

  Future<void> updateMaterial(String projectId, MaterialEntry material) async {
    final repository = _repository;
    if (repository != null) return _save(repository.updateMaterial(projectId, material));
    final materials = projectById(projectId)?.materials;
    final index = materials?.indexWhere((m) => m.id == material.id) ?? -1;
    if (index == -1) return;
    // The form edits the totals; the deliveries stay as they were.
    materials![index] = material.copyWith(history: materials[index].history);
    notifyListeners();
  }

  Future<void> addPayment(String projectId, ExpensePayment payment) async {
    final repository = _repository;
    if (repository != null) return _save(repository.addPayment(projectId, payment));
    projectById(projectId)?.payments.add(payment);
    notifyListeners();
  }

  String newId(String prefix) => _id(prefix);

  // Godowns: one per site, holding material bought in bulk and issued to
  // the houses on that site.

  /// Every godown this user may see, by site name. Without a server, each
  /// site with a house under construction has one.
  List<Godown> get godowns {
    if (_repository == null) {
      for (final project in projects) {
        _godowns.putIfAbsent(
          project.booking.siteId,
          () => Godown(siteId: project.booking.siteId, siteName: project.booking.siteName),
        );
      }
    }
    return _godowns.values.toList()..sort((a, b) => a.siteName.compareTo(b.siteName));
  }

  /// The godown of [siteId]'s site, if this user can see it.
  Godown? godownOf(String siteId) => _repository == null
      ? godowns.where((g) => g.siteId == siteId).firstOrNull
      : _godowns[siteId];

  Godown _godownOrThrow(String siteId) =>
      godownOf(siteId) ?? (throw const ApiException('NOT_FOUND', 'This site no longer exists.'));

  /// Buys [item] into the godown by hand. An item already held (same name
  /// and unit) gets the quantity added and takes the new rate.
  Future<void> addGodownPurchase(String siteId, MaterialEntry item) async {
    final repository = _repository;
    if (repository != null) {
      _keepGodown(await repository.addGodownPurchase(siteId, item));
      return notifyListeners();
    }
    _receiveIntoGodown(_godownOrThrow(siteId), [item]);
    notifyListeners();
  }

  /// Saves a supplier's [bill] for the godown with the items reviewed from
  /// it. A bill that looks scanned before is refused with DUPLICATE_BILL,
  /// unless [allowDuplicate].
  Future<void> addGodownBill(
    String siteId,
    MaterialBill bill,
    List<MaterialEntry> items, {
    bool allowDuplicate = false,
  }) async {
    final repository = _repository;
    if (repository != null) {
      _keepGodown(await repository.addGodownBill(siteId, bill, items, allowDuplicate: allowDuplicate));
      return notifyListeners();
    }
    final godown = _godownOrThrow(siteId);
    final earlier = allowDuplicate
        ? null
        : godown.earlierBill(file: bill.file, supplier: bill.supplier, billNumber: bill.billNumber);
    if (earlier != null) {
      throw ApiException('DUPLICATE_BILL', 'This bill was already scanned on ${DateText.shortDate(earlier.scannedOn)}.');
    }
    final saved = MaterialBill(
      id: bill.id,
      file: bill.file,
      date: bill.date,
      supplier: bill.supplier,
      billNumber: bill.billNumber,
      scannedAt: DateTime.now(),
    );
    godown.bills.add(saved);
    _receiveIntoGodown(godown, items, bill: saved);
    notifyListeners();
  }

  /// Pays a supplier for a godown item, up to what its purchases cost.
  Future<void> addGodownPayment(String siteId, GodownPayment payment) async {
    final repository = _repository;
    if (repository != null) {
      _keepGodown(await repository.addGodownPayment(siteId, payment));
      return notifyListeners();
    }
    final godown = _godownOrThrow(siteId);
    final due = godown.dueFor(payment.itemId);
    if (payment.amount > due) throw ApiException('MORE_THAN_DUE', 'More than the ${MoneyText.full(due)} due.');
    godown.payments.add(payment);
    notifyListeners();
  }

  /// Sends [quantity] of a godown item to the house of [bookingId], charged
  /// at the latest purchase rate. Never more than is in stock.
  Future<void> issueStock(
    String siteId, {
    required String itemId,
    required String bookingId,
    required double quantity,
    required DateTime date,
    String note = '',
    String issuedBy = '',
  }) async {
    final repository = _repository;
    if (repository != null) {
      final (godown, project) = await repository.issueStock(
        siteId,
        itemId: itemId,
        bookingId: bookingId,
        quantity: quantity,
        date: date,
        note: note,
      );
      _keepGodown(godown);
      _keep(project);
      return notifyListeners();
    }
    final godown = _godownOrThrow(siteId);
    final project = projectById(bookingId);
    if (project == null) throw const ApiException('NOT_FOUND', 'This house no longer exists.');
    if (project.booking.siteId != siteId) {
      throw const ApiException('OTHER_SITE', "This house is on another site; use that site's godown.");
    }
    final index = godown.items.indexWhere((i) => i.id == itemId);
    if (index == -1) throw const ApiException('NOT_FOUND', 'This godown item no longer exists.');
    final item = godown.items[index];
    if (quantity > item.stock) {
      throw ApiException(
        'NOT_ENOUGH_STOCK',
        'Only ${MoneyText.plain(item.stock)} ${item.unit} of ${item.name} is in the godown.',
      );
    }
    godown.items[index] = _withQuantities(item, issued: item.issued + quantity);
    final issue = StockIssue(
      id: _id('si'),
      itemId: item.id,
      bookingId: bookingId,
      plotNumber: project.booking.plotNumber,
      customerName: project.booking.customer.name,
      name: item.name,
      unit: item.unit,
      quantity: quantity,
      rate: item.rate,
      amount: (quantity * toPaise(item.rate)).round() / 100,
      date: date,
      note: note,
      issuedBy: issuedBy,
    );
    godown.issues.add(issue);
    project.issued.add(issue);
    notifyListeners();
  }

  /// As the server does: an item already held gets the quantity added and
  /// takes the new rate; every purchase goes into its history.
  void _receiveIntoGodown(Godown godown, List<MaterialEntry> bought, {MaterialBill? bill}) {
    for (final entry in bought) {
      final receipt = MaterialReceipt(
        id: _id('gr'),
        date: bill?.date ?? entry.date,
        quantity: entry.quantity,
        rate: entry.rate,
        supplier: bill?.supplier ?? entry.supplier,
        billId: bill?.id,
        billNumber: bill?.billNumber ?? '',
        addedAt: DateTime.now(),
      );
      final key = entry.key;
      final index = godown.items.indexWhere((i) => i.key == key);
      final held = index == -1 ? null : godown.items[index];
      final item = GodownItem(
        id: held?.id ?? _id('gi'),
        name: held?.name ?? entry.name.trim(),
        unit: held?.unit ?? entry.unit.trim(),
        purchased: (((held?.purchased ?? 0) + entry.quantity) * 1000).round() / 1000,
        issued: held?.issued ?? 0,
        rate: entry.rate,
        purchasedAmount: (held?.purchasedAmount ?? 0) + receipt.amount,
        date: receipt.date,
        supplier: receipt.supplier.isEmpty ? held?.supplier ?? '' : receipt.supplier,
        history: [...?held?.history, receipt],
      );
      if (index == -1) {
        godown.items.add(item);
      } else {
        godown.items[index] = item;
      }
    }
  }

  static GodownItem _withQuantities(GodownItem item, {required double issued}) => GodownItem(
    id: item.id,
    name: item.name,
    unit: item.unit,
    purchased: item.purchased,
    issued: (issued * 1000).round() / 1000,
    rate: item.rate,
    purchasedAmount: item.purchasedAmount,
    date: item.date,
    supplier: item.supplier,
    history: item.history,
  );

  // Labour: workers and contractors on the company's books, attendance
  // marked by site and shared by the houses worked on, and wages paid.

  /// The sites [user] can mark attendance on: those of their houses, by name.
  List<({String id, String name})> labourSites(AppUser user) {
    final sites = <String, String>{};
    for (final project in projectsFor(user)) {
      sites[project.booking.siteId] = project.booking.siteName;
    }
    return [for (final e in sites.entries) (id: e.key, name: e.value)]..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<void> _books(Future<LabourBooks> saving) async {
    labour.updateFrom(await saving);
    notifyListeners();
  }

  Future<void> addLabourWorker(LabourWorker worker) async {
    final repository = _repository;
    if (repository != null) return _books(repository.addLabourWorker(worker));
    labour.workers
      ..add(worker)
      ..sort((a, b) => a.name.compareTo(b.name));
    notifyListeners();
  }

  /// A new day amount counts from the next attendance; days marked keep theirs.
  Future<void> updateLabourWorker(LabourWorker worker) async {
    final repository = _repository;
    if (repository != null) return _books(repository.updateLabourWorker(worker));
    final index = labour.workers.indexWhere((w) => w.id == worker.id);
    if (index != -1) labour.workers[index] = worker;
    notifyListeners();
  }

  Future<void> addContractor(Contractor contractor) async {
    final repository = _repository;
    if (repository != null) return _books(repository.addContractor(contractor));
    labour.contractors
      ..add(contractor)
      ..sort((a, b) => a.name.compareTo(b.name));
    notifyListeners();
  }

  Future<void> updateContractor(Contractor contractor) async {
    final repository = _repository;
    if (repository != null) return _books(repository.updateContractor(contractor));
    final index = labour.contractors.indexWhere((c) => c.id == contractor.id);
    if (index != -1) labour.contractors[index] = contractor;
    notifyListeners();
  }

  /// Marks who worked on [siteId] on [date], or changes sheet [id]. The
  /// cost is shared equally by [bookingIds]. A worker is on one sheet a day.
  Future<void> saveAttendance(
    String? id, {
    required String siteId,
    required DateTime date,
    required List<String> bookingIds,
    required List<String> workerIds,
    required List<Crew> crews,
    String note = '',
    String markedBy = '',
  }) async {
    final repository = _repository;
    if (repository != null) {
      final (books, houses) = await repository.saveAttendance(
        id,
        siteId: siteId,
        date: date,
        bookingIds: bookingIds,
        workerIds: workerIds,
        crews: crews,
        note: note,
      );
      labour.updateFrom(books);
      houses.forEach(_keep);
      return notifyListeners();
    }

    if (bookingIds.isEmpty) throw const ApiException('VALIDATION_FAILED', 'Select the houses worked on.');
    if (workerIds.isEmpty && crews.isEmpty) {
      throw const ApiException('VALIDATION_FAILED', 'Mark at least one worker or contractor present.');
    }
    final houses = [for (final b in bookingIds) projectById(b)];
    if (houses.any((h) => h == null)) throw const ApiException('NOT_FOUND', 'A selected house no longer exists.');
    if (houses.any((h) => h!.booking.siteId != siteId)) {
      throw const ApiException('OTHER_SITE', 'Every house must be on the same site.');
    }
    final before = id == null ? null : labour.sheetById(id);
    final workers = [
      for (final workerId in workerIds)
        before?.workers.where((w) => w.workerId == workerId).firstOrNull ??
            switch (labour.workerById(workerId)) {
              final w? when w.active => PresentWorker(workerId: w.id, name: w.name, trade: w.trade, wage: w.dailyWage),
              _ => throw const ApiException('UNKNOWN_WORKER', 'A selected worker is no longer on the books.'),
            },
    ];
    for (final w in workers) {
      final busy = labour.sheetWith(w.workerId, date, exceptSheetId: id);
      if (busy != null) {
        throw ApiException('WORKER_BUSY', '${w.name} is already marked present at ${busy.siteName} on this day.');
      }
    }
    final sheet = AttendanceSheet(
      id: id ?? _id('at'),
      siteId: siteId,
      siteName: houses.first!.booking.siteName,
      date: date,
      houses: [
        for (final h in houses)
          SheetHouse(bookingId: h!.id, plotNumber: h.booking.plotNumber, customerName: h.booking.customer.name),
      ],
      workers: workers,
      crews: [
        for (final c in crews)
          Crew(contractorId: c.contractorId, name: labour.contractorById(c.contractorId)?.name ?? c.name, members: c.members, amount: c.amount),
      ],
      note: note,
      markedBy: before?.markedBy ?? markedBy,
    );
    _changeSheets(() {
      labour.attendance.removeWhere((s) => s.id == id);
      labour.attendance.add(sheet);
    }, before);
  }

  Future<void> deleteAttendance(String id) async {
    final repository = _repository;
    if (repository != null) {
      final (books, houses) = await repository.deleteAttendance(id);
      labour.updateFrom(books);
      houses.forEach(_keep);
      return notifyListeners();
    }
    final before = labour.sheetById(id);
    _changeSheets(() => labour.attendance.removeWhere((s) => s.id == id), before);
  }

  /// Applies [change] to the sheets unless it leaves someone who was on
  /// [before] paid more than they earned; then shares the costs again.
  void _changeSheets(VoidCallback change, AttendanceSheet? before) {
    final saved = [...labour.attendance];
    change();
    final people = [
      for (final w in before?.workers ?? const <PresentWorker>[]) (LabourKind.worker, w.workerId, w.name),
      for (final c in before?.crews ?? const <Crew>[]) (LabourKind.contractor, c.contractorId, c.name),
    ];
    for (final (kind, id, name) in people) {
      final paid = labour.paid(id);
      if (paid > labour.earned(kind, id)) {
        labour.attendance
          ..clear()
          ..addAll(saved);
        throw ApiException('BELOW_PAID', '${MoneyText.full(paid)} is already paid to $name.');
      }
    }
    _shareLabour();
    notifyListeners();
  }

  /// Gives each house its share of the sheets naming it, as the server does.
  void _shareLabour() {
    for (final project in projects) {
      project.labour
        ..clear()
        ..addAll([
          for (final sheet in [...labour.attendance]..sort((a, b) => a.date.compareTo(b.date)))
            if (sheet.houses.any((h) => h.bookingId == project.id)) LabourShare.of(sheet, project.id),
        ]);
    }
  }

  /// Pays a worker or contractor, up to what their attendance earned.
  Future<void> addLabourPayment(LabourPayment payment) async {
    final repository = _repository;
    if (repository != null) return _books(repository.addLabourPayment(payment));
    final due = labour.due(payment.kind, payment.targetId);
    if (payment.amount > due) throw ApiException('MORE_THAN_DUE', 'More than the ${MoneyText.full(due)} due.');
    labour.payments.add(payment);
    notifyListeners();
  }

  // Suppliers: kept on a list, with what each is owed worked out from the
  // godown purchases and house materials typed with their name.

  /// Fetches the suppliers; only Admins and Site Managers may.
  Future<void> loadSuppliers() async {
    final repository = _repository;
    if (repository == null) return;
    _keepSuppliers(await repository.fetchSuppliers());
  }

  void _keepSuppliers((List<Supplier>, List<SupplierPayment>) latest) {
    final (list, payments) = latest;
    suppliers
      ..clear()
      ..addAll(list);
    supplierPayments
      ..clear()
      ..addAll(payments);
    notifyListeners();
  }

  Supplier? supplierById(String id) => suppliers.where((s) => s.id == id).firstOrNull;

  /// Everyone material was bought from: each supplier on the list, then the
  /// names typed on purchases that are not on it.
  List<SupplierAccount> get supplierAccounts => SupplierLedger.build(
    suppliers: suppliers,
    payments: supplierPayments,
    godowns: godowns,
    projects: projects,
  );

  Future<void> addSupplier(Supplier supplier) async {
    final repository = _repository;
    if (repository != null) return _keepSuppliers(await repository.addSupplier(supplier));
    _checkSupplierNames(supplier);
    suppliers
      ..add(supplier.copyWith(aliases: _aliases(supplier)))
      ..sort((a, b) => a.name.compareTo(b.name));
    notifyListeners();
  }

  /// A renamed supplier keeps the purchases typed with the old name. The
  /// opening balance cannot drop below what was paid towards it.
  Future<void> updateSupplier(Supplier supplier) async {
    final repository = _repository;
    if (repository != null) return _keepSuppliers(await repository.updateSupplier(supplier));
    final index = suppliers.indexWhere((s) => s.id == supplier.id);
    if (index == -1) throw const ApiException('NOT_FOUND', 'This supplier no longer exists.');
    _checkSupplierNames(supplier);
    final before = suppliers[index];
    final openingPaid = supplierPayments.where((p) => p.supplierId == supplier.id).fold(0.0, (sum, p) => sum + p.openingAmount);
    if (supplier.openingBalance < openingPaid) {
      throw ApiException('BELOW_PAID', '${MoneyText.full(openingPaid)} of the opening balance is already paid.');
    }
    final renamed = supplierKey(before.name) == supplierKey(supplier.name) ? const <String>[] : [supplierKey(before.name)];
    suppliers[index] = supplier.copyWith(aliases: _aliases(supplier, also: renamed));
    notifyListeners();
  }

  static List<String> _aliases(Supplier supplier, {List<String> also = const []}) => {
    for (final alias in [...supplier.aliases, ...also])
      if (supplierKey(alias).isNotEmpty && supplierKey(alias) != supplierKey(supplier.name)) supplierKey(alias),
  }.toList();

  void _checkSupplierNames(Supplier supplier) {
    final mine = {supplierKey(supplier.name), ..._aliases(supplier)};
    for (final other in suppliers.where((s) => s.id != supplier.id)) {
      if (other.keys.any(mine.contains)) {
        throw ApiException('DUPLICATE_SUPPLIER', '${other.name} already has this name.');
      }
    }
  }

  /// Pays a supplier: their opening balance first, then their oldest unpaid
  /// purchases, each part recorded on that godown item or house material.
  Future<void> paySupplier(SupplierPayment payment) async {
    final repository = _repository;
    if (repository != null) {
      _keepSuppliers(await repository.paySupplier(payment));
      // The godowns and houses it was recorded on changed too.
      return load();
    }
    final account = supplierAccounts.where((a) => a.supplier?.id == payment.supplierId).firstOrNull;
    if (account == null) throw const ApiException('NOT_FOUND', 'This supplier no longer exists.');
    if (payment.amount > account.due) {
      throw ApiException(
        'MORE_THAN_DUE',
        account.due == 0 ? 'Nothing is due to ${account.name}.' : 'More than the ${MoneyText.full(account.due)} due.',
      );
    }
    var left = toPaise(payment.amount);
    final opening = left < toPaise(account.openingDue) ? left : toPaise(account.openingDue);
    left -= opening;
    for (final item in account.payOrder) {
      if (left == 0) break;
      final amount = fromPaise(left < item.duePaise ? left : item.duePaise);
      left -= toPaise(amount);
      if (item.source == PurchaseSource.godown) {
        godownOf(item.parentId)?.payments.add(
          GodownPayment(
            id: _id('gp'),
            itemId: item.itemId,
            amount: amount,
            date: payment.date,
            method: payment.method,
            reference: payment.reference,
            supplierId: payment.supplierId,
            supplierPaymentId: payment.id,
          ),
        );
      } else {
        projectById(item.parentId)?.payments.add(
          ExpensePayment(
            id: _id('e'),
            kind: ExpenseKind.material,
            targetId: item.itemId,
            amount: amount,
            date: payment.date,
            method: payment.method,
            reference: payment.reference,
            supplierId: payment.supplierId,
            supplierPaymentId: payment.id,
          ),
        );
      }
    }
    supplierPayments.add(
      SupplierPayment(
        id: payment.id,
        supplierId: payment.supplierId,
        amount: payment.amount,
        openingAmount: fromPaise(opening),
        date: payment.date,
        method: payment.method,
        reference: payment.reference,
        paidBy: payment.paidBy,
      ),
    );
    notifyListeners();
  }

  /// Sample work on Kiran Varma's house (booking b3), assigned to the
  /// demo Site Incharge.
  void _seed() {
    final booking = _bookings.bookingById('b3');
    if (booking == null || !qualifies(booking)) return;
    final project = _projectFor(booking)..inchargeId = 'u4';

    final stages = project.stages;
    stages[0]
      ..status = StageStatus.completed
      ..progress = 100;
    stages[1]
      ..status = StageStatus.completed
      ..progress = 100;
    stages[2]
      ..status = StageStatus.inProgress
      ..progress = 60
      ..note = 'Ground floor walls done, first floor started';

    labour.workers.addAll(const [
      LabourWorker(id: 'w3', name: 'Lakshmi', trade: WorkerTrade.helper, dailyWage: 600),
      LabourWorker(id: 'w1', name: 'Raju', trade: WorkerTrade.mason, dailyWage: 900, phone: '9000012345'),
      LabourWorker(id: 'w4', name: 'Srinu', trade: WorkerTrade.barBender, dailyWage: 800),
      LabourWorker(id: 'w2', name: 'Venkatesh', trade: WorkerTrade.mason, dailyWage: 900),
    ]);
    labour.contractors.add(
      const Contractor(id: 'c1', name: 'Sri Ganesh Centering', phone: '9000054321', work: 'Centering'),
    );
    PresentWorker present(String id) {
      final w = labour.workerById(id)!;
      return PresentWorker(workerId: w.id, name: w.name, trade: w.trade, wage: w.dailyWage);
    }

    AttendanceSheet day(String id, DateTime date, List<String> workers, [List<Crew> crews = const []]) => AttendanceSheet(
      id: id,
      siteId: booking.siteId,
      siteName: booking.siteName,
      date: date,
      houses: [SheetHouse(bookingId: booking.id, plotNumber: booking.plotNumber, customerName: booking.customer.name)],
      workers: [for (final w in workers) present(w)],
      crews: crews,
      markedBy: 'Suresh Reddy',
    );
    labour.attendance.addAll([
      day('a1', DateTime(2026, 10, 20), ['w1', 'w2', 'w3']),
      day('a2', DateTime(2026, 10, 21), ['w1', 'w2', 'w3', 'w4'], const [
        Crew(contractorId: 'c1', name: 'Sri Ganesh Centering', members: 6, amount: 4800),
      ]),
      day('a3', DateTime(2026, 10, 22), ['w1', 'w3']),
    ]);
    labour.payments.addAll([
      LabourPayment(id: 'lp1', kind: LabourKind.worker, targetId: 'w1', amount: 1800, date: DateTime(2026, 10, 21), method: PaymentMethod.cash),
      LabourPayment(id: 'lp2', kind: LabourKind.worker, targetId: 'w3', amount: 1200, date: DateTime(2026, 10, 21), method: PaymentMethod.cash),
    ]);
    _shareLabour();

    project.dailyWork.addAll([
      DailyWork(
        id: 'd1',
        date: DateTime(2026, 10, 20),
        stageId: stages[2].id,
        description: 'Brickwork on ground floor east side',
        updatedBy: 'Suresh Reddy',
      ),
      DailyWork(
        id: 'd2',
        date: DateTime(2026, 10, 21),
        stageId: stages[2].id,
        description: 'Ground floor walls completed, lintel steel tied',
        updatedBy: 'Suresh Reddy',
      ),
      DailyWork(
        id: 'd3',
        date: DateTime(2026, 10, 22),
        stageId: stages[2].id,
        description: 'First floor brickwork started',
        updatedBy: 'Suresh Reddy',
      ),
    ]);

    project.materials.addAll([
      MaterialEntry(
        id: 'm1',
        date: DateTime(2026, 9, 28),
        name: 'Cement (OPC 53)',
        quantity: 200,
        unit: 'bags',
        rate: 380,
        supplier: 'Sri Sai Traders',
      ),
      MaterialEntry(
        id: 'm2',
        date: DateTime(2026, 9, 30),
        name: 'TMT Steel',
        quantity: 2500,
        unit: 'kg',
        rate: 62,
        supplier: 'Vizag Steels Dealer',
      ),
      MaterialEntry(
        id: 'm3',
        date: DateTime(2026, 10, 15),
        name: 'Red Bricks',
        quantity: 20000,
        unit: 'nos',
        rate: 8,
        supplier: 'Lakshmi Bricks',
      ),
      MaterialEntry(
        id: 'm4',
        date: DateTime(2026, 10, 16),
        name: 'River Sand',
        quantity: 10,
        unit: 'loads',
        rate: 6500,
      ),
    ]);

    suppliers.addAll(const [
      Supplier(id: 'sp1', name: 'Sri Sai Traders', phone: '9848055555', supplies: 'Cement', openingBalance: 25000),
      Supplier(id: 'sp2', name: 'Vizag Steels Dealer', supplies: 'TMT steel', gstin: '37AAACV1234F1Z5'),
    ]);

    project.payments.addAll([
      ExpensePayment(
        id: 'e1',
        kind: ExpenseKind.material,
        targetId: 'm1',
        amount: 76000,
        date: DateTime(2026, 9, 28),
        method: PaymentMethod.bankTransfer,
        reference: 'NEFT 1102',
      ),
      ExpensePayment(
        id: 'e2',
        kind: ExpenseKind.material,
        targetId: 'm2',
        amount: 100000,
        date: DateTime(2026, 10, 1),
        method: PaymentMethod.cheque,
        reference: 'CHQ 778201',
      ),
      ExpensePayment(
        id: 'e3',
        kind: ExpenseKind.material,
        targetId: 'm3',
        amount: 160000,
        date: DateTime(2026, 10, 15),
        method: PaymentMethod.upi,
      ),
    ]);
  }
}
