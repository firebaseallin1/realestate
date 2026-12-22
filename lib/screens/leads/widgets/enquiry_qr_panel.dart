import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/api/api_client.dart';
import '../../../core/controllers/lead_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../models/enquiry.dart';
import '../../../models/site.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_form_sheet.dart';
import '../../../widgets/app_form_shell.dart';

/// EnquiryQrPanel shows the user's enquiry QR code, to put on a site board
/// or show a visitor. Whoever scans it fills in their own details on their
/// phone, and they arrive here as a new lead to follow up. A code works for
/// 7 days; making a new one stops the old.
class EnquiryQrPanel extends StatefulWidget {
  final LeadController controller;
  final List<Site> sites;

  const EnquiryQrPanel({super.key, required this.controller, required this.sites});

  @override
  State<EnquiryQrPanel> createState() => _EnquiryQrPanelState();
}

class _EnquiryQrPanelState extends State<EnquiryQrPanel> {
  bool _loading = true;
  String? _problem;
  EnquiryLink? _link;

  /// '' for any site, the visitor choosing.
  String _siteId = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final link = await widget.controller.enquiryLink();
      if (!mounted) return;
      setState(() {
        _link = link;
        _siteId = link?.siteId ?? '';
        _loading = false;
      });
    } catch (error) {
      debugPrint('Could not load the enquiry QR code: $error');
      if (!mounted) return;
      setState(() {
        _problem = error is ApiException ? error.message : 'Could not load your QR code. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final site = widget.sites.where((s) => s.id == _siteId).firstOrNull;
    EnquiryLink? made;
    final saved = await runSave(context, () async {
      made = await widget.controller.newEnquiryLink(siteId: site?.id, siteName: site?.name ?? '');
    });
    if (saved && mounted) setState(() => _link = made);
  }

  Future<void> _stop() async {
    final saved = await runSave(context, widget.controller.stopEnquiryLink);
    if (saved && mounted) setState(() => _link = null);
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showAppMessage(context, 'Link copied. Share it on WhatsApp or SMS.');
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    final siteChanged = link != null && (link.siteId ?? '') != _siteId;

    return AppFormFrame(
      header: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.qr_code_2_rounded, color: AppColors.pureWhite),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Enquiry QR Code', style: AppTypography.displaySmall.copyWith(color: AppColors.textPrimaryLight)),
                Text(
                  'Visitors scan it and fill in their own details',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, color: AppColors.textSecondaryLight),
          ),
        ],
      ),
      footer: _loading || _problem != null
          ? null
          : Row(
              children: [
                Expanded(
                  child: link == null
                      ? AppButton.outline(text: 'Cancel', onPressed: () => Navigator.of(context).pop())
                      : AppButton.outline(key: const ValueKey('enquiry-stop'), text: 'Stop QR', onPressed: _stop),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.primary(
                    key: const ValueKey('enquiry-create'),
                    text: link == null ? 'Create QR Code' : 'New QR Code',
                    gradient: AppColors.brandGradient,
                    onPressed: _create,
                  ),
                ),
              ],
            ),
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_problem != null) ...[
          _Note(icon: Icons.cloud_off_rounded, text: _problem!, color: AppColors.error),
          AppButton.outline(text: 'Try Again', onPressed: _load),
        ] else ...[
          AppDropdown<String>(
            key: const ValueKey('enquiry-site'),
            label: 'Site on the QR',
            value: _siteId,
            prefixIcon: const Icon(Icons.domain_outlined),
            items: [
              const AppDropdownOption(value: '', title: 'Any site', subtitle: 'The visitor picks one'),
              for (final site in widget.sites)
                AppDropdownOption(value: site.id, title: site.name, subtitle: site.location),
            ],
            onChanged: (id) => setState(() => _siteId = id ?? ''),
          ),
          if (link == null)
            const _Note(
              icon: Icons.info_outline_rounded,
              text:
                  'Make a QR code for a site board, a brochure or the office desk. '
                  'Each enquiry arrives here as a new lead for you, to call the same day. '
                  'The code works for 7 days.',
            )
          else ...[
            if (siteChanged)
              const _Note(
                icon: Icons.swap_horiz_rounded,
                text: 'Tap New QR Code to make one for this site. The current code will stop working.',
                color: AppColors.accentGold,
              ),
            Center(
              child: Container(
                key: const ValueKey('enquiry-qr'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: QrImageView(
                  data: link.url,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.brandDeep),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.brandDeep,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              link.siteName.isEmpty ? 'For any site' : 'For ${link.siteName}',
              textAlign: TextAlign.center,
              style: AppTypography.bodyLarge.copyWith(color: AppColors.textPrimaryLight, fontWeight: FontWeight.w700),
            ),
            Text(
              'Works until ${DateText.shortDate(link.expiresAt)} · '
              '${link.received == 1 ? '1 enquiry' : '${link.received} enquiries'} so far',
              key: const ValueKey('enquiry-expiry'),
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: AppColors.lightSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      link.url,
                      key: const ValueKey('enquiry-url'),
                      maxLines: 1,
                      style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondaryLight),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('enquiry-copy'),
                    tooltip: 'Copy link',
                    onPressed: () => _copy(link.url),
                    icon: Icon(Icons.copy_rounded, size: 20, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ],
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const _Note({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? AppColors.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondaryLight)),
          ),
        ],
      ),
    );
  }
}
