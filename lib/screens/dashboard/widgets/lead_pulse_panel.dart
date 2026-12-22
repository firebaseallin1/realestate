import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/lead.dart';
import 'dashboard_panel.dart';
import 'lead_reminders.dart';

/// LeadPulsePanel sits beside Today's Follow-ups: a ring that fills in with
/// today's reminders by kind, numbers that count up, a few beats on the
/// overdue dot, and bars for where open leads stand. It animates when it
/// first shows and again when the counts change.
class LeadPulsePanel extends StatefulWidget {
  final List<LeadReminder> reminders;

  /// Every lead the user sees; open ones fill the stage bars.
  final List<Lead> leads;
  final VoidCallback onViewAll;

  const LeadPulsePanel({
    super.key,
    required this.reminders,
    required this.leads,
    required this.onViewAll,
  });

  /// The stages an open lead can be at.
  static const openStages = [
    LeadStatus.newLead,
    LeadStatus.contacted,
    LeadStatus.interested,
    LeadStatus.siteVisit,
    LeadStatus.negotiation,
  ];

  @override
  State<LeadPulsePanel> createState() => _LeadPulsePanelState();
}

class _LeadPulsePanelState extends State<LeadPulsePanel>
    with TickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  // Beats a few times, then rests, so it draws the eye without nagging.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(LeadPulsePanel old) {
    super.didUpdateWidget(old);
    if (_signature(old) != _signature(widget)) _play();
  }

  String _signature(LeadPulsePanel w) =>
      '${[for (final k in LeadReminderKind.values) w.reminders.where((r) => r.kind == k).length]}'
      '${w.leads.where((l) => !l.status.isClosed).length}';

  void _play() {
    _grow.forward(from: 0);
    _pulse
      ..reset()
      ..repeat(reverse: true, count: 6);
  }

  @override
  void dispose() {
    _grow.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final counts = {
      for (final kind in LeadReminderKind.values)
        kind: widget.reminders.where((r) => r.kind == kind).length,
    };
    final open = widget.leads.where((l) => !l.status.isClosed).toList();
    final byStage = {
      for (final s in LeadPulsePanel.openStages)
        s: open.where((l) => l.status == s).length,
    };
    final most = byStage.values.fold(0, math.max);

    return DashboardPanel(
      key: const ValueKey('lead-pulse'),
      title: 'Lead Pulse',
      subtitle: '${open.length} open ${open.length == 1 ? 'lead' : 'leads'}',
      child: AnimatedBuilder(
        animation: Listenable.merge([_grow, _pulse]),
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_grow.value);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 116,
                    height: 116,
                    child: CustomPaint(
                      painter: _RingPainter(
                        parts: [
                          for (final k in LeadReminderKind.values)
                            (counts[k]!.toDouble(), k.color),
                        ],
                        progress: t,
                        track: AppColors.lightSurfaceVariant,
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${(widget.reminders.length * t).round()}',
                              key: const ValueKey('lead-pulse-total'),
                              style: AppTypography.titleLarge.copyWith(
                                fontSize: 28,
                                color: AppColors.textPrimaryLight,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'to act on',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.textMutedLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final kind in LeadReminderKind.values)
                          _legend(
                            kind,
                            (counts[kind]! * t).round(),
                            beat:
                                kind == LeadReminderKind.overdue &&
                                counts[kind]! > 0,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'WHERE OPEN LEADS STAND',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondaryLight,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < LeadPulsePanel.openStages.length; i++)
                _bar(
                  LeadPulsePanel.openStages[i],
                  byStage[LeadPulsePanel.openStages[i]]!,
                  most,
                  // Each bar starts a little after the one above.
                  Curves.easeOutCubic.transform(
                    ((_grow.value - i * 0.08) / 0.6).clamp(0, 1),
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey('lead-pulse-all'),
                  onPressed: widget.onViewAll,
                  child: Text(
                    'Open leads',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _legend(LeadReminderKind kind, int count, {required bool beat}) {
    final glow = beat ? _pulse.value : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: kind.color,
              shape: BoxShape.circle,
              boxShadow: [
                if (glow > 0)
                  BoxShadow(
                    color: kind.color.withValues(alpha: 0.5 * glow),
                    blurRadius: 4 + 6 * glow,
                    spreadRadius: 3 * glow,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              switch (kind) {
                LeadReminderKind.qrEnquiry => 'New QR',
                LeadReminderKind.overdue => 'Overdue',
                LeadReminderKind.dueToday => 'Due today',
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondaryLight,
              ),
            ),
          ),
          Text(
            '$count',
            key: ValueKey('lead-pulse-${kind.name}'),
            style: AppTypography.titleSmall.copyWith(
              color: kind.color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(LeadStatus stage, int count, int most, double t) {
    final share = most == 0 ? 0.0 : count / most;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(
              stage.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondaryLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(color: AppColors.lightSurfaceVariant),
                    ),
                    FractionallySizedBox(
                      widthFactor: share * t,
                      heightFactor: 1,
                      child: ColoredBox(color: stage.color),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '${(count * t).round()}',
              key: ValueKey('lead-pulse-stage-${stage.name}'),
              textAlign: TextAlign.right,
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimaryLight,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws a ring split into coloured arcs by [parts], swept to [progress].
class _RingPainter extends CustomPainter {
  final List<(double, Color)> parts;
  final double progress;
  final Color track;

  _RingPainter({
    required this.parts,
    required this.progress,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(arc, 0, math.pi * 2, false, paint..color = track);

    final total = parts.fold(0.0, (sum, p) => sum + p.$1);
    if (total == 0) return;
    // A small gap between arcs, when there is more than one.
    final filled = parts.where((p) => p.$1 > 0).length;
    final gap = filled > 1 ? 0.06 : 0.0;
    var start = -math.pi / 2;
    final sweepAll = math.pi * 2 * progress;
    for (final (value, color) in parts) {
      if (value == 0) continue;
      final sweep = sweepAll * value / total;
      canvas.drawArc(
        arc,
        start + gap / 2,
        math.max(0, sweep - gap),
        false,
        paint..color = color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.parts != parts || old.track != track;
}
