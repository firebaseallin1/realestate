import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/controllers/construction_controller.dart';
import '../../../core/services/material_bill_reader.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/date_text.dart';
import '../../../core/utils/material_bill_parser.dart';
import '../../../models/construction.dart';
import '../../../models/site.dart';
import '../../../widgets/app_file_field.dart';
import '../../../widgets/app_form_sheet.dart';
import 'material_bill_form.dart';

/// Gets a bill from the camera or a file and opens what was read for review,
/// for a house or a godown. A bill that cannot be read still opens, to enter
/// it by hand.
///
/// [earlierBill] finds a bill already scanned with the same file. [save]
/// stores the reviewed bill; it throws an ApiException DUPLICATE_BILL when
/// the server knows the bill by its number and supplier, and the user is
/// asked before saving it again. [onReading] says when reading starts and ends.
Future<void> scanMaterialBill(
  BuildContext context, {
  required ConstructionController controller,
  required bool camera,
  required MaterialBill? Function(SiteFile file) earlierBill,
  required Future<void> Function(MaterialBill bill, List<MaterialEntry> items, bool allowDuplicate) save,
  required ValueChanged<bool> onReading,
}) async {
  final SiteFile? file;
  try {
    file = camera
        ? await MaterialBillReader.capture()
        : await AppFileField.pick(
            controller.readsBillsOnServer ? MaterialBillReader.serverExtensions : MaterialBillReader.extensions,
          );
  } catch (error, stack) {
    debugPrint('Bill pick failed: $error\n$stack');
    if (context.mounted) {
      showAppMessage(
        context,
        camera ? 'Could not open the camera. Please check its permission.' : AppFileField.describeError(error),
      );
    }
    return;
  }
  if (file == null || !context.mounted) return;

  // The same file was scanned before: ask before reading it again.
  var allowDuplicate = false;
  if (earlierBill(file) case final earlier?) {
    final number = earlier.billNumber.isEmpty ? '' : ' (Bill ${earlier.billNumber})';
    final message = 'This bill was already scanned on ${DateText.shortDate(earlier.scannedOn)}$number.';
    if (!await confirmDuplicateBill(context, message) || !context.mounted) return;
    allowDuplicate = true;
  }

  onReading(true);
  var bill = file;
  var parsed = const ParsedBill();
  String? notice;
  var read = false;
  // The server reads scans and handwriting with AI. When it can't, the
  // device reads what it can: text PDFs, and printed photos on phones.
  String? serverProblem;
  try {
    if (controller.readsBillsOnServer) {
      try {
        final (uploaded, result, notes) = await controller.readBill(file);
        bill = uploaded;
        parsed = result;
        notice = notes.isEmpty ? null : notes;
        read = true;
      } on ApiException catch (error) {
        if (error.code == 'SESSION_ENDED') return;
        if (error.code != 'AI_READING_OFF') serverProblem = error.message;
      }
    }
    if (!read) {
      try {
        parsed = await MaterialBillReader.read(file);
      } on BillReadException catch (error) {
        notice = serverProblem ?? error.message;
      }
    }
  } finally {
    onReading(false);
  }
  if (parsed.lines.isEmpty && notice == null) {
    notice = serverProblem ?? 'No items could be picked out of this bill. Add them by hand.';
  }
  if (!context.mounted) return;

  await showBillCompare(
    context,
    file: bill,
    details: MaterialBillForm(
      file: bill,
      parsed: parsed,
      notice: notice,
      newId: controller.newId,
      onSubmit: (bill, items) async {
        // The server also knows the bill by its number and supplier.
        ApiException? duplicate;
        Future<void> attempt() async {
          try {
            await save(bill, items, allowDuplicate);
          } on ApiException catch (error) {
            if (error.code != 'DUPLICATE_BILL') rethrow;
            duplicate = error;
          }
        }

        if (!await runSave(context, attempt) || !context.mounted) return;
        if (duplicate case final found?) {
          if (!await confirmDuplicateBill(context, found.message) || !context.mounted) return;
          allowDuplicate = true;
          duplicate = null;
          if (!await runSave(context, attempt) || !context.mounted) return;
        }
        if (!context.mounted) return;
        Navigator.of(context).pop();
        showAppMessage(context, '${items.length} ${items.length == 1 ? 'item' : 'items'} added from the bill.');
      },
    ),
  );
}

/// Asks before saving a bill that was scanned before; true to save it again.
Future<bool> confirmDuplicateBill(BuildContext context, String message) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => Theme(
      data: AppTheme.lightTheme,
      child: AlertDialog(
        key: const ValueKey('duplicate-bill'),
        backgroundColor: AppColors.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.warning_amber_rounded, color: AppColors.accentGold, size: 32),
        title: Text('Bill Already Scanned', style: AppTypography.titleLarge.copyWith(color: AppColors.textPrimaryLight)),
        content: Text(
          '$message\n\nAdd it again? Its items will be added to the material quantities again.',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondaryLight),
        ),
        actions: [
          TextButton(
            key: const ValueKey('duplicate-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('duplicate-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Add Again'),
          ),
        ],
      ),
    ),
  );
  return confirmed == true;
}
