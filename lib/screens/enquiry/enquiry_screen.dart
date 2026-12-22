import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/repositories/lead_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../../models/enquiry.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_text_field.dart';
import '../../models/lead.dart';
import '../leads/widgets/work_income_fields.dart';

/// EnquiryScreen is the page a visitor's phone opens on scanning an
/// enquiry QR code. No sign-in: they fill in their details and send them,
/// and the Sales Executive who made the code gets a new lead to call.
class EnquiryScreen extends StatefulWidget {
  final String token;
  final EnquiryRepository? repository;

  const EnquiryScreen({super.key, required this.token, this.repository});

  @override
  State<EnquiryScreen> createState() => _EnquiryScreenState();
}

class _EnquiryScreenState extends State<EnquiryScreen> {
  late final EnquiryRepository _repository = widget.repository ?? EnquiryRepository();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _area = TextEditingController();
  final _budget = TextEditingController();
  final _notes = TextEditingController();
  final _workplace = TextEditingController();
  final _income = TextEditingController();
  WorkType? _workType;
  bool? _needsLoan;

  EnquiryFormInfo? _info;
  String? _problem;
  bool _sending = false;

  /// Set once sent: who will call them back.
  String? _sentTo;

  /// '' while no site is chosen.
  String _siteId = '';
  BookingType? _interest;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _mobile, _email, _area, _budget, _notes, _workplace, _income]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _problem = null);
    try {
      final info = await _repository.fetchForm(widget.token);
      if (mounted) setState(() => _info = info);
    } on ApiException catch (error) {
      if (mounted) setState(() => _problem = error.message);
    }
  }

  Future<void> _send() async {
    if (_sending || !_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      final contact = await _repository.submit(
        widget.token,
        EnquiryDetails(
          name: _name.text.trim(),
          mobile: _mobile.text.trim(),
          email: _email.text.trim(),
          area: _area.text.trim(),
          siteId: _siteId.isEmpty ? null : _siteId,
          interest: _interest,
          budget: MoneyText.parse(_budget.text),
          workType: _workType,
          workplace: _workplace.text.trim(),
          monthlyIncome: MoneyText.parse(_income.text),
          needsLoan: _needsLoan,
          notes: _notes.text.trim(),
        ),
      );
      if (mounted) setState(() => _sentTo = contact);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.lightTheme,
      child: Scaffold(
        backgroundColor: AppColors.mint,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                  decoration: BoxDecoration(
                    color: AppColors.pureWhite,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 24)],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Brand(siteName: _info?.siteName ?? ''),
                      const SizedBox(height: 18),
                      ..._body(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    final problem = _problem;
    if (problem != null) {
      return [
        _Message(
          key: const ValueKey('enquiry-problem'),
          icon: Icons.link_off_rounded,
          color: AppColors.error,
          text: problem,
        ),
        if (problem == ApiException.unreachable.message) ...[
          const SizedBox(height: 14),
          AppButton.outline(text: 'Try Again', onPressed: _load),
        ],
      ];
    }
    final info = _info;
    if (info == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final sentTo = _sentTo;
    if (sentTo != null) {
      return [
        _Message(
          key: const ValueKey('enquiry-thanks'),
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          text:
              'Thank you, ${_name.text.trim()}! We have your details'
              '${sentTo.isEmpty ? '' : ', and $sentTo from our team'} will call you soon.',
        ),
      ];
    }

    return [
      Text(
        'Share your details and we will call you back.',
        style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondaryLight),
      ),
      const SizedBox(height: 16),
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              key: const ValueKey('enquiry-name'),
              controller: _name,
              label: 'Your Name',
              hintText: 'e.g. Suresh Babu',
              prefixIcon: const Icon(Icons.person_outline_rounded),
              validator: (v) => (v?.trim() ?? '').isEmpty ? 'Please enter your name.' : null,
            ),
            AppTextField(
              key: const ValueKey('enquiry-mobile'),
              controller: _mobile,
              label: 'Mobile',
              hintText: 'e.g. 98480 12345',
              keyboardType: TextInputType.phone,
              prefixIcon: const Icon(Icons.phone_iphone_rounded),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                final ok = digits.length == 10 || (digits.length == 12 && digits.startsWith('91'));
                return ok ? null : 'Enter a 10-digit mobile number.';
              },
            ),
            AppTextField(
              key: const ValueKey('enquiry-email'),
              controller: _email,
              label: 'Email (optional)',
              keyboardType: TextInputType.emailAddress,
              prefixIcon: const Icon(Icons.mail_outline_rounded),
              validator: (v) {
                final email = v?.trim() ?? '';
                return email.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                    ? null
                    : 'Enter a valid email, or leave it empty.';
              },
            ),
            AppTextField(
              key: const ValueKey('enquiry-area'),
              controller: _area,
              label: 'Where do you live? (optional)',
              hintText: 'Area / City',
              prefixIcon: const Icon(Icons.location_on_outlined),
            ),
            if (info.siteId == null && info.sites.isNotEmpty)
              AppDropdown<String>(
                key: const ValueKey('enquiry-site'),
                label: 'Interested Site (optional)',
                value: _siteId,
                prefixIcon: const Icon(Icons.domain_outlined),
                items: [
                  const AppDropdownOption(value: '', title: 'Not decided yet'),
                  for (final site in info.sites)
                    AppDropdownOption(value: site.id, title: site.name, subtitle: site.location),
                ],
                onChanged: (id) => setState(() => _siteId = id ?? ''),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Looking for',
                style: AppTypography.labelMedium.copyWith(
                  color: AppColors.textSecondaryLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in const [
                    (null, 'Not sure yet'),
                    (BookingType.withoutConstruction, 'Plot only'),
                    (BookingType.withConstruction, 'Plot + House'),
                  ])
                    ChoiceChip(
                      key: ValueKey('enquiry-interest-${value?.name ?? 'none'}'),
                      label: Text(label),
                      selected: value == _interest,
                      onSelected: (_) => setState(() => _interest = value),
                      selectedColor: AppColors.mint,
                      showCheckmark: false,
                      side: BorderSide(color: value == _interest ? AppColors.primary : AppColors.lightBorder),
                      labelStyle: AppTypography.bodySmall.copyWith(
                        color: value == _interest ? AppColors.brandDeep : AppColors.textSecondaryLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            AppTextField(
              key: const ValueKey('enquiry-budget'),
              controller: _budget,
              label: 'Budget in ₹ (optional)',
              hintText: 'e.g. 25,00,000',
              keyboardType: TextInputType.number,
              prefixIcon: const Icon(Icons.currency_rupee_rounded),
              validator: (v) => (v?.trim() ?? '').isEmpty || MoneyText.parse(v) != null ? null : 'Enter an amount.',
            ),
            WorkIncomeFields(
              keyPrefix: 'enquiry',
              visitor: true,
              workType: _workType,
              onWorkTypeChanged: (type) => setState(() => _workType = type),
              workplace: _workplace,
              income: _income,
              needsLoan: _needsLoan,
              onNeedsLoanChanged: (value) => setState(() => _needsLoan = value),
            ),
            AppTextField(
              key: const ValueKey('enquiry-notes'),
              controller: _notes,
              label: 'Anything else? (optional)',
              hintText: 'Plot size, facing, best time to call…',
              maxLines: 3,
              prefixIcon: const Icon(Icons.sticky_note_2_outlined),
            ),
            const SizedBox(height: 4),
            AppButton.primary(
              key: const ValueKey('enquiry-submit'),
              text: 'Send My Details',
              isLoading: _sending,
              gradient: AppColors.brandGradient,
              onPressed: _send,
            ),
          ],
        ),
      ),
    ];
  }
}

/// The company name, and the site when the code is for one.
class _Brand extends StatelessWidget {
  final String siteName;

  const _Brand({required this.siteName});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.home_work_rounded, color: AppColors.pureWhite),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Kaira Properties', style: AppTypography.displaySmall.copyWith(color: AppColors.textPrimaryLight)),
              Text(
                siteName.isEmpty ? 'Plot enquiry' : 'Enquiry for $siteName',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Message({super.key, required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(icon, size: 56, color: color),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.bodyLarge.copyWith(color: AppColors.textPrimaryLight),
          ),
        ],
      ),
    );
  }
}
