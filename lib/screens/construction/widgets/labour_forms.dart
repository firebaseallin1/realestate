import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/booking.dart';
import '../../../models/construction.dart';
import '../../../models/labour.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_form_shell.dart';
import '../../../widgets/app_text_field.dart';

String? _requiredText(String? v, String message) => (v?.trim() ?? '').isEmpty ? message : null;

TextStyle get _label => AppTypography.labelMedium.copyWith(color: AppColors.textSecondaryLight, fontWeight: FontWeight.w600);

/// LabourWorkerForm adds an in-house worker to the books, or edits [worker].
/// A new day amount counts from the next day marked.
class LabourWorkerForm extends StatefulWidget {
  final String newId;
  final LabourWorker? worker;
  final ValueChanged<LabourWorker> onSubmit;

  const LabourWorkerForm({super.key, required this.newId, this.worker, required this.onSubmit});

  @override
  State<LabourWorkerForm> createState() => _LabourWorkerFormState();
}

class _LabourWorkerFormState extends State<LabourWorkerForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.worker?.name);
  late final _wageController = TextEditingController(
    text: widget.worker == null ? '' : MoneyText.plain(widget.worker!.dailyWage),
  );
  late final _phoneController = TextEditingController(text: widget.worker?.phone);
  late WorkerTrade? _trade = widget.worker?.trade;
  late bool _active = widget.worker?.active ?? true;

  bool get _editing => widget.worker != null;

  @override
  void dispose() {
    _nameController.dispose();
    _wageController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      LabourWorker(
        id: widget.worker?.id ?? widget.newId,
        name: _nameController.text.trim(),
        trade: _trade!,
        dailyWage: MoneyText.parse(_wageController.text)!,
        phone: _phoneController.text.trim(),
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppFormShell(
      formKey: _formKey,
      icon: Icons.person_add_alt_1_rounded,
      title: _editing ? 'Edit Worker' : 'Add Worker',
      subtitle: _editing
          ? 'A new day amount counts from the next day marked'
          : 'In-house worker, paid the day amount for each day present',
      submitLabel: _editing ? 'Save Changes' : 'Add Worker',
      submitKey: const ValueKey('worker-submit'),
      onSubmit: _submit,
      children: [
        AppTextField(
          key: const ValueKey('worker-name'),
          controller: _nameController,
          label: 'Worker Name',
          hintText: 'Full name',
          prefixIcon: const Icon(Icons.badge_outlined),
          validator: (v) => _requiredText(v, 'Please enter a name.'),
        ),
        AppDropdown<WorkerTrade>(
          key: const ValueKey('worker-trade'),
          label: 'Trade',
          hint: 'Select trade',
          value: _trade,
          prefixIcon: const Icon(Icons.handyman_outlined),
          items: [for (final t in WorkerTrade.values) AppDropdownOption(value: t, title: t.label)],
          onChanged: (t) => setState(() => _trade = t),
          validator: (t) => t == null ? 'Please select a trade.' : null,
        ),
        AppTextField(
          key: const ValueKey('worker-wage'),
          controller: _wageController,
          label: 'Day Amount (₹)',
          hintText: 'e.g. 900',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: const Icon(Icons.currency_rupee_rounded),
          validator: (v) => (MoneyText.parse(v) ?? 0) <= 0 ? 'Enter the day amount.' : null,
        ),
        AppTextField(
          key: const ValueKey('worker-phone'),
          controller: _phoneController,
          label: 'Phone (optional)',
          hintText: 'Mobile number',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.phone_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
        if (_editing)
          SwitchListTile(
            key: const ValueKey('worker-active'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Working with us'),
            subtitle: const Text('Off keeps their record but they cannot be marked present'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
      ],
    );
  }
}

/// ContractorForm adds a labour contractor, or edits [contractor].
class ContractorForm extends StatefulWidget {
  final String newId;
  final Contractor? contractor;
  final ValueChanged<Contractor> onSubmit;

  const ContractorForm({super.key, required this.newId, this.contractor, required this.onSubmit});

  @override
  State<ContractorForm> createState() => _ContractorFormState();
}

class _ContractorFormState extends State<ContractorForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.contractor?.name);
  late final _workController = TextEditingController(text: widget.contractor?.work);
  late final _phoneController = TextEditingController(text: widget.contractor?.phone);
  late bool _active = widget.contractor?.active ?? true;

  bool get _editing => widget.contractor != null;

  @override
  void dispose() {
    _nameController.dispose();
    _workController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      Contractor(
        id: widget.contractor?.id ?? widget.newId,
        name: _nameController.text.trim(),
        work: _workController.text.trim(),
        phone: _phoneController.text.trim(),
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppFormShell(
      formKey: _formKey,
      icon: Icons.groups_2_outlined,
      title: _editing ? 'Edit Contractor' : 'Add Contractor',
      subtitle: 'Brings a crew; the amount is entered with each day\'s attendance',
      submitLabel: _editing ? 'Save Changes' : 'Add Contractor',
      submitKey: const ValueKey('contractor-submit'),
      onSubmit: _submit,
      children: [
        AppTextField(
          key: const ValueKey('contractor-name'),
          controller: _nameController,
          label: 'Contractor Name',
          hintText: 'e.g. Sri Ganesh Centering',
          prefixIcon: const Icon(Icons.badge_outlined),
          validator: (v) => _requiredText(v, 'Please enter a name.'),
        ),
        AppTextField(
          key: const ValueKey('contractor-work'),
          controller: _workController,
          label: 'Work (optional)',
          hintText: 'e.g. Centering, Masonry, Painting',
          prefixIcon: const Icon(Icons.handyman_outlined),
        ),
        AppTextField(
          key: const ValueKey('contractor-phone'),
          controller: _phoneController,
          label: 'Phone (optional)',
          hintText: 'Mobile number',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.phone_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
        if (_editing)
          SwitchListTile(
            key: const ValueKey('contractor-active'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Working with us'),
            subtitle: const Text('Off keeps their record but their crew cannot be marked'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
      ],
    );
  }
}

/// What [AttendanceForm] sends.
typedef AttendanceRequest = ({
  DateTime date,
  List<String> bookingIds,
  List<String> workerIds,
  List<Crew> crews,
  String note,
});

/// AttendanceForm marks who worked on a site on a day: in-house workers
/// present (each earns their day amount) and contractor crews (how many
/// came and the day's amount), and the houses worked on, which share the
/// cost equally. Pass [sheet] to change one already marked.
class AttendanceForm extends StatefulWidget {
  final LabourBooks books;
  final String siteName;
  final List<ConstructionProject> houses;
  final AttendanceSheet? sheet;
  final ValueChanged<AttendanceRequest> onSubmit;

  const AttendanceForm({
    super.key,
    required this.books,
    required this.siteName,
    required this.houses,
    this.sheet,
    required this.onSubmit,
  });

  @override
  State<AttendanceForm> createState() => _AttendanceFormState();
}

class _CrewRow {
  String? contractorId;
  final TextEditingController members;
  final TextEditingController amount;

  _CrewRow({this.contractorId, String members = '', String amount = ''})
    : members = TextEditingController(text: members),
      amount = TextEditingController(text: amount);

  void dispose() {
    members.dispose();
    amount.dispose();
  }
}

class _AttendanceFormState extends State<AttendanceForm> {
  final _formKey = GlobalKey<FormState>();
  late final _noteController = TextEditingController(text: widget.sheet?.note);
  late DateTime _date = widget.sheet?.date ?? DateTime.now();
  late final Set<String> _houses = widget.sheet != null
      ? {for (final h in widget.sheet!.houses) h.bookingId}
      : {for (final h in widget.houses) h.id};
  late final Set<String> _present = {for (final w in widget.sheet?.workers ?? const <PresentWorker>[]) w.workerId};
  late final List<_CrewRow> _crews = [
    for (final c in widget.sheet?.crews ?? const <Crew>[])
      _CrewRow(contractorId: c.contractorId, members: '${c.members}', amount: MoneyText.plain(c.amount)),
  ];
  bool _showErrors = false;

  LabourBooks get _books => widget.books;

  /// Workers who can be marked: those on the books, and anyone already on this sheet.
  List<LabourWorker> get _workers => [
    for (final w in _books.workers)
      if (w.active || _present.contains(w.id)) w,
  ];

  List<Contractor> _contractorsFor(_CrewRow row) => [
    for (final c in _books.contractors)
      if ((c.active || c.id == row.contractorId) &&
          (c.id == row.contractorId || !_crews.any((other) => other.contractorId == c.id)))
        c,
  ];

  @override
  void dispose() {
    _noteController.dispose();
    for (final row in _crews) {
      row.dispose();
    }
    super.dispose();
  }

  /// The day amount [workerId] earns on this sheet: kept if already on it.
  double _wageOf(String workerId) =>
      widget.sheet?.workers.where((w) => w.workerId == workerId).firstOrNull?.wage ??
      _books.workerById(workerId)?.dailyWage ??
      0;

  double get _workersTotal => _present.fold(0, (sum, id) => sum + _wageOf(id));
  double get _crewsTotal => _crews.fold(0, (sum, row) => sum + (MoneyText.parse(row.amount.text) ?? 0));

  bool get _nobody => _present.isEmpty && _crews.isEmpty;

  void _submit() {
    final valid = _formKey.currentState!.validate();
    setState(() => _showErrors = true);
    if (!valid || _houses.isEmpty || _nobody) return;
    widget.onSubmit((
      date: _date,
      // In the site's order, so the odd paisa goes the same way each time.
      bookingIds: [for (final h in widget.houses) if (_houses.contains(h.id)) h.id],
      workerIds: [for (final w in _workers) if (_present.contains(w.id)) w.id],
      crews: [
        for (final row in _crews)
          Crew(
            contractorId: row.contractorId!,
            name: _books.contractorById(row.contractorId!)?.name ?? '',
            members: int.parse(row.members.text.trim()),
            amount: MoneyText.parse(row.amount.text)!,
          ),
      ],
      note: _noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final workers = _workers;
    final total = _workersTotal + _crewsTotal;
    final headcount =
        _present.length + _crews.fold<int>(0, (sum, row) => sum + (int.tryParse(row.members.text.trim()) ?? 0));

    return AppFormShell(
      formKey: _formKey,
      icon: Icons.how_to_reg_rounded,
      title: widget.sheet == null ? 'Mark Attendance' : 'Change Attendance',
      subtitle: '${widget.siteName} · the day\'s cost is shared by the houses worked on',
      submitLabel: widget.sheet == null ? 'Save Attendance' : 'Save Changes',
      submitKey: const ValueKey('attendance-submit'),
      onSubmit: _submit,
      children: [
        AppDateField(label: 'Worked on', value: _date, onChanged: (d) => setState(() => _date = d)),

        // Houses
        Text('Houses Worked On (${_houses.length})', style: _label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final h in widget.houses)
              FilterChip(
                key: ValueKey('attendance-house-${h.id}'),
                label: Text('Plot ${h.booking.plotNumber} · ${h.booking.customer.name}'),
                selected: _houses.contains(h.id),
                selectedColor: AppColors.mint,
                checkmarkColor: AppColors.brandDeep,
                onSelected: (on) => setState(() => on ? _houses.add(h.id) : _houses.remove(h.id)),
              ),
          ],
        ),
        if (_showErrors && _houses.isEmpty) ...[
          const SizedBox(height: 6),
          Text('Select the houses worked on.', style: AppTypography.caption.copyWith(color: AppColors.error)),
        ],
        const SizedBox(height: 16),

        // In-house workers
        Row(
          children: [
            Expanded(child: Text('Workers Present (${_present.length})', style: _label)),
            if (workers.isNotEmpty)
              TextButton(
                key: const ValueKey('attendance-all-workers'),
                onPressed: () => setState(() {
                  final free = [for (final w in workers) if (_busyAt(w.id) == null) w.id];
                  _present.containsAll(free) ? _present.clear() : _present.addAll(free);
                }),
                child: Text(_present.length == workers.length ? 'Clear' : 'Select all'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (workers.isEmpty)
          Text(
            'No in-house workers yet. A Site Manager adds them in Workers & Contractors.',
            style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in workers)
                Builder(
                  builder: (context) {
                    final busy = _busyAt(w.id);
                    return FilterChip(
                      key: ValueKey('attendance-worker-${w.id}'),
                      label: Text(
                        busy == null
                            ? '${w.name} · ${w.trade.label} · ${MoneyText.full(_wageOf(w.id))}'
                            : '${w.name} · at ${busy.siteName}',
                      ),
                      tooltip: busy == null ? null : 'Already marked present at ${busy.siteName} on this day',
                      selected: _present.contains(w.id),
                      selectedColor: AppColors.mint,
                      checkmarkColor: AppColors.brandDeep,
                      onSelected: busy != null
                          ? null
                          : (on) => setState(() => on ? _present.add(w.id) : _present.remove(w.id)),
                    );
                  },
                ),
            ],
          ),
        const SizedBox(height: 16),

        // Contractor crews
        Row(
          children: [
            Expanded(child: Text('Contractors (${_crews.length})', style: _label)),
            TextButton.icon(
              key: const ValueKey('attendance-add-crew'),
              onPressed: _books.contractors.any((c) => c.active && !_crews.any((r) => r.contractorId == c.id))
                  ? () => setState(() => _crews.add(_CrewRow()))
                  : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Contractor'),
            ),
          ],
        ),
        if (_books.contractors.isEmpty)
          Text(
            'No contractors yet. A Site Manager adds them in Workers & Contractors.',
            style: AppTypography.bodySmall.copyWith(color: AppColors.textMutedLight),
          ),
        for (final (i, row) in _crews.indexed) _crewRow(i, row),
        if (_showErrors && _nobody) ...[
          const SizedBox(height: 6),
          Text(
            'Mark at least one worker or contractor present.',
            style: AppTypography.caption.copyWith(color: AppColors.error),
          ),
        ],
        const SizedBox(height: 12),
        AppTextField(
          key: const ValueKey('attendance-note'),
          controller: _noteController,
          label: 'Note (optional)',
          hintText: 'e.g. Roof slab concrete',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.sticky_note_2_outlined),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.mint.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Day's labour · $headcount people",
                      style: AppTypography.bodyMedium.copyWith(color: AppColors.brandDeep, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    MoneyText.full(total),
                    key: const ValueKey('attendance-total'),
                    style: AppTypography.titleMedium.copyWith(color: AppColors.brandDeep, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              if (_houses.length > 1)
                Text(
                  '${MoneyText.full(total / _houses.length)} to each of ${_houses.length} houses',
                  style: AppTypography.caption.copyWith(color: AppColors.textSecondaryLight),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The other sheet [workerId] is on that day, if any.
  AttendanceSheet? _busyAt(String workerId) =>
      _present.contains(workerId) ? null : _books.sheetWith(workerId, _date, exceptSheetId: widget.sheet?.id);

  Widget _crewRow(int index, _CrewRow row) {
    return Container(
      key: ValueKey('attendance-crew-$index'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.lightBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                AppDropdown<String>(
                  key: ValueKey('attendance-crew-contractor-$index'),
                  label: 'Contractor',
                  hint: 'Choose contractor',
                  value: row.contractorId,
                  prefixIcon: const Icon(Icons.groups_2_outlined),
                  items: [
                    for (final c in _contractorsFor(row))
                      AppDropdownOption(value: c.id, title: c.name, subtitle: c.work.isEmpty ? null : c.work),
                  ],
                  onChanged: (v) => setState(() => row.contractorId = v),
                  validator: (v) => v == null ? 'Choose the contractor.' : null,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        key: ValueKey('attendance-crew-members-$index'),
                        controller: row.members,
                        label: 'Total Members',
                        hintText: 'e.g. 6',
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        validator: (v) => (int.tryParse(v?.trim() ?? '') ?? 0) < 1 ? 'Enter members.' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        key: ValueKey('attendance-crew-amount-$index'),
                        controller: row.amount,
                        label: 'Day Amount (₹)',
                        hintText: 'e.g. 4800',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        validator: (v) => (MoneyText.parse(v) ?? 0) <= 0 ? 'Enter the amount.' : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('attendance-crew-remove-$index'),
            tooltip: 'Remove',
            onPressed: () => setState(() => _crews.removeAt(index).dispose()),
            icon: Icon(Icons.close_rounded, color: AppColors.textMutedLight),
          ),
        ],
      ),
    );
  }
}

/// LabourPaymentForm pays a worker's wages or a contractor, up to what is due.
class LabourPaymentForm extends StatefulWidget {
  final LabourKind kind;
  final String targetId;
  final String targetName;
  final double due;
  final String newId;
  final ValueChanged<LabourPayment> onSubmit;

  const LabourPaymentForm({
    super.key,
    required this.kind,
    required this.targetId,
    required this.targetName,
    required this.due,
    required this.newId,
    required this.onSubmit,
  });

  @override
  State<LabourPaymentForm> createState() => _LabourPaymentFormState();
}

class _LabourPaymentFormState extends State<LabourPaymentForm> {
  final _formKey = GlobalKey<FormState>();
  late final _amountController = TextEditingController(text: widget.due > 0 ? MoneyText.plain(widget.due) : '');
  final _referenceController = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      LabourPayment(
        id: widget.newId,
        kind: widget.kind,
        targetId: widget.targetId,
        amount: MoneyText.parse(_amountController.text)!,
        date: _date,
        method: _method,
        reference: _referenceController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppFormShell(
      formKey: _formKey,
      icon: widget.kind.icon,
      title: widget.kind.label,
      subtitle: '${widget.targetName} · due ${MoneyText.full(widget.due)}',
      submitLabel: 'Save Payment',
      submitKey: const ValueKey('labour-pay-submit'),
      onSubmit: _submit,
      children: [
        AppTextField(
          key: const ValueKey('labour-pay-amount'),
          controller: _amountController,
          label: 'Amount Paid (₹)',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: const Icon(Icons.currency_rupee_rounded),
          validator: (v) {
            final amount = MoneyText.parse(v);
            if (amount == null || amount <= 0) return 'Enter the amount paid.';
            if (amount > widget.due) return 'More than the ${MoneyText.full(widget.due)} due.';
            return null;
          },
        ),
        AppDropdown<PaymentMethod>(
          key: const ValueKey('labour-pay-method'),
          label: 'Payment Method',
          value: _method,
          prefixIcon: const Icon(Icons.swap_horiz_rounded),
          items: [
            for (final m in PaymentMethod.values)
              if (m != PaymentMethod.loanDisbursement) AppDropdownOption(value: m, title: m.label),
          ],
          onChanged: (m) => setState(() => _method = m ?? _method),
        ),
        AppDateField(label: 'Paid on', value: _date, onChanged: (d) => setState(() => _date = d)),
        AppTextField(
          key: const ValueKey('labour-pay-reference'),
          controller: _referenceController,
          label: 'Reference / Note (optional)',
          hintText: 'UTR, cheque no., week',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.receipt_long_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
