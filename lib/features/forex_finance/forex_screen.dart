import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ForexScreen extends ConsumerStatefulWidget {
  const ForexScreen({super.key});

  @override
  ConsumerState<ForexScreen> createState() => _ForexScreenState();
}

class _ForexScreenState extends ConsumerState<ForexScreen> {
  bool loading = true;
  String? error;
  String preset = 'THIS_MONTH';
  String? accountId;
  Map<String, dynamic> overview = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  List<Map<String, dynamic>> get accounts => asList(overview['accounts']);
  Map<String, dynamic> get snapshot => asMap(overview['snapshot']);

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ref.read(apiProvider).forexOverview(accountId: accountId, preset: preset);
      final nextAccounts = asList(result['accounts']);
      if (accountId == null && nextAccounts.isNotEmpty) accountId = nextAccounts.first['id']?.toString();
      if (mounted) setState(() => overview = result);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Map<String, dynamic>? get selected {
    for (final account in accounts) {
      if (account['id']?.toString() == accountId) return account;
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: snapshot['setupCompleted'] == true ? _ready() : _AccountForm(existing: null, onDone: (id) { accountId = id; load(); }),
    );
  }

  Widget _ready() {
    final currency = snapshot['currency']?.toString() ?? 'NAD';
    final journal = asList(overview['journal']);
    final account = selected;
    return PageBody(children: [
      PageHeader(
        title: 'Forex',
        subtitle: snapshot['accountName']?.toString() ?? 'Trading account',
        action: AddButton(tooltip: 'Record a trading day', onPressed: () => _journal()),
      ),
      if (accounts.length > 1)
        ChoiceField(
          label: 'Account',
          value: accountId ?? '',
          options: [for (final item in accounts) (item['id'].toString(), item['name'].toString())],
          onChanged: (value) { accountId = value; load(); },
        ),
      RangeBar(preset: preset, onChanged: (value) { preset = value; load(); }),
      const SizedBox(height: 12),
      ResponsiveGrid(children: [
        StatCard(label: 'Current balance', value: money(snapshot['currentBalance'], currency: currency), icon: Icons.account_balance_rounded, color: AppColors.orange, hint: 'Started ${money(snapshot['startingBalance'], currency: currency)}'),
        StatCard(label: 'Today', value: money(snapshot['dailyProfitLoss'], currency: currency), icon: Icons.today_rounded, color: asDouble(snapshot['dailyProfitLoss']) < 0 ? AppColors.red : AppColors.green),
        StatCard(label: 'Range result', value: money(snapshot['monthlyProfitLoss'], currency: currency), icon: Icons.calendar_month_rounded, color: AppColors.blue),
        StatCard(label: 'Daily target left', value: money(snapshot['dailyRemaining'], currency: currency), icon: Icons.flag_rounded, color: AppColors.purple, hint: snapshot['tradingStatus']?.toString()),
        StatCard(label: 'Net profit', value: money(snapshot['totalNetProfit'], currency: currency), icon: Icons.trending_up_rounded, color: AppColors.green),
        StatCard(label: 'To N\$1,000,000', value: money(snapshot['remainingToUltimate'], currency: currency), icon: Icons.emoji_events_rounded, color: AppColors.orange, hint: snapshot['estimatedTargetDate'] == null ? 'Keep journaling' : prettyDate(snapshot['estimatedTargetDate'])),
      ]),
      const SizedBox(height: 12),
      if (snapshot['lossLimitReached'] == true)
        const Card(color: Color(0xFFFFE8E8), child: ListTile(leading: Icon(Icons.warning_rounded, color: AppColors.red), title: Text('Daily loss limit reached'), subtitle: Text('This is a tracking alert. The journal is not blocked.'))),
      ChartCard(title: 'Growth', child: BalanceLine(points: asList(overview['actualGrowth']), projected: asList(overview['projectedGrowth']))),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(onPressed: () => _cash('DEPOSIT'), child: const Text('Deposit')),
          OutlinedButton(onPressed: () => _cash('WITHDRAWAL'), child: const Text('Withdrawal')),
          OutlinedButton(onPressed: () => _transfer(), child: const Text('Move to personal income')),
          if (account != null) OutlinedButton(onPressed: () => _edit(account), child: const Text('Edit account')),
          if (account != null)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.red, side: const BorderSide(color: AppColors.red)),
              onPressed: () => _deleteAccount(account),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete account'),
            ),
        ],
      ),
      const SizedBox(height: 12),
      SectionCard(
        title: 'Daily journal',
        child: journal.isEmpty
            ? const EmptyView(title: 'No trading days in this range', message: 'Each day chains from the previous close. The server sets the opening balance.')
            : Column(children: [for (final day in journal) _DayCard(day: day, currency: currency, onEdit: () => _journal(existing: day), onDelete: () => _deleteDay(day))]),
      ),
      if ((overview['disclaimer']?.toString() ?? '').isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(overview['disclaimer'].toString(), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ],
    ]);
  }

  Future<void> _journal({Map<String, dynamic>? existing}) async {
    final profit = TextEditingController(text: existing?['profit']?.toString() ?? '0');
    final loss = TextEditingController(text: existing?['loss']?.toString() ?? '0');
    final fees = TextEditingController(text: existing?['fees']?.toString() ?? '0');
    final deposits = TextEditingController(text: existing?['deposits']?.toString() ?? '0');
    final withdrawals = TextEditingController(text: existing?['withdrawals']?.toString() ?? '0');
    final adjustments = TextEditingController(text: existing?['adjustments']?.toString() ?? '0');
    final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
    var date = parseDate(existing?['date']) ?? DateTime.now();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: existing == null ? 'Trading day' : 'Edit trading day',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              DateField(label: 'Date', value: date, onPick: (value) => setLocal(() => date = value)),
              AppField(controller: profit, label: 'Profit', number: true),
              AppField(controller: loss, label: 'Loss', number: true),
              AppField(controller: fees, label: 'Fees', number: true),
              AppField(controller: deposits, label: 'Deposits', number: true),
              AppField(controller: withdrawals, label: 'Withdrawals', number: true),
              AppField(controller: adjustments, label: 'Adjustments', number: true, hint: 'Can be negative'),
              AppField(controller: notes, label: 'Notes', lines: 2),
              const Text('Opening balance is calculated from the previous close. Net result is profit minus loss minus fees, plus adjustments.'),
              const SizedBox(height: 12),
              SubmitBar(
                label: 'Save day',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final body = {
                    'accountId': accountId,
                    'date': isoDate(date),
                    'profit': readAmount(profit),
                    'loss': readAmount(loss),
                    'fees': readAmount(fees),
                    'deposits': readAmount(deposits),
                    'withdrawals': readAmount(withdrawals),
                    'adjustments': readAmount(adjustments),
                    'notes': notes.text,
                  };
                  final ok = await runAction(context, () async {
                    if (existing == null) {
                      await ref.read(apiProvider).createJournal(body);
                    } else {
                      await ref.read(apiProvider).updateJournal(existing['id'].toString(), body);
                    }
                  }, success: 'Trading day saved');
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

  Future<void> _deleteDay(Map<String, dynamic> day) async {
    final ok = await confirmAction(context, 'Remove ${prettyDate(day['date'])}? Later days will be rebuilt from the new chain.');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteJournal(day['id'].toString()), success: 'Trading day removed');
    load();
  }

  Future<void> _cash(String type) async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    var date = DateTime.now();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: type == 'DEPOSIT' ? 'Deposit' : 'Withdrawal',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              DateField(label: 'Date', value: date, onPick: (value) => setLocal(() => date = value)),
              AppField(controller: notes, label: 'Notes'),
              SubmitBar(
                label: 'Save',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).addForexTxn({
                    'accountId': accountId,
                    'date': isoDate(date),
                    'type': type,
                    'amount': readAmount(amount),
                    'notes': notes.text,
                  }), success: 'Recorded');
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

  Future<void> _transfer() async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    var date = DateTime.now();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Transfer to personal income',
      child: StatefulBuilder(builder: (context, setLocal) {
        return Form(
          key: formKey,
          child: Column(
            children: [
              const Text('This records a forex withdrawal and a received personal-income entry. The two balances stay separate.'),
              const SizedBox(height: 12),
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              DateField(label: 'Date', value: date, onPick: (value) => setLocal(() => date = value)),
              AppField(controller: notes, label: 'Notes'),
              SubmitBar(
                label: 'Record transfer',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final ok = await runAction(context, () => ref.read(apiProvider).transfer({
                    'accountId': accountId,
                    'amount': readAmount(amount),
                    'date': isoDate(date),
                    'notes': notes.text,
                  }), success: 'Transfer recorded in both books');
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

  Future<void> _edit(Map<String, dynamic> account) async {
    await showAppForm(context, title: 'Edit forex account', child: _AccountFields(existing: account, onDone: load));
  }

  Future<void> _deleteAccount(Map<String, dynamic> account) async {
    final ok = await confirmAction(context, 'Delete ${account['name'] ?? 'this forex account'} and its journal? This cannot be undone.');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteForex(account['id'].toString()), success: 'Forex account deleted');
    accountId = null;
    load();
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.currency, required this.onEdit, required this.onDelete});
  final Map<String, dynamic> day;
  final String currency;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(prettyDate(day['date']), style: const TextStyle(fontWeight: FontWeight.w800))),
                StatusChip(day['targetStatus']?.toString() ?? ''),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text('Open ${money(day['openingBalance'], currency: currency)}'),
                Text('Profit ${money(day['profit'], currency: currency)}'),
                Text('Loss ${money(day['loss'], currency: currency)}'),
                Text('Fees ${money(day['fees'], currency: currency)}'),
                Text('Net ${money(day['netResult'], currency: currency)}'),
                Text('Close ${money(day['closingBalance'], currency: currency)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            Row(
              children: [
                TextButton(onPressed: onEdit, child: const Text('Edit')),
                TextButton.icon(onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountForm extends StatelessWidget {
  const _AccountForm({required this.existing, required this.onDone});
  final Map<String, dynamic>? existing;
  final ValueChanged<String?> onDone;

  @override
  Widget build(BuildContext context) {
    return PageBody(children: [
      const PageHeader(title: 'Set up forex', subtitle: 'Starting balance begins the journal chain. Later days open at the previous close.'),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: _AccountFields(existing: existing, onDone: () => onDone(null)))),
    ]);
  }
}

class _AccountFields extends ConsumerStatefulWidget {
  const _AccountFields({required this.existing, required this.onDone});
  final Map<String, dynamic>? existing;
  final VoidCallback onDone;

  @override
  ConsumerState<_AccountFields> createState() => _AccountFieldsState();
}

class _AccountFieldsState extends ConsumerState<_AccountFields> {
  final formKey = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.existing?['name']?.toString() ?? 'Main account');
  late final strategy = TextEditingController(text: widget.existing?['strategyName']?.toString() ?? '');
  late final balance = TextEditingController(text: widget.existing?['startingBalance']?.toString() ?? '');
  late final daily = TextEditingController(text: widget.existing?['dailyProfitTarget']?.toString() ?? '0');
  late final maxLoss = TextEditingController(text: widget.existing?['dailyMaxLoss']?.toString() ?? '0');
  late final weekly = TextEditingController(text: widget.existing?['weeklyProfitTarget']?.toString() ?? '0');
  late final monthly = TextEditingController(text: widget.existing?['monthlyProfitTarget']?.toString() ?? '0');
  late final annual = TextEditingController(text: widget.existing?['annualProfitTarget']?.toString() ?? '0');
  late final growth = TextEditingController(text: widget.existing?['dailyGrowthPercent']?.toString() ?? '0');
  late final ultimate = TextEditingController(text: widget.existing?['ultimateTarget']?.toString() ?? '1000000');
  late final reinvest = TextEditingController(text: widget.existing?['reinvestPercent']?.toString() ?? '70');
  late final savings = TextEditingController(text: widget.existing?['savingsPercent']?.toString() ?? '20');
  late final withdrawal = TextEditingController(text: widget.existing?['withdrawalPercent']?.toString() ?? '10');
  late String currency = widget.existing?['currency']?.toString() ?? 'NAD';
  late String method = widget.existing?['growthMethod']?.toString() ?? 'FIXED';
  late DateTime start = parseDate(widget.existing?['startingDate']) ?? DateTime.now();
  late int days = (widget.existing?['tradingDaysPerWeek'] as num?)?.toInt() ?? 5;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        children: [
          AppField(controller: name, label: 'Account name', requiredField: true),
          AppField(controller: strategy, label: 'Strategy'),
          ChoiceField(label: 'Currency', value: currency, options: const [('NAD', 'N\$'), ('USD', 'USD'), ('ZAR', 'ZAR'), ('EUR', 'EUR')], onChanged: (value) => setState(() => currency = value)),
          AppField(controller: balance, label: 'Starting balance', number: true, requiredField: true),
          DateField(label: 'Starting date', value: start, onPick: (value) => setState(() => start = value)),
          ChoiceField(label: 'Target style', value: method, options: const [('FIXED', 'Fixed daily amount'), ('COMPOUND', 'Compound percent of opening balance')], onChanged: (value) => setState(() => method = value)),
          AppField(controller: daily, label: 'Daily profit target', number: true),
          if (method == 'COMPOUND') AppField(controller: growth, label: 'Daily growth percent', number: true),
          AppField(controller: maxLoss, label: 'Daily max loss', number: true),
          AppField(controller: weekly, label: 'Weekly target', number: true),
          AppField(controller: monthly, label: 'Monthly target', number: true),
          AppField(controller: annual, label: 'Annual target', number: true),
          ChoiceField(label: 'Trading days each week', value: '$days', options: const [('1', '1'), ('2', '2'), ('3', '3'), ('4', '4'), ('5', '5'), ('6', '6'), ('7', '7')], onChanged: (value) => setState(() => days = int.parse(value))),
          AppField(controller: ultimate, label: 'Ultimate target', number: true),
          const Align(alignment: Alignment.centerLeft, child: Text('Profit split must add up to 100%. It is applied only when you confirm an allocation.')),
          const SizedBox(height: 8),
          AppField(controller: reinvest, label: 'Reinvest %', number: true, requiredField: true),
          AppField(controller: savings, label: 'Savings %', number: true, requiredField: true),
          AppField(controller: withdrawal, label: 'Withdrawal %', number: true, requiredField: true),
          SubmitBar(
            label: widget.existing == null ? 'Create account' : 'Save account',
            busy: busy,
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final split = readAmount(reinvest) + readAmount(savings) + readAmount(withdrawal);
              if ((split - 100).abs() > 0.001) {
                toast(context, 'Reinvest, savings, and withdrawal must add up to 100%.', error: true);
                return;
              }
              setState(() => busy = true);
              final body = {
                'name': name.text.trim(),
                'currency': currency,
                'startingBalance': readAmount(balance),
                'startingDate': isoDate(start),
                'strategyName': strategy.text.trim(),
                'dailyProfitTarget': readAmount(daily),
                'dailyMaxLoss': readAmount(maxLoss),
                'weeklyProfitTarget': readAmount(weekly),
                'monthlyProfitTarget': readAmount(monthly),
                'annualProfitTarget': readAmount(annual),
                'tradingDaysPerWeek': days,
                'growthMethod': method,
                'dailyGrowthPercent': readAmount(growth),
                'ultimateTarget': readAmount(ultimate),
                'reinvestPercent': readAmount(reinvest),
                'savingsPercent': readAmount(savings),
                'withdrawalPercent': readAmount(withdrawal),
              };
              final ok = await runAction(context, () async {
                if (widget.existing == null) {
                  await ref.read(apiProvider).createForex(body);
                } else {
                  await ref.read(apiProvider).updateForex(widget.existing!['id'].toString(), body);
                }
              }, success: 'Forex account saved');
              if (!mounted) return;
              setState(() => busy = false);
              if (!ok) return;
              if (!context.mounted) return;
              if (widget.existing != null && Navigator.canPop(context)) Navigator.pop(context);
              widget.onDone();
            },
          ),
        ],
      ),
    );
  }
}
