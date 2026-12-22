import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool loading = true;
  String? error;
  String preset = 'THIS_MONTH';
  Map<String, dynamic> data = {};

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
      final result = await ref.read(apiProvider).dashboard(preset: preset);
      if (mounted) setState(() => data = result);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _deleteUpcoming(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    final kind = item['kind']?.toString() ?? '';
    final ok = await confirmAction(context, 'Delete this ${kind.toLowerCase()} entry?');
    if (!ok || !mounted) return;
    if (kind == 'INCOME') {
      await runAction(context, () => ref.read(apiProvider).skipIncome(id), success: 'Income deleted');
    } else {
      await runAction(context, () => ref.read(apiProvider).skipExpense(id), success: 'Expense deleted');
    }
    load();
  }

  Future<void> _deleteRecent(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    final kind = item['kind']?.toString() ?? '';
    final ok = await confirmAction(context, kind == 'FOREX' ? 'Delete this trading day?' : 'Delete this ${kind.toLowerCase()} entry?');
    if (!ok || !mounted) return;
    if (kind == 'INCOME') {
      await runAction(context, () => ref.read(apiProvider).skipIncome(id), success: 'Income deleted');
    } else if (kind == 'EXPENSE') {
      await runAction(context, () => ref.read(apiProvider).skipExpense(id), success: 'Expense deleted');
    } else if (kind == 'FOREX') {
      await runAction(context, () => ref.read(apiProvider).deleteJournal(id), success: 'Trading day deleted');
    }
    load();
  }

  @override
  Widget build(BuildContext context) {
    final personal = asMap(data['personal']);
    final forex = asMap(data['forex']);
    final currency = personal['currency']?.toString() ?? 'NAD';
    final forexCurrency = forex['currency']?.toString() ?? 'NAD';
    final forexReady = forex['setupCompleted'] == true;
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'Overview', subtitle: 'Personal cash and forex stay in separate books.', action: IconButton(onPressed: load, icon: const Icon(Icons.refresh_rounded))),
        RangeBar(preset: preset, onChanged: (value) {
          preset = value;
          load();
        }),
        const SizedBox(height: 16),
        Text('Personal finance', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (personal['setupCompleted'] != true)
          const EmptyView(title: 'Personal finance is not set up', message: 'Open Personal Finance to record income, pocket money, and savings.')
        else
          ResponsiveGrid(children: [
            StatCard(label: 'Income', value: money(personal['totalExpectedIncome'], currency: currency), icon: Icons.payments_rounded, color: AppColors.blue),
            StatCard(label: 'Expenses', value: money(asDouble(personal['totalPaidExpenses']) + asDouble(personal['totalCommittedUnpaid']), currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red, hint: 'Subtracted from income'),
            StatCard(label: 'Remaining', value: money(asDouble(personal['totalExpectedIncome']) - asDouble(personal['totalPaidExpenses']) - asDouble(personal['totalCommittedUnpaid']), currency: currency), icon: Icons.account_balance_wallet_rounded, color: AppColors.green, hint: 'Income minus expenses'),
            StatCard(label: 'Actual cash', value: money(personal['actualCash'], currency: currency), icon: Icons.account_balance_wallet_rounded, color: AppColors.green, hint: 'Received income minus paid cash'),
            StatCard(label: 'Received income', value: money(personal['totalReceivedIncome'], currency: currency), icon: Icons.payments_rounded, color: AppColors.green),
            StatCard(label: 'Paid expenses', value: money(personal['totalPaidExpenses'], currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red),
            StatCard(label: 'Still to pay', value: money(personal['totalCommittedUnpaid'], currency: currency), icon: Icons.schedule_rounded, color: AppColors.orange),
            StatCard(label: 'Pocket left', value: money(personal['pocketRemaining'], currency: currency), icon: Icons.wallet_rounded, color: AppColors.blue),
            StatCard(label: 'Projected remaining', value: money(personal['projectedRemaining'], currency: currency), icon: Icons.trending_flat_rounded, color: AppColors.purple, hint: 'Includes planned allocations'),
          ]),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, constraints) {
          final stacked = constraints.maxWidth < 900;
          final charts = [
            ChartCard(title: 'Income vs expenses', child: CashBars(points: asList(data['cashFlow']))),
            ChartCard(title: 'Expenses by category', child: NamedPie(slices: asList(data['expenseBreakdown']))),
          ];
          if (stacked) return Column(children: [charts[0], const SizedBox(height: 12), charts[1]]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: charts[0]), const SizedBox(width: 12), Expanded(child: charts[1])]);
        }),
        const SizedBox(height: 20),
        Text('Forex', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (!forexReady)
          const EmptyView(title: 'No forex account yet', message: 'Open Forex to set a starting balance and begin the daily journal.')
        else ...[
          ResponsiveGrid(children: [
            StatCard(label: forex['accountName']?.toString() ?? 'Account', value: money(forex['currentBalance'], currency: forexCurrency), icon: Icons.candlestick_chart_rounded, color: AppColors.orange, hint: 'Current balance'),
            StatCard(label: 'Today', value: money(forex['dailyProfitLoss'], currency: forexCurrency), icon: Icons.today_rounded, color: asDouble(forex['dailyProfitLoss']) < 0 ? AppColors.red : AppColors.green),
            StatCard(label: 'This range', value: money(forex['monthlyProfitLoss'], currency: forexCurrency), icon: Icons.calendar_month_rounded, color: AppColors.blue),
            StatCard(label: 'Daily target', value: money(forex['dailyTarget'], currency: forexCurrency), icon: Icons.flag_rounded, color: AppColors.purple, hint: forex['tradingStatus']?.toString()),
          ]),
          const SizedBox(height: 12),
          ChartCard(title: 'Account growth', child: BalanceLine(points: asList(data['forexGrowth']))),
        ],
        const SizedBox(height: 16),
        _Alerts(items: asList(data['alerts'])),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, constraints) {
          final stacked = constraints.maxWidth < 900;
          final panels = [
            _Items(title: 'Upcoming income', items: asList(data['upcomingIncome']), currency: currency, onDelete: _deleteUpcoming),
            _Items(title: 'Upcoming expenses', items: asList(data['upcomingExpenses']), currency: currency, onDelete: _deleteUpcoming),
            _Recent(title: 'Recent personal', items: asList(data['recentPersonal']), onDelete: _deleteRecent),
            _Recent(title: 'Recent forex', items: asList(data['recentForex']), onDelete: _deleteRecent),
          ];
          if (stacked) {
            return Column(children: [for (final panel in panels) Padding(padding: const EdgeInsets.only(bottom: 12), child: panel)]);
          }
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [for (final panel in panels) SizedBox(width: (constraints.maxWidth - 12) / 2, child: panel)],
          );
        }),
        const SizedBox(height: 8),
      ]),
    );
  }
}

class _Alerts extends StatelessWidget {
  const _Alerts({required this.items});
  final List<Map<String, dynamic>> items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final item in items)
          Card(
            color: item['severity'] == 'HIGH' ? AppColors.red.withValues(alpha: 0.1) : AppColors.lightOrange,
            child: ListTile(
              leading: Icon(Icons.notifications_active_rounded, color: item['severity'] == 'HIGH' ? AppColors.red : AppColors.orange),
              title: Text(item['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(item['message']?.toString() ?? ''),
            ),
          ),
      ],
    );
  }
}

class _Items extends StatelessWidget {
  const _Items({required this.title, required this.items, required this.currency, required this.onDelete});
  final String title;
  final List<Map<String, dynamic>> items;
  final String currency;
  final Future<void> Function(Map<String, dynamic> item) onDelete;
  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      child: items.isEmpty
          ? const Text('Nothing scheduled in this range.')
          : Column(
              children: [
                for (final item in items.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item['description']?.toString() ?? ''),
                              Text(prettyDate(item['date']), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  MoneyText(item['amount'], currency: item['currency']?.toString() ?? currency),
                                  StatusChip(item['status']?.toString() ?? ''),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if ((item['id']?.toString() ?? '').isNotEmpty)
                          DeleteButton(tooltip: 'Delete', onPressed: () => onDelete(item)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent({required this.title, required this.items, required this.onDelete});
  final String title;
  final List<Map<String, dynamic>> items;
  final Future<void> Function(Map<String, dynamic> item) onDelete;
  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      child: items.isEmpty
          ? const Text('No activity in this range.')
          : Column(
              children: [
                for (final item in items.take(6))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item['description']?.toString() ?? ''),
                    subtitle: Text('${prettyDate(item['date'])} · ${item['section'] ?? ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MoneyText(item['amount'], currency: item['currency']?.toString() ?? 'NAD', signed: true),
                        if ((item['id']?.toString() ?? '').isNotEmpty)
                          DeleteButton(tooltip: 'Delete', onPressed: () => onDelete(item)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
