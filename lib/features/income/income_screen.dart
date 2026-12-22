import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class IncomeScreen extends ConsumerStatefulWidget {
  const IncomeScreen({super.key});

  @override
  ConsumerState<IncomeScreen> createState() => _IncomeScreenState();
}

class _IncomeScreenState extends ConsumerState<IncomeScreen> {
  bool loading = true;
  String? error;
  String preset = 'THIS_MONTH';
  List<Map<String, dynamic>> sources = [];
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> expenseRows = [];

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
      final bundle = await api.income(preset: preset);
      final expenses = await api.expenses(preset: preset);
      if (!mounted) return;
      setState(() {
        sources = asList(bundle['sources']);
        transactions = asList(bundle['transactions']);
        expenseRows = asList(expenses['transactions']);
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final amount = TextEditingController();
    final notes = TextEditingController();
    final interval = TextEditingController(text: '30');
    final secondDay = TextEditingController(text: '25');
    var currency = ref.read(sessionProvider).user['currency']?.toString() ?? 'NAD';
    var frequency = 'MONTHLY';
    var start = DateTime.now();
    var autoConfirm = false;
    var dayOfWeek = 1;
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Add income',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: name, label: 'Name', requiredField: true),
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              ChoiceField(label: 'Currency', value: currency, options: const [('NAD', 'N\$'), ('USD', 'USD'), ('ZAR', 'ZAR'), ('EUR', 'EUR')], onChanged: (value) => setLocal(() => currency = value)),
              ChoiceField(label: 'Frequency', value: frequency, options: frequencies, onChanged: (value) => setLocal(() => frequency = value)),
              if (frequency == 'WEEKLY' || frequency == 'BIWEEKLY')
                ChoiceField(label: 'Day of week', value: '$dayOfWeek', options: const [('1', 'Monday'), ('2', 'Tuesday'), ('3', 'Wednesday'), ('4', 'Thursday'), ('5', 'Friday'), ('6', 'Saturday'), ('7', 'Sunday')], onChanged: (value) => setLocal(() => dayOfWeek = int.parse(value))),
              if (frequency == 'TWICE_MONTHLY') AppField(controller: secondDay, label: 'Second payment day', number: true, requiredField: true),
              if (frequency == 'CUSTOM') AppField(controller: interval, label: 'Interval in days', number: true, requiredField: true),
              DateField(label: 'Start date', value: start, onPick: (value) => setLocal(() => start = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Auto-confirm when due'), value: autoConfirm, onChanged: (value) => setLocal(() => autoConfirm = value)),
              AppField(controller: notes, label: 'Notes', lines: 2),
              SubmitBar(
                label: 'Create income',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).createIncome({
                    'name': name.text.trim(),
                    'amount': readAmount(amount),
                    'currency': currency,
                    'frequency': frequency,
                    'paymentDay': start.day,
                    'secondPaymentDay': frequency == 'TWICE_MONTHLY' ? int.tryParse(secondDay.text) : null,
                    'dayOfWeek': frequency == 'WEEKLY' || frequency == 'BIWEEKLY' ? dayOfWeek : null,
                    'intervalDays': frequency == 'CUSTOM' ? int.tryParse(interval.text) : null,
                    'startDate': isoDate(start),
                    'autoConfirm': autoConfirm,
                    'notes': notes.text,
                  }), success: 'Income schedule created');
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

  Future<void> _editRow(Map<String, dynamic> row) async {
    final amount = TextEditingController(text: (asDouble(row['income']) > 0 ? row['income'] : row['expense']).toString());
    final description = TextEditingController(text: row['description']?.toString() ?? '');
    final notes = TextEditingController();
    var scope = 'THIS_ONLY';
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Update income',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: description, label: 'Description', requiredField: true),
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              AppField(controller: notes, label: 'Notes'),
              ChoiceField(label: 'Apply change to', value: scope, options: scopes, onChanged: (value) => setLocal(() => scope = value)),
              SubmitBar(
                label: 'Save',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).updateIncomeTx(row['id'].toString(), {
                    'amount': readAmount(amount),
                    'description': description.text.trim(),
                    'notes': notes.text,
                    'scope': scope,
                  }), success: 'Income updated');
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

  Future<void> _deleteSource(Map<String, dynamic> source) async {
    final ok = await confirmAction(context, 'Delete ${source['name'] ?? 'this income'} and all of its occurrences?');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteIncome(source['id'].toString()), success: 'Income deleted');
    load();
  }

  Future<void> _deleteOccurrence(Map<String, dynamic> row) async {
    final ok = await confirmAction(context, 'Delete this income occurrence?');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).skipIncome(row['id'].toString()), success: 'Income occurrence deleted');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final received = transactions.where((row) => row['status'] == 'RECEIVED').fold<double>(0, (sum, row) => sum + asDouble(row['income']));
    final expected = transactions.fold<double>(0, (sum, row) => sum + asDouble(row['income']));
    final expenseTotal = expenseRows.where((row) => row['status'] != 'SKIPPED').fold<double>(0, (sum, row) => sum + asDouble(row['expense']));
    final remaining = expected - expenseTotal;
    final currency = sources.isEmpty ? 'NAD' : sources.first['currency']?.toString() ?? 'NAD';
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'Income', subtitle: 'Expenses are subtracted from this income. Remaining is what is left.', action: AddButton(onPressed: _create, tooltip: 'Add income')),
        RangeBar(preset: preset, onChanged: (value) { preset = value; load(); }),
        const SizedBox(height: 16),
        ResponsiveGrid(children: [
          StatCard(label: 'Income', value: money(expected, currency: currency), icon: Icons.payments_rounded, color: AppColors.blue),
          StatCard(label: 'Received', value: money(received, currency: currency), icon: Icons.check_circle_rounded, color: AppColors.green),
          StatCard(label: 'Expenses', value: money(expenseTotal, currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red, hint: 'Subtracted from income'),
          StatCard(label: 'Remaining', value: money(remaining, currency: currency), icon: Icons.account_balance_wallet_rounded, color: remaining < 0 ? AppColors.red : AppColors.blue, hint: 'Income minus expenses'),
          StatCard(label: 'Still open', value: money(expected - received, currency: currency), icon: Icons.hourglass_bottom_rounded, color: AppColors.orange),
        ]),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Schedules',
          child: sources.isEmpty
              ? const EmptyView(title: 'No income schedules', message: 'Add a salary or other repeating income. Occurrences are generated ahead, but they are not received until you confirm them.')
              : Column(
                  children: [
                    for (final source in sources)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(source['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${source['frequency']} · next ${prettyDate(source['nextDate'])}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                            Wrap(
                              spacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                MoneyText(source['amount'], currency: source['currency']?.toString() ?? currency),
                                StatusChip(source['status']?.toString() ?? 'ACTIVE'),
                                PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    await runAction(context, () => ref.read(apiProvider).updateIncome(source['id'].toString(), {'status': action}), success: 'Schedule updated');
                                    load();
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'ACTIVE', child: Text('Resume')),
                                    PopupMenuItem(value: 'PAUSED', child: Text('Pause')),
                                    PopupMenuItem(value: 'TERMINATED', child: Text('Terminate')),
                                  ],
                                ),
                                DeleteButton(tooltip: 'Delete income', onPressed: () => _deleteSource(source)),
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
                      if (status != 'RECEIVED')
                        ListTile(
                          leading: const Icon(Icons.check_circle_rounded, color: AppColors.green),
                          title: const Text('Mark received'),
                          onTap: () async {
                            Navigator.pop(sheet);
                            await runAction(context, () => ref.read(apiProvider).confirmIncome(row['id'].toString()), success: 'Income marked received');
                            load();
                          },
                        ),
                      ListTile(
                        leading: const Icon(Icons.edit_rounded),
                        title: const Text('Change amount'),
                        onTap: () {
                          Navigator.pop(sheet);
                          _editRow(row);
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
