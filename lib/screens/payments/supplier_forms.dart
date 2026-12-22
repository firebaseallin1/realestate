import 'package:flutter/material.dart';

import '../../core/controllers/construction_controller.dart';
import '../../core/utils/money_text.dart';
import '../../models/booking.dart';
import '../../models/supplier.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_form_sheet.dart';
import '../../widgets/app_form_shell.dart';
import '../../widgets/app_text_field.dart';

/// Opens the form to add a supplier (named [name] when it comes from a
/// purchase) or to edit [supplier], and saves it.
Future<void> showSupplierEditor(
  BuildContext context,
  ConstructionController controller, {
  Supplier? supplier,
  String name = '',
}) {
  return showAppForm(
    context,
    SupplierForm(
      newId: controller.newId('sp'),
      supplier: supplier,
      name: name,
      onSubmit: (saved) async {
        final ok = await runSave(
          context,
          () => supplier == null ? controller.addSupplier(saved) : controller.updateSupplier(saved),
        );
        if (!ok || !context.mounted) return;
        Navigator.of(context).pop();
        showAppMessage(context, supplier == null ? '${saved.name} added to suppliers.' : '${saved.name} updated.');
      },
    ),
  );
}

/// Opens the form to pay [account]'s supplier, and saves the payment.
Future<void> showSupplierPayment(
  BuildContext context,
  ConstructionController controller,
  SupplierAccount account, {
  String paidBy = '',
}) {
  final supplier = account.supplier!;
  return showAppForm(
    context,
    SupplierPaymentForm(
      account: account,
      onSubmit: (amount, date, method, reference) async {
        final payment = SupplierPayment(
          id: controller.newId('spp'),
          supplierId: supplier.id,
          amount: amount,
          date: date,
          method: method,
          reference: reference,
          paidBy: paidBy,
        );
        if (!await runSave(context, () => controller.paySupplier(payment)) || !context.mounted) return;
        Navigator.of(context).pop();
        showAppMessage(context, '${MoneyText.full(amount)} paid to ${supplier.name}.');
      },
    ),
  );
}

/// SupplierForm adds a supplier, or edits [supplier]. Purchases typed with
/// their name, or with one of the other names, count as theirs.
class SupplierForm extends StatefulWidget {
  final String newId;
  final Supplier? supplier;

  /// The name to start with when adding one typed on a purchase.
  final String name;
  final ValueChanged<Supplier> onSubmit;

  const SupplierForm({super.key, required this.newId, this.supplier, this.name = '', required this.onSubmit});

  @override
  State<SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends State<SupplierForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.supplier?.name ?? widget.name);
  late final _suppliesController = TextEditingController(text: widget.supplier?.supplies);
  late final _phoneController = TextEditingController(text: widget.supplier?.phone);
  late final _gstinController = TextEditingController(text: widget.supplier?.gstin);
  late final _openingController = TextEditingController(
    text: (widget.supplier?.openingBalance ?? 0) > 0 ? MoneyText.plain(widget.supplier!.openingBalance) : '',
  );
  late final _aliasesController = TextEditingController(text: widget.supplier?.aliases.join(', '));
  late bool _active = widget.supplier?.active ?? true;

  bool get _editing => widget.supplier != null;

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _suppliesController,
      _phoneController,
      _gstinController,
      _openingController,
      _aliasesController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      Supplier(
        id: widget.supplier?.id ?? widget.newId,
        name: _nameController.text.trim().replaceAll(RegExp(r'\s+'), ' '),
        supplies: _suppliesController.text.trim(),
        phone: _phoneController.text.trim(),
        gstin: _gstinController.text.trim().toUpperCase(),
        openingBalance: MoneyText.parse(_openingController.text) ?? 0,
        aliases: [
          for (final alias in _aliasesController.text.split(','))
            if (alias.trim().isNotEmpty) supplierKey(alias),
        ],
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppFormShell(
      formKey: _formKey,
      icon: Icons.local_shipping_outlined,
      title: _editing ? 'Edit Supplier' : 'Add Supplier',
      subtitle: 'Purchases typed with this name count as theirs',
      submitLabel: _editing ? 'Save Changes' : 'Add Supplier',
      submitKey: const ValueKey('supplier-submit'),
      onSubmit: _submit,
      children: [
        AppTextField(
          key: const ValueKey('supplier-name'),
          controller: _nameController,
          label: 'Supplier Name',
          hintText: 'e.g. Sri Sai Traders',
          prefixIcon: const Icon(Icons.storefront_outlined),
          validator: (v) => (v?.trim() ?? '').isEmpty ? "Please enter the supplier's name." : null,
        ),
        AppTextField(
          key: const ValueKey('supplier-supplies'),
          controller: _suppliesController,
          label: 'Supplies (optional)',
          hintText: 'e.g. Cement, steel',
          prefixIcon: const Icon(Icons.inventory_2_outlined),
        ),
        AppTextField(
          key: const ValueKey('supplier-phone'),
          controller: _phoneController,
          label: 'Phone (optional)',
          keyboardType: TextInputType.phone,
          prefixIcon: const Icon(Icons.phone_outlined),
        ),
        AppTextField(
          key: const ValueKey('supplier-gstin'),
          controller: _gstinController,
          label: 'GSTIN (optional)',
          hintText: '15 characters',
          prefixIcon: const Icon(Icons.badge_outlined),
          validator: (v) {
            final text = v?.trim() ?? '';
            if (text.isEmpty) return null;
            return RegExp(r'^[0-9A-Za-z]{15}$').hasMatch(text) ? null : 'A GSTIN has 15 letters and digits.';
          },
        ),
        AppTextField(
          key: const ValueKey('supplier-opening'),
          controller: _openingController,
          label: 'Opening Balance (₹, optional)',
          hintText: 'Owed to them before using the app',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: const Icon(Icons.currency_rupee_rounded),
          validator: (v) {
            if ((v?.trim() ?? '').isEmpty) return null;
            final amount = MoneyText.parse(v);
            return amount == null || amount < 0 ? 'Enter an amount, or leave it empty.' : null;
          },
        ),
        AppTextField(
          key: const ValueKey('supplier-aliases'),
          controller: _aliasesController,
          label: 'Other Names (optional)',
          hintText: 'Spellings used on bills, separated by commas',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.alternate_email_rounded),
          onFieldSubmitted: (_) => _submit(),
        ),
        if (_editing)
          SwitchListTile(
            key: const ValueKey('supplier-active'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Buying from them'),
            subtitle: const Text('Off keeps their record and what is owed'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
      ],
    );
  }
}

/// SupplierPaymentForm pays a supplier from one place: the amount goes to
/// their opening balance first, then their oldest unpaid purchases.
class SupplierPaymentForm extends StatefulWidget {
  final SupplierAccount account;
  final void Function(double amount, DateTime date, PaymentMethod method, String reference) onSubmit;

  const SupplierPaymentForm({super.key, required this.account, required this.onSubmit});

  @override
  State<SupplierPaymentForm> createState() => _SupplierPaymentFormState();
}

class _SupplierPaymentFormState extends State<SupplierPaymentForm> {
  final _formKey = GlobalKey<FormState>();
  late final _amountController = TextEditingController(
    text: widget.account.due > 0 ? MoneyText.plain(widget.account.due) : '',
  );
  final _referenceController = TextEditingController();
  PaymentMethod _method = PaymentMethod.bankTransfer;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(MoneyText.parse(_amountController.text)!, _date, _method, _referenceController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final due = account.due;
    return AppFormShell(
      formKey: _formKey,
      icon: Icons.local_shipping_outlined,
      title: 'Pay Supplier',
      subtitle: '${account.name} · due ${MoneyText.full(due)}',
      submitLabel: 'Save Payment',
      submitKey: const ValueKey('supplier-pay-submit'),
      onSubmit: _submit,
      children: [
        Text(
          account.openingDue > 0
              ? 'Goes to the ${MoneyText.full(account.openingDue)} opening balance first, then the oldest unpaid bills.'
              : 'Goes to the oldest unpaid bills first.',
        ),
        AppTextField(
          key: const ValueKey('supplier-pay-amount'),
          controller: _amountController,
          label: 'Amount Paid (₹)',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: const Icon(Icons.currency_rupee_rounded),
          validator: (v) {
            final amount = MoneyText.parse(v);
            if (amount == null || amount <= 0) return 'Enter the amount paid.';
            if (amount > due) return 'More than the ${MoneyText.full(due)} due.';
            return null;
          },
        ),
        AppDropdown<PaymentMethod>(
          key: const ValueKey('supplier-pay-method'),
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
          key: const ValueKey('supplier-pay-reference'),
          controller: _referenceController,
          label: 'Reference / Note (optional)',
          hintText: 'UTR, cheque no.',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.receipt_long_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
