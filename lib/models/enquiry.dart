import 'package:flutter/foundation.dart';

import '../core/api/json.dart';
import 'booking.dart';
import 'lead.dart';

/// The address behind a Sales Executive's enquiry QR code. Visitors who
/// scan it fill in their own details, which arrive as a new lead.
class EnquiryLink {
  final String token;

  /// A code for one site's board; null lets the visitor choose.
  final String? siteId;
  final String siteName;
  final DateTime expiresAt;

  /// Enquiries received through it.
  final int received;

  const EnquiryLink({
    required this.token,
    required this.expiresAt,
    this.siteId,
    this.siteName = '',
    this.received = 0,
  });

  factory EnquiryLink.fromJson(Map<String, dynamic> json) => EnquiryLink(
    token: json['token'] as String,
    siteId: json['siteId'] as String?,
    siteName: json['siteName'] as String? ?? '',
    expiresAt: DateTime.parse(json['expiresAt'] as String).toLocal(),
    received: (json['received'] as num?)?.toInt() ?? 0,
  );

  /// The web app, where the form opens on a visitor's phone.
  static const webAppUrl = String.fromEnvironment(
    'WEB_APP_URL',
    defaultValue: 'https://firebaseallin1.github.io/realestate/',
  );

  /// The web app this page was opened from, or [webAppUrl] in the phone app.
  static String get appRoot {
    if (!kIsWeb) return webAppUrl;
    final base = Uri.base;
    final path = base.path.endsWith('/') ? base.path : base.path.substring(0, base.path.lastIndexOf('/') + 1);
    return '${base.scheme}://${base.authority}$path';
  }

  /// What the QR code holds: the form, opened in the web app.
  String get url => urlFor(token, root: appRoot);

  static String urlFor(String token, {required String root}) => '$root#/enquiry?t=$token';
}

/// A site a visitor may ask about.
class EnquirySite {
  final String id;
  final String name;
  final String location;

  const EnquirySite({required this.id, required this.name, this.location = ''});

  factory EnquirySite.fromJson(Map<String, dynamic> json) => EnquirySite(
    id: json['id'] as String,
    name: json['name'] as String,
    location: json['location'] as String? ?? '',
  );
}

/// What the enquiry form shows: the site it is for, or the sites to pick.
class EnquiryFormInfo {
  final String? siteId;
  final String siteName;

  /// Who will call the visitor back.
  final String contactName;
  final List<EnquirySite> sites;

  const EnquiryFormInfo({this.siteId, this.siteName = '', this.contactName = '', this.sites = const []});

  factory EnquiryFormInfo.fromJson(Map<String, dynamic> json) => EnquiryFormInfo(
    siteId: json['siteId'] as String?,
    siteName: json['siteName'] as String? ?? '',
    contactName: json['contactName'] as String? ?? '',
    sites: [
      for (final site in json['sites'] as List<dynamic>? ?? const []) EnquirySite.fromJson(site as Map<String, dynamic>),
    ],
  );
}

/// What a visitor sends from the enquiry form.
class EnquiryDetails {
  final String name;
  final String mobile;
  final String email;
  final String area;
  final String? siteId;
  final BookingType? interest;
  final double? budget;
  final WorkType? workType;
  final String workplace;
  final double? monthlyIncome;
  final bool? needsLoan;
  final String notes;

  const EnquiryDetails({
    required this.name,
    required this.mobile,
    this.email = '',
    this.area = '',
    this.siteId,
    this.interest,
    this.budget,
    this.workType,
    this.workplace = '',
    this.monthlyIncome,
    this.needsLoan,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'mobile': mobile,
    'email': email,
    'area': area,
    'siteId': siteId,
    'interest': interest?.name,
    'budgetPaise': budget == null ? null : toPaise(budget!),
    'workType': workType?.name,
    'workplace': workplace,
    'monthlyIncomePaise': monthlyIncome == null ? null : toPaise(monthlyIncome!),
    'needsLoan': needsLoan,
    'notes': notes,
  };
}
