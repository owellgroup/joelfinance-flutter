import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  bool loading = true;
  String? error;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Map<String, dynamic>> rows = [];
  List<Map<String, dynamic>> categories = [];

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
      final budgets = await api.budgets(year: month.year, month: month.month);
      final expenses = await api.expenses(preset: 'THIS_YEAR');
      if (!mounted) return;
      setState(() {
        rows = budgets;
        categories = asList(expenses['categories']);
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _add() async {
    if (categories.isEmpty) {
      toast(context, 'Create an expense category before setting a budget.', error: true);
      return;
    }
    final amount = TextEditingController();
    final notes = TextEditingController();
    var categoryId = categories.first['id'].toString();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Set budget',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              ChoiceField(label: 'Category', value: categoryId, options: [for (final item in categories) (item['id'].toString(), item['name'].toString())], onChanged: (value) => setLocal(() => categoryId = value)),
              AppField(controller: amount, label: 'Budget amount', number: true, requiredField: true),
              AppField(controller: notes, label: 'Notes'),
              SubmitBar(
                label: 'Save budget',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).saveBudget({
                    'categoryId': categoryId,
                    'year': month.year,
                    'month': month.month,
                    'amount': readAmount(amount),
                    'notes': notes.text,
                  }), success: 'Budget saved');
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

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(sessionProvider).user['currency']?.toString() ?? 'NAD';
    final planned = rows.fold<double>(0, (sum, row) => sum + asDouble(row['budget']));
    final spent = rows.fold<double>(0, (sum, row) => sum + asDouble(row['spent']));
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'Budgets', subtitle: 'Spent amounts come from paid expenses in each category.', action: AddButton(onPressed: _add, tooltip: 'Set budget')),
        Row(
          children: [
            IconButton(onPressed: () { month = DateTime(month.year, month.month - 1); load(); }, icon: const Icon(Icons.chevron_left_rounded)),
            Text('${_monthName(month.month)} ${month.year}', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(onPressed: () { month = DateTime(month.year, month.month + 1); load(); }, icon: const Icon(Icons.chevron_right_rounded)),
          ],
        ),
        const SizedBox(height: 8),
        ResponsiveGrid(children: [
          StatCard(label: 'Budgeted', value: money(planned, currency: currency), icon: Icons.pie_chart_rounded, color: AppColors.purple),
          StatCard(label: 'Spent', value: money(spent, currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red),
          StatCard(label: 'Left', value: money(planned - spent, currency: currency), icon: Icons.savings_rounded, color: AppColors.green),
        ]),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          const EmptyView(title: 'No budgets this month', message: 'Set a limit for a category. Spending is counted from paid expenses.')
        else
          for (final row in rows)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(row['category']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800))),
                        IconButton(
                          tooltip: 'Remove budget',
                          onPressed: () async {
                            final ok = await confirmAction(context, 'Remove this budget?');
                            if (!ok || !context.mounted) return;
                            await runAction(context, () => ref.read(apiProvider).deleteBudget(row['id'].toString()), success: 'Budget removed');
                            load();
                          },
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                    Text('${money(row['spent'], currency: currency)} of ${money(row['budget'], currency: currency)}'),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: (asDouble(row['progressPercent']) / 100).clamp(0, 1),
                        color: asDouble(row['progressPercent']) > 100 ? AppColors.red : colorOf(row['color'], AppColors.orange),
                        backgroundColor: AppColors.lightOrange,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Remaining ${money(row['remaining'], currency: currency)}'),
                  ],
                ),
              ),
            ),
      ]),
    );
  }
}

String _monthName(int month) {
  const names = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  return names[month - 1];
}
