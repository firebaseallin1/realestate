import 'package:flutter/material.dart';

import '../../../core/controllers/construction_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/app_user.dart';
import '../../../models/construction.dart';
import '../../../models/labour.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_form_sheet.dart';
import '../../../widgets/list_table_switcher.dart';
import '../../booking/widgets/booking_widgets.dart';
import '../../dashboard/widgets/dashboard_panel.dart';
import '../../dashboard/widgets/dashboard_stats.dart';
import '../../dashboard/widgets/report_table.dart';
import '../widgets/labour_forms.dart';

/// AttendanceSection marks who worked on a site each day: in-house workers
/// present, and contractor crews with their members and the day's amount.
/// The houses worked on share the day's cost. Site Incharges mark their own
/// houses; wages are paid from Workers & Contractors.
class AttendanceSection extends StatefulWidget {
  final ConstructionController controller;
  final AppUser user;
  final bool wide;

  const AttendanceSection({super.key, required this.controller, required this.user, required this.wide});

  @override
  State<AttendanceSection> createState() => _AttendanceSectionState();
}

class _AttendanceSectionState extends State<AttendanceSection> {
  String? _siteId;

  ConstructionController get _controller => widget.controller;
  LabourBooks get _books => _controller.labour;

  /// Houses on [siteId] this user works on, by plot.
  List<ConstructionProject> _housesOn(String siteId) => [
    for (final p in _controller.projectsFor(widget.user))
      if (p.booking.siteId == siteId) p,
  ]..sort((a, b) => a.booking.plotNumber.compareTo(b.booking.plotNumber));

  /// Whether this user may change [sheet]: managers any, an incharge only
  /// sheets for their own houses.
  bool _canChange(AttendanceSheet sheet) {
    if (widget.user.role != UserRole.siteIncharge) return true;
    final mine = {for (final p in _controller.projectsFor(widget.user)) p.id};
    return sheet.houses.every((h) => mine.contains(h.bookingId));
  }

  Future<void> _mark(({String id, String name}) site, [AttendanceSheet? sheet]) {
    return showAppForm(
      context,
      AttendanceForm(
        books: _books,
        siteName: site.name,
        houses: _housesOn(site.id),
        sheet: sheet,
        onSubmit: (request) async {
          final saved = await runSave(
            context,
            () => _controller.saveAttendance(
              sheet?.id,
              siteId: site.id,
              date: request.date,
              bookingIds: request.bookingIds,
              workerIds: request.workerIds,
              crews: request.crews,
              note: request.note,
              markedBy: widget.user.name,
            ),
          );
          if (!saved || !mounted) return;
          Navigator.of(context).pop();
          showAppMessage(context, 'Attendance saved for ${DateText.shortDate(request.date)}.');
        },
      ),
    );
  }

  Future<void> _delete(AttendanceSheet sheet) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: AppTheme.lightTheme,
        child: AlertDialog(
          backgroundColor: AppColors.pureWhite,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Remove attendance?', style: AppTypography.titleLarge.copyWith(color: AppColors.textPrimaryLight)),
          content: Text(
            'The ${DateText.shortDate(sheet.date)} attendance (${MoneyText.full(sheet.total)}) will be removed '
            'from the houses and from what the workers earned.',
            style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondaryLight),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            TextButton(
              key: const ValueKey('attendance-remove-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Remove'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!await runSave(context, () => _controller.deleteAttendance(sheet.id)) || !mounted) return;
    showAppMessage(context, 'Attendance removed.');
  }

  @override
  Widget build(BuildContext context) {
    final sites = _controller.labourSites(widget.user);
    if (sites.isEmpty) {
      return EmptyNote(
        icon: Icons.how_to_reg_outlined,
        text: widget.user.role == UserRole.siteIncharge
            ? 'No houses are assigned to you yet. Your Site Manager assigns them.'
            : 'No construction yet. Attendance is marked on sites with houses being built.',
      );
    }
    final site = sites.where((s) => s.id == _siteId).firstOrNull ?? sites.first;
    final sheets = _books.sheetsOf(site.id);
    final now = DateTime.now();
    final thisMonth = sheets.where((s) => s.date.year == now.year && s.date.month == now.month).toList();
    final wide = widget.wide;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          decoration: BoxDecoration(
            color: AppColors.pureWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.lightBorder),
          ),
          child: AppDropdown<String>(
            key: const ValueKey('attendance-site'),
            label: 'Site',
            value: site.id,
            prefixIcon: const Icon(Icons.domain_outlined),
            items: [
              for (final s in sites)
                AppDropdownOption(value: s.id, title: s.name, subtitle: '${_housesOn(s.id).length} houses being built'),
            ],
            onChanged: (id) => setState(() => _siteId = id),
          ),
        ),
        const SizedBox(height: 12),
        StatCardGrid(
          columns: wide ? 4 : 2,
          cards: [
            StatCard(
              icon: Icons.today_outlined,
              color: AppColors.primary,
              label: 'Days Marked',
              value: '${sheets.map((s) => DateText.shortDate(s.date)).toSet().length}',
              caption: '${thisMonth.length} sheets this month',
            ),
            StatCard(
              icon: Icons.groups_2_outlined,
              color: AppColors.accentGold,
              label: 'Man-days',
              value: '${sheets.fold<int>(0, (sum, s) => sum + s.headcount)}',
              caption: 'Workers and crew members',
            ),
            StatCard(
              icon: Icons.calendar_month_outlined,
              color: AppColors.success,
              label: 'This Month',
              value: MoneyText.short(thisMonth.fold(0, (sum, s) => sum + s.total)),
              caption: 'Labour on this site',
            ),
            StatCard(
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.error,
              label: 'All Labour',
              value: MoneyText.short(sheets.fold(0, (sum, s) => sum + s.total)),
              caption: 'Shared by the houses worked on',
            ),
          ],
        ),
        SizedBox(height: wide ? 16 : 12),
        DashboardPanel(
          title: 'Attendance',
          subtitle: '${site.name} · newest first',
          child: ListTableSwitcher(
            id: 'attendance',
            leading: Align(
              alignment: Alignment.centerRight,
              child: IntrinsicWidth(
                child: AppButton.primary(
                  key: const ValueKey('mark-attendance'),
                  text: 'Mark Attendance',
                  width: null,
                  height: 40,
                  icon: const Icon(Icons.how_to_reg_rounded, color: AppColors.pureWhite, size: 18),
                  onPressed: () => _mark(site),
                ),
              ),
            ),
            empty: sheets.isEmpty
                ? const EmptyNote(icon: Icons.how_to_reg_outlined, text: "No attendance yet. Mark today's.")
                : null,
            list: (_) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final sheet in sheets) _card(site, sheet)],
            ),
            table: (_) => ReportTable(
              minWidth: 1100,
              columns: const [
                ReportColumn('Date', flex: 0.9),
                ReportColumn('Workers', flex: 2),
                ReportColumn('Contractors', flex: 1.6),
                ReportColumn('Houses', flex: 1.3),
                ReportColumn('Total', flex: 0.9, numeric: true),
                ReportColumn('Marked By', flex: 1),
                ReportColumn('', flex: 0.8, numeric: true),
              ],
              rowKeys: [for (final s in sheets) ValueKey('attendance-row-${s.id}')],
              rows: [
                for (final s in sheets)
                  [
                    ReportTable.text(DateText.shortDate(s.date), bold: true),
                    ReportTable.text(s.workers.isEmpty ? ReportTable.blank : s.workers.map((w) => w.name).join(', ')),
                    ReportTable.text(
                      s.crews.isEmpty ? ReportTable.blank : s.crews.map((c) => '${c.name} (${c.members})').join(', '),
                    ),
                    ReportTable.text(s.houses.map((h) => 'Plot ${h.plotNumber}').join(', ')),
                    ReportTable.text(MoneyText.full(s.total), bold: true),
                    ReportTable.text(s.markedBy),
                    FittedBox(fit: BoxFit.scaleDown, child: _actions(site, s)),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions(({String id, String name}) site, AttendanceSheet sheet, {double size = 18}) {
    final canChange = _canChange(sheet);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('attendance-edit-${sheet.id}'),
          tooltip: 'Change',
          onPressed: canChange ? () => _mark(site, sheet) : null,
          icon: Icon(Icons.edit_outlined, size: size, color: canChange ? AppColors.primary : null),
        ),
        IconButton(
          key: ValueKey('attendance-delete-${sheet.id}'),
          tooltip: 'Remove',
          onPressed: canChange ? () => _delete(sheet) : null,
          icon: Icon(Icons.delete_outline_rounded, size: size, color: canChange ? AppColors.error : null),
        ),
      ],
    );
  }

  Widget _card(({String id, String name}) site, AttendanceSheet sheet) {
    final caption = AppTypography.caption.copyWith(color: AppColors.textSecondaryLight);
    return Container(
      key: ValueKey('attendance-${sheet.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.event_rounded, size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                DateText.shortDate(sheet.date),
                style: AppTypography.bodySmall.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('${sheet.headcount} people', style: caption)),
              Text(
                MoneyText.full(sheet.total),
                style: AppTypography.bodyMedium.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 4),
            ],
          ),
          const SizedBox(height: 8),
          if (sheet.workers.isNotEmpty)
            Text(
              'Workers: ${sheet.workers.map((w) => w.name).join(', ')}',
              style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w600),
            ),
          for (final c in sheet.crews)
            Text(
              '${c.name}: ${c.members} members · ${MoneyText.full(c.amount)}',
              style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: 4),
          Text(
            [
              'Houses: ${sheet.houses.map((h) => 'Plot ${h.plotNumber}').join(', ')}',
              if (sheet.houses.length > 1) '${MoneyText.full(sheet.total / sheet.houses.length)} each',
            ].join(' · '),
            style: caption,
          ),
          if (sheet.note.isNotEmpty) Text(sheet.note, style: caption),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Marked by ${sheet.markedBy}',
                  style: AppTypography.caption.copyWith(color: AppColors.textMutedLight),
                ),
              ),
              _actions(site, sheet, size: 20),
            ],
          ),
        ],
      ),
    );
  }
}
