import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class SavingsScreen extends ConsumerStatefulWidget {
  const SavingsScreen({super.key});

  @override
  ConsumerState<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends ConsumerState<SavingsScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> goals = [];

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
      final result = await ref.read(apiProvider).savings();
      if (mounted) setState(() => goals = result);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final account = TextEditingController(text: 'Savings account');
    final target = TextEditingController();
    final monthly = TextEditingController(text: '0');
    final notes = TextEditingController();
    var date = DateTime.now().add(const Duration(days: 365));
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'New savings goal',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: name, label: 'Goal name', requiredField: true),
              AppField(controller: account, label: 'Account name'),
              AppField(controller: target, label: 'Target amount', number: true, requiredField: true),
              AppField(controller: monthly, label: 'Monthly plan', number: true),
              DateField(label: 'Target date', value: date, onPick: (value) => setLocal(() => date = value)),
              AppField(controller: notes, label: 'Notes', lines: 2),
              SubmitBar(
                label: 'Create goal',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).createGoal({
                    'name': name.text.trim(),
                    'accountName': account.text.trim(),
                    'targetAmount': readAmount(target),
                    'monthlyTarget': readAmount(monthly),
                    'targetDate': isoDate(date),
                    'currency': ref.read(sessionProvider).user['currency'] ?? 'NAD',
                    'notes': notes.text,
                  }), success: 'Savings goal created');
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

  Future<void> _contribute(Map<String, dynamic> goal, {required bool confirmed}) async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    var date = DateTime.now();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: confirmed ? 'Confirm a transfer' : 'Plan a contribution',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              DateField(label: 'Date', value: date, onPick: (value) => setLocal(() => date = value)),
              AppField(controller: notes, label: 'Notes'),
              Text(confirmed ? 'This reduces actual cash because the money has left your spending balance.' : 'This stays allocated until you confirm the transfer. It does not reduce actual cash yet.'),
              const SizedBox(height: 12),
              SubmitBar(
                label: confirmed ? 'Confirm transfer' : 'Save plan',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).contribute({
                    'goalId': goal['id'],
                    'amount': readAmount(amount),
                    'date': isoDate(date),
                    'confirmed': confirmed,
                    'notes': notes.text,
                  }), success: confirmed ? 'Transfer confirmed' : 'Contribution planned');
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
    final confirmed = goals.fold<double>(0, (sum, goal) => sum + asDouble(goal['confirmedAmount']));
    final pending = goals.fold<double>(0, (sum, goal) => sum + asDouble(goal['pendingAmount']));
    final currency = goals.isEmpty ? (ref.watch(sessionProvider).user['currency']?.toString() ?? 'NAD') : goals.first['currency']?.toString() ?? 'NAD';
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'Savings', subtitle: 'Planned contributions are allocations. Confirmed transfers are the cash that has actually moved.', action: AddButton(onPressed: _create, tooltip: 'Add savings goal')),
        ResponsiveGrid(children: [
          StatCard(label: 'Confirmed', value: money(confirmed, currency: currency), icon: Icons.savings_rounded, color: AppColors.green),
          StatCard(label: 'Still allocated', value: money(pending, currency: currency), icon: Icons.hourglass_bottom_rounded, color: AppColors.orange),
          StatCard(label: 'Goals', value: '${goals.length}', icon: Icons.flag_rounded, color: AppColors.blue),
        ]),
        const SizedBox(height: 12),
        if (goals.isEmpty)
          const EmptyView(title: 'No savings goals', message: 'Create a goal, then record a planned contribution or a confirmed transfer.')
        else
          for (final goal in goals)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(goal['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                        StatusChip(goal['status']?.toString() ?? 'ACTIVE'),
                      ],
                    ),
                    Text(goal['accountName']?.toString() ?? ''),
                    const SizedBox(height: 8),
                    Text('${money(goal['confirmedAmount'], currency: goal['currency']?.toString() ?? currency)} confirmed of ${money(goal['targetAmount'], currency: goal['currency']?.toString() ?? currency)}'),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        value: (asDouble(goal['progressPercent']) / 100).clamp(0, 1),
                        color: AppColors.orange,
                        backgroundColor: AppColors.lightOrange,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Pending ${money(goal['pendingAmount'], currency: goal['currency']?.toString() ?? currency)} · monthly plan ${money(goal['monthlyTarget'], currency: goal['currency']?.toString() ?? currency)}'),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(onPressed: () => _contribute(goal, confirmed: false), child: const Text('Plan')),
                        TextButton(onPressed: () => _contribute(goal, confirmed: true), child: const Text('Confirm transfer')),
                        DeleteButton(
                          tooltip: 'Delete savings goal',
                          onPressed: () async {
                            final ok = await confirmAction(context, 'Delete this savings goal and its contributions?');
                            if (!ok || !context.mounted) return;
                            await runAction(context, () => ref.read(apiProvider).deleteGoal(goal['id'].toString()), success: 'Goal deleted');
                            load();
                          },
                        ),
                      ],
                    ),
                    for (final item in asList(goal['contributions']))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(prettyDate(item['date'])),
                        subtitle: Text(item['notes']?.toString().isNotEmpty == true ? item['notes'].toString() : (item['confirmed'] == true ? 'Confirmed' : 'Planned')),
                        trailing: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            MoneyText(item['amount'], currency: goal['currency']?.toString() ?? currency),
                            if (item['confirmed'] != true)
                              IconButton(
                                tooltip: 'Confirm',
                                onPressed: () async {
                                  await runAction(context, () => ref.read(apiProvider).confirmContribution(item['id'].toString()), success: 'Transfer confirmed');
                                  load();
                                },
                                icon: const Icon(Icons.check_rounded, color: AppColors.green),
                              ),
                            DeleteButton(
                              tooltip: 'Delete contribution',
                              onPressed: () async {
                                final ok = await confirmAction(context, 'Delete this contribution?');
                                if (!ok || !context.mounted) return;
                                await runAction(context, () => ref.read(apiProvider).deleteContribution(item['id'].toString()), success: 'Contribution deleted');
                                load();
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ]),
    );
  }
}
