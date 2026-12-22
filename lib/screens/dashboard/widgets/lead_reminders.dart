import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../models/lead.dart';
import 'dashboard_panel.dart';

/// Why a lead needs attention today.
enum LeadReminderKind {
  qrEnquiry('New QR enquiry', Icons.qr_code_2_rounded),
  overdue('Follow-up overdue', Icons.event_busy_outlined),
  dueToday('Follow up today', Icons.phone_in_talk_outlined);

  const LeadReminderKind(this.title, this.icon);

  final String title;
  final IconData icon;

  /// The brand colour follows the theme, so it is looked up each time.
  Color get color => switch (this) {
    qrEnquiry => AppColors.primaryBright,
    overdue => AppColors.error,
    dueToday => AppColors.accentGold,
  };
}

/// LeadReminder is one lead to act on today and why.
class LeadReminder {
  final Lead lead;
  final LeadReminderKind kind;

  const LeadReminder(this.lead, this.kind);

  /// Stays the same while the reminder holds, so it can be marked read.
  String get id {
    final next = lead.nextFollowUp;
    final day = next == null ? '' : '-${next.year}${next.month}${next.day}';
    return '${kind.name}-${lead.id}$day';
  }

  /// e.g. "Suresh Babu · 9848011111 · Kaira Green Meadows".
  String get message {
    final next = lead.nextFollowUp;
    return [
      lead.name,
      lead.mobile,
      if (lead.siteName.isNotEmpty) lead.siteName,
      if (kind == LeadReminderKind.overdue && next != null) 'was due ${DateText.shortDate(next)}',
    ].join(' · ');
  }

  /// One reminder per open lead, most urgent first: QR enquiries nobody has
  /// contacted yet, then overdue follow-ups (oldest first), then today's.
  static List<LeadReminder> fromLeads(Iterable<Lead> leads, DateTime today) {
    final qr = <LeadReminder>[];
    final overdue = <LeadReminder>[];
    final due = <LeadReminder>[];
    for (final lead in leads) {
      if (lead.status.isClosed) continue;
      if (isNewQrEnquiry(lead)) {
        qr.add(LeadReminder(lead, LeadReminderKind.qrEnquiry));
      } else if (lead.isOverdue(today)) {
        overdue.add(LeadReminder(lead, LeadReminderKind.overdue));
      } else if (lead.isDueOn(today)) {
        due.add(LeadReminder(lead, LeadReminderKind.dueToday));
      }
    }
    qr.sort((a, b) => b.lead.createdAt.compareTo(a.lead.createdAt));
    overdue.sort((a, b) => a.lead.nextFollowUp!.compareTo(b.lead.nextFollowUp!));
    return [...qr, ...overdue, ...due];
  }

  /// Sent from the enquiry QR code and not yet followed up.
  static bool isNewQrEnquiry(Lead lead) =>
      lead.source == LeadSource.qrCode && lead.status == LeadStatus.newLead && lead.followUps.isEmpty;
}

/// LeadRemindersPanel is the dashboard card listing today's lead
/// reminders. It shows nothing when there are none.
class LeadRemindersPanel extends StatelessWidget {
  final List<LeadReminder> reminders;
  final ValueChanged<Lead> onOpenLead;
  final VoidCallback onViewAll;

  /// How many to list before "View all".
  static const shownCount = 5;

  const LeadRemindersPanel({super.key, required this.reminders, required this.onOpenLead, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    if (reminders.isEmpty) return const SizedBox.shrink();
    int count(LeadReminderKind kind) => reminders.where((r) => r.kind == kind).length;
    final qr = count(LeadReminderKind.qrEnquiry);
    final overdue = count(LeadReminderKind.overdue);
    final today = count(LeadReminderKind.dueToday);
    final summary = [
      if (qr > 0) '$qr new QR ${qr == 1 ? 'enquiry' : 'enquiries'}',
      if (overdue > 0) '$overdue overdue',
      if (today > 0) '$today due today',
    ].join(' · ');
    final shown = reminders.take(shownCount).toList();

    return DashboardPanel(
      key: const ValueKey('lead-reminders'),
      title: "Today's Follow-ups",
      subtitle: summary,
      trailing: TextButton(
        key: const ValueKey('lead-reminders-all'),
        onPressed: onViewAll,
        child: Text(
          reminders.length > shownCount ? 'View all ${reminders.length}' : 'View leads',
          style: AppTypography.bodySmall.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(height: 14, color: AppColors.lightBorder),
            _ReminderRow(reminder: shown[i], onTap: () => onOpenLead(shown[i].lead)),
          ],
        ],
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  final LeadReminder reminder;
  final VoidCallback onTap;

  const _ReminderRow({required this.reminder, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final kind = reminder.kind;
    return InkWell(
      key: ValueKey('lead-reminder-${reminder.lead.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: kind.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(kind.icon, size: 18, color: kind.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reminder.lead.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleSmall.copyWith(color: AppColors.textPrimaryLight),
                  ),
                  Text(
                    [
                      kind.title,
                      reminder.lead.mobile,
                      if (reminder.lead.siteName.isNotEmpty) reminder.lead.siteName,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(color: kind.color, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMutedLight),
          ],
        ),
      ),
    );
  }
}
