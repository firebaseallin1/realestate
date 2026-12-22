import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/money_text.dart';
import '../../../models/booking.dart';
import '../../../models/construction.dart';
import '../../../models/godown.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_form_shell.dart';
import '../../../widgets/app_text_field.dart';

/// What [IssueStockForm] sends: the item, the house and how much.
typedef StockIssueRequest = ({String itemId, String bookingId, double quantity, DateTime date, String note});

/// IssueStockForm sends stock from a site's godown to one of its houses, at
/// the godown's latest purchase rate. Fix [itemId] to issue one item, and
/// [houses] to a single house to take stock for that house.
class IssueStockForm extends StatefulWidget {
  final Godown godown;
  final List<ConstructionProject> houses;
  final String? itemId;
  final ValueChanged<StockIssueRequest> onSubmit;

  const IssueStockForm({super.key, required this.godown, required this.houses, this.itemId, required this.onSubmit});

  @override
  State<IssueStockForm> createState() => _IssueStockFormState();
}

class _IssueStockFormState extends State<IssueStockForm> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _noteController = TextEditingController();
  late String? _itemId = widget.itemId ?? _inStock.firstOrNull?.id;
  late String? _bookingId = widget.houses.length == 1 ? widget.houses.first.id : null;
  DateTime _date = DateTime.now();

  List<GodownItem> get _inStock => widget.godown.items.where((i) => i.stock > 0).toList();

  GodownItem? get _item => _itemId == null ? null : widget.godown.itemById(_itemId!);

  @override
  void dispose() {
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit((
      itemId: _itemId!,
      bookingId: _bookingId!,
      quantity: MoneyText.parse(_quantityController.text)!,
      date: _date,
      note: _noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final quantity = MoneyText.parse(_quantityController.text) ?? 0;
    final amount = item == null ? 0.0 : quantity * item.rate;

    return AppFormShell(
      formKey: _formKey,
      icon: Icons.local_shipping_outlined,
      title: 'Issue from Godown',
      subtitle: '${widget.godown.siteName} godown · charged at the latest purchase rate',
      submitLabel: 'Issue Stock',
      submitKey: const ValueKey('issue-submit'),
      onSubmit: _submit,
      children: [
        AppDropdown<String>(
          key: const ValueKey('issue-item'),
          label: 'Material',
          value: _itemId,
          hint: _inStock.isEmpty ? 'Nothing in stock' : 'Choose material',
          prefixIcon: const Icon(Icons.inventory_2_outlined),
          items: [
            for (final i in _inStock)
              AppDropdownOption(
                value: i.id,
                title: i.name,
                subtitle: '${MoneyText.plain(i.stock)} ${i.unit} in stock · ${MoneyText.exact(i.rate)}/${i.unit}',
              ),
          ],
          validator: (v) => v == null ? 'Choose the material.' : null,
          onChanged: widget.itemId != null ? null : (v) => setState(() => _itemId = v),
        ),
        AppDropdown<String>(
          key: const ValueKey('issue-house'),
          label: 'To House',
          value: _bookingId,
          hint: widget.houses.isEmpty ? 'No houses on this site' : 'Choose house',
          prefixIcon: const Icon(Icons.home_work_outlined),
          items: [
            for (final p in widget.houses)
              AppDropdownOption(
                value: p.id,
                title: 'Plot ${p.booking.plotNumber}',
                subtitle: "${p.booking.customer.name}'s house",
              ),
          ],
          validator: (v) => v == null ? 'Choose the house.' : null,
          onChanged: widget.houses.length == 1 ? null : (v) => setState(() => _bookingId = v),
        ),
        AppTextField(
          key: const ValueKey('issue-quantity'),
          controller: _quantityController,
          label: item == null ? 'Quantity' : 'Quantity (${item.unit})',
          hintText: item == null ? null : 'Up to ${MoneyText.plain(item.stock)}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: const Icon(Icons.scale_outlined),
          onChanged: (_) => setState(() {}),
          validator: (v) {
            final value = MoneyText.parse(v);
            if (value == null || value <= 0) return 'Enter the quantity to issue.';
            if (item != null && value > item.stock) {
              return 'Only ${MoneyText.plain(item.stock)} ${item.unit} in stock.';
            }
            return null;
          },
        ),
        AppDateField(label: 'Issued on', value: _date, onChanged: (d) => setState(() => _date = d)),
        AppTextField(
          key: const ValueKey('issue-note'),
          controller: _noteController,
          label: 'Note (optional)',
          hintText: 'e.g. For roof slab',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.sticky_note_2_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
        _AmountBox(label: 'Cost to the house', amount: amount),
      ],
    );
  }
}

/// GodownPaymentForm pays a supplier for a godown item, up to what is due.
class GodownPaymentForm extends StatefulWidget {
  final GodownItem item;
  final double due;
  final String newId;
  final ValueChanged<GodownPayment> onSubmit;

  const GodownPaymentForm({super.key, required this.item, required this.due, required this.newId, required this.onSubmit});

  @override
  State<GodownPaymentForm> createState() => _GodownPaymentFormState();
}

class _GodownPaymentFormState extends State<GodownPaymentForm> {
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
      GodownPayment(
        id: widget.newId,
        itemId: widget.item.id,
        amount: MoneyText.parse(_amountController.text)!,
        date: _date,
        method: _method,
        reference: _referenceController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final supplier = widget.item.supplier.isEmpty ? '' : ' · ${widget.item.supplier}';
    return AppFormShell(
      formKey: _formKey,
      icon: Icons.payments_outlined,
      title: 'Pay Supplier',
      subtitle: '${widget.item.name}$supplier · due ${MoneyText.full(widget.due)}',
      submitLabel: 'Save Payment',
      submitKey: const ValueKey('godown-payment-submit'),
      onSubmit: _submit,
      children: [
        AppTextField(
          key: const ValueKey('godown-payment-amount'),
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
          key: const ValueKey('godown-payment-method'),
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
          key: const ValueKey('godown-payment-reference'),
          controller: _referenceController,
          label: 'Reference / Note (optional)',
          hintText: 'Bill no., UTR, cheque no.',
          textInputAction: TextInputAction.done,
          prefixIcon: const Icon(Icons.receipt_long_outlined),
          onFieldSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}

class _AmountBox extends StatelessWidget {
  final String label;
  final double amount;

  const _AmountBox({required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.mint.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.bodyMedium.copyWith(color: AppColors.brandDeep, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            MoneyText.full(amount),
            style: AppTypography.titleMedium.copyWith(color: AppColors.brandDeep, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
