import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 72});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/logo.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stack) => Text('JoelFinance', style: TextStyle(fontSize: height * 0.42, fontWeight: FontWeight.w800, color: AppColors.orange)),
    );
  }
}

class DeleteButton extends StatelessWidget {
  const DeleteButton({super.key, required this.onPressed, this.tooltip = 'Delete'});
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
    );
  }
}

class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.onPressed, this.tooltip = 'Add'});
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Image.asset(
        'assets/branding/icon.png',
        width: 22,
        height: 22,
        errorBuilder: (context, error, stack) => const Icon(Icons.add_rounded, color: Colors.white),
      ),
      label: Text(tooltip),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65))),
          ],
          if (action != null) ...[
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: action!),
          ],
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, required this.icon, required this.color, this.hint});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62), fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  if (hint != null) Text(hint!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'RECEIVED' || 'PAID' || 'ACHIEVED' || 'COMPLETED' => AppColors.green,
      'OVERDUE' || 'LOSS_LIMIT' || 'SKIPPED' => AppColors.red,
      'DUE' || 'IN_PROGRESS' => AppColors.orange,
      _ => AppColors.blue,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(status.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.title, required this.message, this.action});
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inbox_rounded, size: 42, color: AppColors.orange),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

class RemoteBody extends StatelessWidget {
  const RemoteBody({super.key, required this.loading, this.error, required this.onRetry, required this.child});
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (loading) return const LoadingView();
    if (error != null) return ErrorView(message: error!, onRetry: onRetry);
    return child;
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator(color: AppColors.orange));
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return EmptyView(title: 'Unable to load', message: message, action: FilledButton(onPressed: onRetry, child: const Text('Try again')));
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (trailing == null)
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))
            else if (isMobile(context)) ...[
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              trailing!,
            ] else
              Row(
                children: [
                  Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  trailing!,
                ],
              ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class MoneyText extends StatelessWidget {
  const MoneyText(this.amount, {super.key, this.currency = 'NAD', this.style, this.signed = false});
  final dynamic amount;
  final String currency;
  final TextStyle? style;
  final bool signed;
  @override
  Widget build(BuildContext context) {
    final value = asDouble(amount);
    final color = signed ? (value < 0 ? AppColors.red : value > 0 ? AppColors.green : null) : null;
    return Text(money(amount, currency: currency), style: (style ?? const TextStyle(fontWeight: FontWeight.w700)).copyWith(color: color));
  }
}

Future<void> showAppForm(BuildContext context, {required String title, required Widget child}) {
  final wide = MediaQuery.sizeOf(context).width >= 720;
  final content = Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
  if (!wide) {
    return showModalBottomSheet(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => content);
  }
  return showDialog(context: context, builder: (_) => Dialog(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: content)));
}

Future<bool> confirmAction(BuildContext context, String message) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Please confirm'),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
      ],
    ),
  );
  return result == true;
}

void toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? AppColors.red : AppColors.green,
  ));
}

class RangeBar extends StatelessWidget {
  const RangeBar({super.key, required this.preset, required this.onChanged});
  final String preset;
  final ValueChanged<String> onChanged;

  static const options = [
    ('THIS_MONTH', 'This month'),
    ('LAST_MONTH', 'Last month'),
    ('LAST_3_MONTHS', '3 months'),
    ('LAST_6_MONTHS', '6 months'),
    ('THIS_YEAR', 'This year'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(option.$2),
                selected: preset == option.$1,
                selectedColor: AppColors.orange,
                labelStyle: TextStyle(color: preset == option.$1 ? Colors.white : null, fontWeight: FontWeight.w600),
                onSelected: (_) => onChanged(option.$1),
              ),
            ),
        ],
      ),
    );
  }
}

class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 1100 ? 3 : width >= 680 ? 2 : 1;
      if (columns == 1) {
        return Column(
          children: [for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 12), child: child)],
        );
      }
      return GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: columns == 1 ? 2.6 : 1.85,
        children: children,
      );
    });
  }
}

class LedgerTable extends StatelessWidget {
  const LedgerTable({super.key, required this.rows, this.currency = 'NAD', this.onTap, this.onDelete});
  final List<Map<String, dynamic>> rows;
  final String currency;
  final void Function(Map<String, dynamic> row)? onTap;
  final void Function(Map<String, dynamic> row)? onDelete;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const EmptyView(title: 'No transactions yet', message: 'Income and expenses you record will appear in this ledger.');
    }
    if (isMobile(context)) {
      return Column(
        children: [
          for (final row in rows)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: onTap == null ? null : () => onTap!(row),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row['description']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('${prettyDate(row['date'])} · ${row['category'] ?? ''}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          MoneyText(asDouble(row['income']) > 0 ? row['income'] : -asDouble(row['expense']), currency: row['currency']?.toString() ?? currency, signed: true),
                          StatusChip(row['status']?.toString() ?? ''),
                          if (onDelete != null) DeleteButton(tooltip: 'Delete', onPressed: () => onDelete!(row)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(AppColors.black),
          headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          columns: [
            const DataColumn(label: Text('Date')),
            const DataColumn(label: Text('Description')),
            const DataColumn(label: Text('Category')),
            const DataColumn(label: Text('Income'), numeric: true),
            const DataColumn(label: Text('Expense'), numeric: true),
            const DataColumn(label: Text('Status')),
            const DataColumn(label: Text('Balance'), numeric: true),
            if (onDelete != null) const DataColumn(label: Text('')),
          ],
          rows: [
            for (final row in rows)
              DataRow(
                onSelectChanged: onTap == null ? null : (_) => onTap!(row),
                cells: [
                  DataCell(Text(prettyDate(row['date']))),
                  DataCell(Text(row['description']?.toString() ?? '')),
                  DataCell(Text(row['category']?.toString() ?? '')),
                  DataCell(Text(money(row['income'], currency: row['currency']?.toString() ?? currency))),
                  DataCell(Text(money(row['expense'], currency: row['currency']?.toString() ?? currency))),
                  DataCell(StatusChip(row['status']?.toString() ?? '')),
                  DataCell(Text(money(row['balance'], currency: row['currency']?.toString() ?? currency))),
                  if (onDelete != null) DataCell(DeleteButton(onPressed: () => onDelete!(row))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
