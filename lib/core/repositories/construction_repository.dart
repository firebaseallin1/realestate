import '../../core/api/json.dart';
import '../../models/construction.dart';
import '../../models/godown.dart';
import '../../models/labour.dart';
import '../../models/site.dart';
import '../../models/supplier.dart';
import '../utils/material_bill_parser.dart';
import '../api/api_client.dart';
import 'file_repository.dart';

/// Houses under construction on the server. Each change answers with the whole
/// project, so the app always shows what was actually saved.
class ConstructionRepository {
  ConstructionRepository({ApiClient? api, FileRepository? files})
    : _api = api ?? ApiClient.instance,
      _files = files ?? FileRepository.instance;

  final ApiClient _api;
  final FileRepository _files;

  ConstructionProject _project(Map<String, dynamic>? json) => ConstructionProject.fromJson(json!);

  Future<List<ConstructionProject>> fetchProjects() async {
    final page = await _api.get('/projects');
    return [
      for (final json in page!['items'] as List<dynamic>) ConstructionProject.fromJson(json as Map<String, dynamic>),
    ];
  }

  Future<ConstructionProject> assignIncharge(String projectId, String? inchargeId) async =>
      _project(await _api.patch('/projects/$projectId/incharge', body: {'inchargeId': inchargeId}));

  Future<ConstructionProject> updateStage(
    String projectId,
    String stageId,
    StageStatus status,
    int progress,
    String note,
  ) async => _project(
    await _api.patch(
      '/projects/$projectId/stages/$stageId',
      body: {'status': status.name, 'progress': progress, 'note': note},
    ),
  );

  Future<ConstructionProject> addDailyWork(String projectId, DailyWork work) async =>
      _project(await _api.post('/projects/$projectId/daily-work', body: work.toJson()));

  Future<ConstructionProject> addMaterial(String projectId, MaterialEntry material) async =>
      _project(await _api.post('/projects/$projectId/materials', body: material.toJson()));

  Future<ConstructionProject> updateMaterial(String projectId, MaterialEntry material) async =>
      _project(await _api.patch('/projects/$projectId/materials/${material.id}', body: material.toJson()));

  /// Uploads [file] and has the server read it with AI, printed or
  /// handwritten. Returns the uploaded file (saving the bill reuses it), what
  /// was read, and the reader's notes for the reviewer.
  Future<(SiteFile, ParsedBill, String)> readBill(SiteFile file) async {
    final uploaded = await _files.ensureUploaded(file);
    final json = (await _api.post('/bills/read', body: {'fileId': uploaded.remoteId}))!;
    return (uploaded, ParsedBill.fromServer(json), json['notes'] as String? ?? '');
  }

  /// Uploads the bill's file, then saves the bill with its reviewed items.
  Future<ConstructionProject> addMaterialBill(
    String projectId,
    MaterialBill bill,
    List<MaterialEntry> items, {
    bool allowDuplicate = false,
  }) async {
    final file = await _files.ensureUploaded(bill.file);
    return _project(
      await _api.post(
        '/projects/$projectId/material-bills',
        body: {
          'fileId': file.remoteId,
          'supplier': bill.supplier,
          'billNumber': bill.billNumber,
          'date': dayToJson(bill.date),
          if (allowDuplicate) 'allowDuplicate': true,
          'items': [
            for (final item in items)
              {'name': item.name, 'quantity': item.quantity, 'unit': item.unit, 'ratePaise': toPaise(item.rate)},
          ],
        },
      ),
    );
  }

  Future<ConstructionProject> addPayment(String projectId, ExpensePayment payment) async =>
      _project(await _api.post('/projects/$projectId/expense-payments', body: payment.toJson()));

  // Godowns, one per site, addressed by the site's id.

  Godown _godown(Map<String, dynamic>? json) => Godown.fromJson(json!);

  Future<List<Godown>> fetchGodowns() async {
    final page = await _api.get('/godowns');
    return [for (final json in page!['items'] as List<dynamic>) Godown.fromJson(json as Map<String, dynamic>)];
  }

  Future<Godown> addGodownPurchase(String siteId, MaterialEntry item) async =>
      _godown(await _api.post('/godowns/$siteId/purchases', body: item.toJson()));

  /// Uploads the bill's file, then saves the bill with its reviewed items.
  Future<Godown> addGodownBill(
    String siteId,
    MaterialBill bill,
    List<MaterialEntry> items, {
    bool allowDuplicate = false,
  }) async {
    final file = await _files.ensureUploaded(bill.file);
    return _godown(
      await _api.post(
        '/godowns/$siteId/bills',
        body: {
          'fileId': file.remoteId,
          'supplier': bill.supplier,
          'billNumber': bill.billNumber,
          'date': dayToJson(bill.date),
          if (allowDuplicate) 'allowDuplicate': true,
          'items': [
            for (final item in items)
              {'name': item.name, 'quantity': item.quantity, 'unit': item.unit, 'ratePaise': toPaise(item.rate)},
          ],
        },
      ),
    );
  }

  Future<Godown> addGodownPayment(String siteId, GodownPayment payment) async =>
      _godown(await _api.post('/godowns/$siteId/payments', body: payment.toJson()));

  /// Sends stock to a house; both the godown and the house change.
  Future<(Godown, ConstructionProject)> issueStock(
    String siteId, {
    required String itemId,
    required String bookingId,
    required double quantity,
    required DateTime date,
    String note = '',
  }) async {
    final json = (await _api.post(
      '/godowns/$siteId/issues',
      body: {'itemId': itemId, 'bookingId': bookingId, 'quantity': quantity, 'date': dayToJson(date), 'note': note},
    ))!;
    return (
      Godown.fromJson(json['godown'] as Map<String, dynamic>),
      ConstructionProject.fromJson(json['project'] as Map<String, dynamic>),
    );
  }

  // Labour: the company's workers and contractors, attendance by site, and
  // wage payments.

  LabourBooks _books(Map<String, dynamic>? json) => LabourBooks.fromJson(json!);

  Future<LabourBooks> fetchLabour() async => _books(await _api.get('/labour'));

  Future<LabourBooks> addLabourWorker(LabourWorker worker) async =>
      _books(await _api.post('/labour/workers', body: worker.toJson()));

  Future<LabourBooks> updateLabourWorker(LabourWorker worker) async =>
      _books(await _api.patch('/labour/workers/${worker.id}', body: worker.toJson()));

  Future<LabourBooks> addContractor(Contractor contractor) async =>
      _books(await _api.post('/labour/contractors', body: contractor.toJson()));

  Future<LabourBooks> updateContractor(Contractor contractor) async =>
      _books(await _api.patch('/labour/contractors/${contractor.id}', body: contractor.toJson()));

  /// Marks a sheet, or changes sheet [id]: the books and the houses whose
  /// labour cost changed.
  Future<(LabourBooks, List<ConstructionProject>)> saveAttendance(
    String? id, {
    required String siteId,
    required DateTime date,
    required List<String> bookingIds,
    required List<String> workerIds,
    required List<Crew> crews,
    String note = '',
  }) async {
    final body = {
      'siteId': siteId,
      'date': dayToJson(date),
      'bookingIds': bookingIds,
      'workerIds': workerIds,
      'crews': [for (final c in crews) c.toJson()],
      'note': note,
    };
    return _withHouses(id == null
        ? await _api.post('/labour/attendance', body: body)
        : await _api.put('/labour/attendance/$id', body: body));
  }

  Future<(LabourBooks, List<ConstructionProject>)> deleteAttendance(String id) async =>
      _withHouses(await _api.delete('/labour/attendance/$id'));

  Future<LabourBooks> addLabourPayment(LabourPayment payment) async =>
      _books(await _api.post('/labour/payments', body: payment.toJson()));

  // Suppliers, paid from one place.

  (List<Supplier>, List<SupplierPayment>) _suppliers(Map<String, dynamic>? json) => (
    [for (final s in json!['suppliers'] as List<dynamic>) Supplier.fromJson(s as Map<String, dynamic>)],
    [for (final p in json['payments'] as List<dynamic>) SupplierPayment.fromJson(p as Map<String, dynamic>)],
  );

  Future<(List<Supplier>, List<SupplierPayment>)> fetchSuppliers() async => _suppliers(await _api.get('/suppliers'));

  Future<(List<Supplier>, List<SupplierPayment>)> addSupplier(Supplier supplier) async =>
      _suppliers(await _api.post('/suppliers', body: supplier.toJson()));

  Future<(List<Supplier>, List<SupplierPayment>)> updateSupplier(Supplier supplier) async =>
      _suppliers(await _api.patch('/suppliers/${supplier.id}', body: supplier.toJson()));

  Future<(List<Supplier>, List<SupplierPayment>)> paySupplier(SupplierPayment payment) async =>
      _suppliers(await _api.post('/suppliers/${payment.supplierId}/payments', body: payment.toJson()));

  (LabourBooks, List<ConstructionProject>) _withHouses(Map<String, dynamic>? json) => (
    LabourBooks.fromJson(json!['labour'] as Map<String, dynamic>),
    [for (final p in json['projects'] as List<dynamic>) ConstructionProject.fromJson(p as Map<String, dynamic>)],
  );
}
