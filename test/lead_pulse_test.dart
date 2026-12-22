import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate/models/lead.dart';
import 'package:real_estate/screens/dashboard/widgets/lead_pulse_panel.dart';
import 'package:real_estate/screens/dashboard/widgets/lead_reminders.dart';

void main() {
  final today = DateTime(2026, 12, 22);
  Lead lead(String id, LeadStatus status, {LeadSource source = LeadSource.walkIn, DateTime? next}) => Lead(
    id: id,
    name: 'Lead $id',
    mobile: '900000000$id',
    source: source,
    status: status,
    nextFollowUp: next,
    createdAt: DateTime(2026, 12, 1),
  );

  testWidgets('Lead Pulse counts up to today\'s reminders and open leads by stage, then settles', (tester) async {
    final leads = [
      lead('1', LeadStatus.newLead, source: LeadSource.qrCode),
      lead('2', LeadStatus.interested, next: DateTime(2026, 12, 20)),
      lead('3', LeadStatus.interested, next: DateTime(2026, 12, 18)),
      lead('4', LeadStatus.siteVisit, next: today),
      lead('5', LeadStatus.won),
    ];
    final reminders = LeadReminder.fromLeads(leads, today);
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LeadPulsePanel(reminders: reminders, leads: leads, onViewAll: () => opened = true),
          ),
        ),
      ),
    );

    // Numbers start at zero and count up.
    String text(String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;
    expect(text('lead-pulse-total'), '0');
    await tester.pumpAndSettle();

    expect(text('lead-pulse-total'), '4');
    expect(text('lead-pulse-qrEnquiry'), '1');
    expect(text('lead-pulse-overdue'), '2');
    expect(text('lead-pulse-dueToday'), '1');
    expect(text('lead-pulse-stage-newLead'), '1');
    expect(text('lead-pulse-stage-interested'), '2');
    expect(text('lead-pulse-stage-siteVisit'), '1');
    expect(find.text('4 open leads'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lead-pulse-all')));
    expect(opened, isTrue);
  });
}
