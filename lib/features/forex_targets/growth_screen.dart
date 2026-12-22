import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class GrowthScreen extends ConsumerStatefulWidget {
  const GrowthScreen({super.key});

  @override
  ConsumerState<GrowthScreen> createState() => _GrowthScreenState();
}

class _GrowthScreenState extends ConsumerState<GrowthScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> accounts = [];
  String? accountId;
  List<Map<String, dynamic>> milestones = [];
  List<Map<String, dynamic>> presets = [];
  List<Map<String, dynamic>> saved = [];
  List<Map<String, dynamic>> allocations = [];
  Map<String, dynamic>? result;

  final balance = TextEditingController();
  final dailyPercent = TextEditingController(text: '1');
  final fixed = TextEditingController(text: '0');
  final losingDays = TextEditingController(text: '4');
  final losingAmount = TextEditingController(text: '0');
  final deposits = TextEditingController(text: '0');
  final withdrawals = TextEditingController(text: '0');
  final ultimate = TextEditingController(text: '1000000');
  final name = TextEditingController(text: 'Custom');
  bool compounding = false;
  int tradingDays = 5;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Map<String, dynamic>? get account {
    for (final item in accounts) {
      if (item['id']?.toString() == accountId) return item;
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final nextAccounts = await api.forexAccounts();
      accountId ??= nextAccounts.isEmpty ? null : nextAccounts.first['id']?.toString();
      List<Map<String, dynamic>> nextMilestones = [];
      List<Map<String, dynamic>> nextPresets = [];
      List<Map<String, dynamic>> nextSaved = [];
      List<Map<String, dynamic>> nextAllocations = [];
      if (accountId != null) {
        nextMilestones = await api.milestones(accountId!);
        nextPresets = await api.presets(accountId!);
        nextSaved = await api.savedProjections(accountId!);
        nextAllocations = await api.allocations(accountId!);
        for (final current in nextAccounts) {
          if (current['id']?.toString() == accountId && balance.text.isEmpty) {
            balance.text = current['currentBalance']?.toString() ?? current['startingBalance']?.toString() ?? '0';
            fixed.text = current['dailyProfitTarget']?.toString() ?? '0';
            dailyPercent.text = current['dailyGrowthPercent']?.toString() ?? '1';
            ultimate.text = current['ultimateTarget']?.toString() ?? '1000000';
            compounding = current['growthMethod'] == 'COMPOUND';
            tradingDays = (current['tradingDaysPerWeek'] as num?)?.toInt() ?? 5;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        accounts = nextAccounts;
        milestones = nextMilestones;
        presets = nextPresets;
        saved = nextSaved;
        allocations = nextAllocations;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> calculate({Map<String, dynamic>? preset, bool save = false}) async {
    if (accountId == null) return;
    setState(() => busy = true);
    final body = preset ?? {
      'accountId': accountId,
      'startingBalance': readAmount(balance),
      'dailyPercent': readAmount(dailyPercent),
      'fixedDailyProfit': readAmount(fixed),
      'tradingDaysPerWeek': tradingDays,
      'expectedLosingDaysPerMonth': int.tryParse(losingDays.text) ?? 0,
      'averageLosingAmount': readAmount(losingAmount),
      'monthlyDeposits': readAmount(deposits),
      'monthlyWithdrawals': readAmount(withdrawals),
      'compounding': compounding,
      'startDate': isoDate(DateTime.now()),
      'ultimateTarget': readAmount(ultimate),
      'scenarioType': 'CUSTOM',
      'save': save,
      'name': name.text.trim(),
    };
    body['accountId'] = accountId;
    body['save'] = save;
    final ok = await runAction(context, () async {
      result = await ref.read(apiProvider).projection(body);
    });
    if (mounted) setState(() => busy = false);
    if (ok && save) load();
  }

  @override
  Widget build(BuildContext context) {
    final currency = account?['currency']?.toString() ?? 'NAD';
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: accounts.isEmpty
          ? const EmptyView(title: 'Create a forex account first', message: 'Growth targets, milestones, and the simulator use the account on the Forex page.')
          : PageBody(children: [
              PageHeader(title: 'Growth plan', subtitle: 'Targets and the simulator are tracking tools. They do not promise a result.', action: AddButton(tooltip: 'Add milestone', onPressed: _addMilestone)),
              if (accounts.length > 1)
                ChoiceField(label: 'Account', value: accountId ?? '', options: [for (final item in accounts) (item['id'].toString(), item['name'].toString())], onChanged: (value) { accountId = value; balance.clear(); load(); }),
              ResponsiveGrid(children: [
                StatCard(label: 'Daily target', value: money(account?['dailyProfitTarget'], currency: currency), icon: Icons.flag_rounded, color: AppColors.orange),
                StatCard(label: 'Max daily loss', value: money(account?['dailyMaxLoss'], currency: currency), icon: Icons.shield_rounded, color: AppColors.red),
                StatCard(label: 'Ultimate target', value: money(account?['ultimateTarget'], currency: currency), icon: Icons.emoji_events_rounded, color: AppColors.purple),
              ]),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Milestones',
                child: milestones.isEmpty
                    ? const Text('Milestones appear after the account is created.')
                    : Column(
                        children: [
                          for (final item in milestones)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item['name']?.toString() ?? ''),
                              subtitle: Text(item['achieved'] == true ? 'Reached ${prettyDate(item['achievedDate'])}' : '${percent(item['progressPercent'])} · ${money(item['remaining'], currency: currency)} left'),
                              trailing: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  item['achieved'] == true ? const Icon(Icons.check_circle_rounded, color: AppColors.green) : Text(money(item['targetAmount'], currency: currency)),
                                  DeleteButton(
                                    tooltip: item['customMilestone'] == true ? 'Delete milestone' : 'Delete default milestone',
                                    onPressed: () async {
                                      final ok = await confirmAction(context, 'Delete this milestone?');
                                      if (!ok || !context.mounted) return;
                                      await runAction(context, () => ref.read(apiProvider).deleteMilestone(item['id'].toString()), success: 'Milestone deleted');
                                      load();
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Growth simulator',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in presets)
                          ActionChip(label: Text(preset['scenarioType']?.toString() ?? 'Preset'), onPressed: busy ? null : () => calculate(preset: Map<String, dynamic>.from(preset))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppField(controller: balance, label: 'Starting balance', number: true, requiredField: true),
                    SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Compound daily percent'), value: compounding, onChanged: (value) => setState(() => compounding = value)),
                    if (compounding) AppField(controller: dailyPercent, label: 'Daily percent', number: true) else AppField(controller: fixed, label: 'Fixed daily profit', number: true),
                    ChoiceField(label: 'Trading days', value: '$tradingDays', options: const [('4', '4'), ('5', '5'), ('6', '6'), ('7', '7')], onChanged: (value) => setState(() => tradingDays = int.parse(value))),
                    AppField(controller: losingDays, label: 'Losing days each month', number: true),
                    AppField(controller: losingAmount, label: 'Average losing day', number: true),
                    AppField(controller: deposits, label: 'Monthly deposits', number: true),
                    AppField(controller: withdrawals, label: 'Monthly withdrawals', number: true),
                    AppField(controller: ultimate, label: 'Target balance', number: true),
                    AppField(controller: name, label: 'Scenario name'),
                    Row(
                      children: [
                        Expanded(child: SubmitBar(label: 'Calculate', busy: busy, onPressed: () => calculate())),
                        const SizedBox(width: 8),
                        Expanded(child: OutlinedButton(onPressed: busy ? null : () => calculate(save: true), child: const Text('Save scenario'))),
                      ],
                    ),
                    if (result != null) ...[
                      const SizedBox(height: 12),
                      Text(result!['disclaimer']?.toString() ?? '', style: const TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 8),
                      Text(result!['assumptions']?.toString() ?? ''),
                      const SizedBox(height: 8),
                      Wrap(spacing: 16, runSpacing: 8, children: [
                        Text('Daily ${money(result!['dailyExpectedProfit'], currency: currency)}'),
                        Text('Weekly ${money(result!['weeklyExpectedProfit'], currency: currency)}'),
                        Text('Monthly ${money(result!['monthlyExpectedProfit'], currency: currency)}'),
                        Text('Annual ${money(result!['annualExpectedProfit'], currency: currency)}'),
                        Text('7 days ${money(result!['balanceAfter7Days'], currency: currency)}'),
                        Text('30 days ${money(result!['balanceAfter30Days'], currency: currency)}'),
                        Text('90 days ${money(result!['balanceAfter90Days'], currency: currency)}'),
                        Text('6 months ${money(result!['balanceAfter6Months'], currency: currency)}'),
                        Text('1 year ${money(result!['balanceAfter1Year'], currency: currency)}'),
                        Text('Million date ${result!['estimatedMillionDate'] == null ? 'beyond 40 years' : prettyDate(result!['estimatedMillionDate'])}'),
                      ]),
                      const SizedBox(height: 8),
                      ChartCard(title: 'Projected balance', child: BalanceLine(points: asList(result!['series']).take(120).map((item) => item).toList())),
                    ],
                  ],
                ),
              ),
              if (saved.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Saved scenarios',
                  child: Column(
                    children: [
                      for (final item in saved)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item['name']?.toString() ?? ''),
                          subtitle: Text('${item['scenarioType']} · ${item['compounding'] == true ? 'compound' : 'fixed'} · start ${money(item['startingBalance'], currency: currency)}'),
                          trailing: DeleteButton(
                            tooltip: 'Delete scenario',
                            onPressed: () async {
                              final ok = await confirmAction(context, 'Delete this saved scenario?');
                              if (!ok || !context.mounted) return;
                              await runAction(context, () => ref.read(apiProvider).deleteProjection(item['id'].toString()), success: 'Scenario deleted');
                              load();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _Allocation(account: account, currency: currency, rows: allocations, onDone: load),
            ]),
    );
  }

  Future<void> _addMilestone() async {
    if (accountId == null) return;
    final label = TextEditingController();
    final amount = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Custom milestone',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            AppField(controller: label, label: 'Name', requiredField: true),
            AppField(controller: amount, label: 'Target balance', number: true, requiredField: true),
            SubmitBar(
              label: 'Add milestone',
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final ok = await runAction(context, () => ref.read(apiProvider).addMilestone(accountId!, {'name': label.text.trim(), 'targetAmount': readAmount(amount)}), success: 'Milestone added');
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
}

class _Allocation extends ConsumerStatefulWidget {
  const _Allocation({required this.account, required this.currency, required this.rows, required this.onDone});
  final Map<String, dynamic>? account;
  final String currency;
  final List<Map<String, dynamic>> rows;
  final VoidCallback onDone;

  @override
  ConsumerState<_Allocation> createState() => _AllocationState();
}

class _AllocationState extends ConsumerState<_Allocation> {
  final profit = TextEditingController();
  final notes = TextEditingController();
  DateTime start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime end = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    if (account == null) return const SizedBox.shrink();
    return SectionCard(
      title: 'Profit allocation',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Current split: reinvest ${percent(account['reinvestPercent'])}, savings ${percent(account['savingsPercent'])}, withdrawal ${percent(account['withdrawalPercent'])}. Confirming applies that split to the profit you enter. It does not move cash by itself.'),
          const SizedBox(height: 8),
          AppField(controller: profit, label: 'Profit to allocate', number: true, requiredField: true),
          DateField(label: 'Period start', value: start, onPick: (value) => setState(() => start = value)),
          DateField(label: 'Period end', value: end, onPick: (value) => setState(() => end = value)),
          AppField(controller: notes, label: 'Notes'),
          SubmitBar(
            label: 'Confirm allocation',
            onPressed: () async {
              final ok = await runAction(context, () => ref.read(apiProvider).allocateProfit({
                'accountId': account['id'],
                'totalProfit': readAmount(profit),
                'periodStart': isoDate(start),
                'periodEnd': isoDate(end),
                'notes': notes.text,
              }), success: 'Allocation confirmed');
              if (ok) widget.onDone();
            },
          ),
          for (final row in widget.rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${prettyDate(row['periodStart'])} – ${prettyDate(row['periodEnd'])}'),
              subtitle: Text('Reinvest ${money(row['reinvestedAmount'], currency: widget.currency)} · Savings ${money(row['savingsAmount'], currency: widget.currency)} · Withdraw ${money(row['withdrawalAmount'], currency: widget.currency)}'),
              trailing: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MoneyText(row['totalProfit'], currency: widget.currency),
                  DeleteButton(
                    tooltip: 'Delete allocation',
                    onPressed: () async {
                      final ok = await confirmAction(context, 'Delete this profit allocation?');
                      if (!ok || !context.mounted) return;
                      await runAction(context, () => ref.read(apiProvider).deleteAllocation(row['id'].toString()), success: 'Allocation deleted');
                      widget.onDone();
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
