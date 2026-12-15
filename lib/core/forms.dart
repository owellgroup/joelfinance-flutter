import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
    });
  }
}

class AppField extends StatelessWidget {
  const AppField({super.key, required this.controller, required this.label, this.number = false, this.requiredField = false, this.lines = 1, this.hint, this.obscure = false});
  final TextEditingController controller;
  final String label;
  final bool number;
  final bool requiredField;
  final int lines;
  final String? hint;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        maxLines: obscure ? 1 : lines,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]'))] : null,
        decoration: InputDecoration(labelText: requiredField ? '$label *' : label, hintText: hint),
        validator: (value) {
          if (!requiredField) return null;
          if (value == null || value.trim().isEmpty) return 'Enter $label';
          if (number && double.tryParse(value.replaceAll(',', '')) == null) return 'Enter a valid amount';
          return null;
        },
      ),
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onPick});
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) onPick(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label),
          child: Text(prettyDate(isoDate(value))),
        ),
      ),
    );
  }
}

class ChoiceField extends StatelessWidget {
  const ChoiceField({super.key, required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, box) => DropdownButtonFormField<String>(
          initialValue: value,
          // Fill the width on phones so a long choice is cut with "…" instead of overflowing.
          isExpanded: box.hasBoundedWidth,
          decoration: InputDecoration(labelText: label),
          items: [for (final option in options) DropdownMenuItem(value: option.$1, child: Text(option.$2, overflow: TextOverflow.ellipsis))],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }
}

const frequencies = [
  ('MONTHLY', 'Monthly'),
  ('WEEKLY', 'Weekly'),
  ('BIWEEKLY', 'Every two weeks'),
  ('TWICE_MONTHLY', 'Twice a month'),
  ('CUSTOM', 'Custom interval'),
];

const paymentMethods = [
  ('BANK_TRANSFER', 'Bank transfer'),
  ('CASH', 'Cash'),
  ('DEBIT_CARD', 'Debit card'),
  ('CREDIT_CARD', 'Credit card'),
  ('MOBILE_PAYMENT', 'Mobile payment'),
  ('OTHER', 'Other'),
];

const scopes = [
  ('THIS_ONLY', 'This occurrence only'),
  ('THIS_AND_FUTURE', 'This and future'),
  ('ALL_FUTURE', 'All future occurrences'),
];

double readAmount(TextEditingController controller) => asDouble(controller.text.replaceAll(',', ''));

Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) toast(context, success);
    return true;
  } on ApiException catch (error) {
    if (context.mounted) toast(context, error.message, error: true);
  } catch (error) {
    if (context.mounted) toast(context, error.toString(), error: true);
  }
  return false;
}

class SubmitBar extends StatelessWidget {
  const SubmitBar({super.key, required this.label, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(label),
      ),
    );
  }
}

Color colorOf(dynamic value, Color fallback) {
  final text = value?.toString() ?? '';
  if (text.startsWith('#') && (text.length == 7 || text.length == 9)) {
    final hex = text.length == 7 ? 'FF${text.substring(1)}' : text.substring(1);
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return fallback;
}

const palette = [AppColors.orange, AppColors.green, AppColors.blue, AppColors.purple, AppColors.red, AppColors.black];
