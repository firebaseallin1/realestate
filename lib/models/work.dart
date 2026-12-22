import 'package:flutter/material.dart';

/// How the person earns, to judge budget and loan eligibility.
enum WorkType {
  salaried('Salaried', Icons.badge_outlined),
  selfEmployed('Self-employed', Icons.storefront_outlined),
  business('Business Owner', Icons.business_center_outlined),
  government('Government Job', Icons.account_balance_outlined),
  professional('Professional (Doctor, CA…)', Icons.medical_services_outlined),
  nri('NRI', Icons.flight_outlined),
  retired('Retired', Icons.elderly_outlined),
  other('Other', Icons.work_outline_rounded);

  const WorkType(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// How long a needsLoan value reads.
String loanLabel(bool? needsLoan) => switch (needsLoan) {
  true => 'Needs a home loan',
  false => 'Own funds',
  null => 'Not sure yet',
};
