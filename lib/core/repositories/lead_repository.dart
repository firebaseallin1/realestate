import '../../models/customer.dart';
import '../../models/enquiry.dart';
import '../../models/lead.dart';
import '../api/api_client.dart';

/// Leads and their follow-ups on the server.
class LeadRepository {
  LeadRepository({ApiClient? api}) : _api = api ?? ApiClient.instance;

  final ApiClient _api;

  Future<List<Lead>> fetchLeads() async {
    final page = await _api.get('/leads');
    return [for (final json in page!['items'] as List<dynamic>) Lead.fromJson(json as Map<String, dynamic>)];
  }

  Future<Lead> createLead(Lead lead) async => Lead.fromJson((await _api.post('/leads', body: lead.toJson()))!);

  Future<Lead> updateLead(Lead lead) async =>
      Lead.fromJson((await _api.patch('/leads/${lead.id}', body: lead.toJson()))!);

  /// Makes the lead a customer with [details]; returns both.
  Future<(Lead, CustomerProfile)> convert(String leadId, CustomerProfile details) async {
    final json = (await _api.post('/leads/$leadId/convert', body: details.toJson()))!;
    return (
      Lead.fromJson(json['lead'] as Map<String, dynamic>),
      CustomerProfile.fromJson(json['customer'] as Map<String, dynamic>),
    );
  }

  Future<Lead> addFollowUp(String leadId, FollowUp followUp) async =>
      Lead.fromJson((await _api.post('/leads/$leadId/follow-ups', body: followUp.toJson()))!);

  /// The user's enquiry QR code that still works, if any.
  Future<EnquiryLink?> fetchEnquiryLink() async => _link(await _api.get('/leads/enquiry-link'));

  /// A new enquiry QR code for 7 days, for [siteId] or any site; the old one stops.
  Future<EnquiryLink> newEnquiryLink(String? siteId) async =>
      _link(await _api.post('/leads/enquiry-link', body: {'siteId': siteId}))!;

  Future<void> stopEnquiryLink() async => _api.delete('/leads/enquiry-link');

  static EnquiryLink? _link(Map<String, dynamic>? json) {
    final link = json?['link'];
    return link == null ? null : EnquiryLink.fromJson(link as Map<String, dynamic>);
  }
}

/// The enquiry form behind a QR code, used without signing in.
class EnquiryRepository {
  EnquiryRepository({ApiClient? api}) : _api = api ?? ApiClient.instance;

  final ApiClient _api;

  Future<EnquiryFormInfo> fetchForm(String token) async =>
      EnquiryFormInfo.fromJson((await _api.get('/enquiry/${Uri.encodeComponent(token)}', authenticated: false))!);

  /// Sends the visitor's details; returns who will call them back.
  Future<String> submit(String token, EnquiryDetails details) async {
    final json = await _api.post('/enquiry/${Uri.encodeComponent(token)}', body: details.toJson(), authenticated: false);
    return json?['contactName'] as String? ?? '';
  }
}
