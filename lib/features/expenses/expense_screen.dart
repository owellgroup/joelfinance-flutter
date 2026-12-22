import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ExpenseScreen extends ConsumerStatefulWidget {
  const ExpenseScreen({super.key});

  @override
  ConsumerState<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends ConsumerState<ExpenseScreen> {
  bool loading = true;
  String? error;
  String preset = 'THIS_MONTH';
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> categories = [];
  List<Map<String, dynamic>> incomeRows = [];
  Map<String, dynamic> position = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final bundle = await api.expenses(preset: preset);
      final income = await api.income(preset: preset);
      if (!mounted) return;
      setState(() {
        expenses = asList(bundle['expenses']);
        transactions = asList(bundle['transactions']);
        categories = asList(bundle['categories']);
        incomeRows = asList(income['transactions']);
        position = asMap(bundle['position']);
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _create() async {
    if (categories.isEmpty) {
      toast(context, 'Add a category first.', error: true);
      return;
    }
    final name = TextEditingController();
    final amount = TextEditingController();
    final notes = TextEditingController();
    final description = TextEditingController();
    var categoryId = categories.first['id'].toString();
    var method = 'BANK_TRANSFER';
    var frequency = 'MONTHLY';
    var recurring = true;
    var date = DateTime.now();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Add expense',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: name, label: 'Name', requiredField: true),
              ChoiceField(label: 'Category', value: categoryId, options: [for (final item in categories) (item['id'].toString(), item['name'].toString())], onChanged: (value) => setLocal(() => categoryId = value)),
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              ChoiceField(label: 'Payment method', value: method, options: paymentMethods, onChanged: (value) => setLocal(() => method = value)),
              DateField(label: 'Payment date', value: date, onPick: (value) => setLocal(() => date = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Repeating expense'), value: recurring, onChanged: (value) => setLocal(() => recurring = value)),
              if (recurring) ChoiceField(label: 'Frequency', value: frequency, options: frequencies, onChanged: (value) => setLocal(() => frequency = value)),
              AppField(controller: description, label: 'Description'),
              AppField(controller: notes, label: 'Notes', lines: 2),
              SubmitBar(
                label: 'Save expense',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).createExpense({
                    'name': name.text.trim(),
                    'categoryId': categoryId,
                    'amount': readAmount(amount),
                    'currency': ref.read(sessionProvider).user['currency'] ?? 'NAD',
                    'paymentMethod': method,
                    'paymentDate': isoDate(date),
                    'recurring': recurring,
                    'frequency': recurring ? frequency : null,
                    'paymentDay': date.day,
                    'description': description.text,
                    'notes': notes.text,
                  }), success: 'Expense saved. Income remaining updated');
                  if (!context.mounted || !ok) return;
                  Navigator.pop(context);
                  load();
                },
              ),
            ],
          ),
        );
      }),
    );
  }

  Future<void> _category() async {
    final name = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Add category',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            AppField(controller: name, label: 'Category name', requiredField: true),
            SubmitBar(
              label: 'Save category',
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final ok = await runAction(context, () => ref.read(apiProvider).createCategory({'name': name.text.trim(), 'icon': 'category', 'color': '#FF8A00'}), success: 'Category added');
                if (!mounted || !ok) return;
                Navigator.pop(context);
                load();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSchedule(Map<String, dynamic> item) async {
    final ok = await confirmAction(context, 'Delete ${item['name'] ?? 'this expense'} and all of its occurrences?');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteExpense(item['id'].toString()), success: 'Expense deleted');
    load();
  }

  Future<void> _deleteOccurrence(Map<String, dynamic> row) async {
    final ok = await confirmAction(context, 'Delete this expense occurrence?');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).skipExpense(row['id'].toString()), success: 'Expense occurrence deleted');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final paid = transactions.where((row) => row['status'] == 'PAID').fold<double>(0, (sum, row) => sum + asDouble(row['expense']));
    final open = transactions.where((row) => row['status'] != 'PAID' && row['status'] != 'SKIPPED').fold<double>(0, (sum, row) => sum + asDouble(row['expense']));
    final incomeTotal = incomeRows.where((row) => row['status'] != 'SKIPPED').fold<double>(0, (sum, row) => sum + asDouble(row['income']));
    final expenseTotal = transactions.where((row) => row['status'] != 'SKIPPED').fold<double>(0, (sum, row) => sum + asDouble(row['expense']));
    final remaining = incomeTotal - expenseTotal;
    final currency = position['currency']?.toString() ?? (transactions.isEmpty ? 'NAD' : transactions.first['currency']?.toString() ?? 'NAD');
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(
          title: 'Expenses',
          subtitle: 'Each expense is subtracted from income. Remaining is income minus expenses.',
          action: AddButton(onPressed: _create, tooltip: 'Add expense'),
        ),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _category, icon: const Icon(Icons.category_rounded), label: const Text('Add category'))),
        RangeBar(preset: preset, onChanged: (value) { preset = value; load(); }),
        const SizedBox(height: 16),
        ResponsiveGrid(children: [
          StatCard(label: 'Income', value: money(incomeTotal, currency: currency), icon: Icons.payments_rounded, color: AppColors.green),
          StatCard(label: 'Expenses', value: money(expenseTotal, currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red, hint: 'Subtracted from income'),
          StatCard(label: 'Remaining', value: money(remaining, currency: currency), icon: Icons.account_balance_wallet_rounded, color: remaining < 0 ? AppColors.red : AppColors.blue, hint: 'Income minus expenses'),
          StatCard(label: 'Paid', value: money(paid, currency: currency), icon: Icons.check_circle_rounded, color: AppColors.green),
          StatCard(label: 'Still to pay', value: money(open, currency: currency), icon: Icons.schedule_rounded, color: AppColors.orange),
          StatCard(label: 'Schedules', value: '${expenses.length}', icon: Icons.receipt_long_rounded, color: AppColors.red),
        ]),
        const SizedBox(height: 12),
        if (categories.isNotEmpty)
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final category in categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(
                      label: Text(category['name']?.toString() ?? ''),
                      backgroundColor: colorOf(category['color'], AppColors.lightOrange),
                      deleteIcon: category['systemCategory'] == true ? null : const Icon(Icons.close, size: 16),
                      onDeleted: category['systemCategory'] == true
                          ? null
                          : () async {
                              final ok = await confirmAction(context, 'Remove ${category['name']}?');
                              if (!ok || !context.mounted) return;
                              await runAction(context, () => ref.read(apiProvider).deleteCategory(category['id'].toString()), success: 'Category removed');
                              load();
                            },
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Bills and schedules',
          child: expenses.isEmpty
              ? const Text('No expense schedules yet.')
              : Column(
                  children: [
                    for (final item in expenses)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${item['category'] ?? ''} · ${item['recurring'] == true ? item['frequency'] : 'Once'}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 4,
                              children: [
                                MoneyText(item['amount'], currency: item['currency']?.toString() ?? currency),
                                StatusChip(item['status']?.toString() ?? 'ACTIVE'),
                                PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    await runAction(context, () => ref.read(apiProvider).updateExpense(item['id'].toString(), {'status': action}), success: 'Expense updated');
                                    load();
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'ACTIVE', child: Text('Resume')),
                                    PopupMenuItem(value: 'PAUSED', child: Text('Pause')),
                                    PopupMenuItem(value: 'TERMINATED', child: Text('Terminate')),
                                  ],
                                ),
                                DeleteButton(tooltip: 'Delete expense', onPressed: () => _deleteSchedule(item)),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Occurrences',
          child: LedgerTable(
            rows: transactions,
            currency: currency,
            onDelete: _deleteOccurrence,
            onTap: (row) async {
              final status = row['status']?.toString() ?? '';
              await showModalBottomSheet(
                context: context,
                showDragHandle: true,
                builder: (sheet) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(title: Text(row['description']?.toString() ?? ''), subtitle: Text(prettyDate(row['date']))),
                      if (status != 'PAID')
                        ListTile(
                          leading: const Icon(Icons.check_circle_rounded, color: AppColors.green),
                          title: const Text('Mark paid'),
                          onTap: () async {
                            Navigator.pop(sheet);
                            await runAction(context, () => ref.read(apiProvider).payExpense(row['id'].toString()), success: 'Expense marked paid');
                            load();
                          },
                        ),
                      ListTile(
                        leading: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                        title: const Text('Delete this occurrence'),
                        onTap: () async {
                          Navigator.pop(sheet);
                          await _deleteOccurrence(row);
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
