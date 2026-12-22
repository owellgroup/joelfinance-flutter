import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class PerformanceScreen extends ConsumerStatefulWidget {
  const PerformanceScreen({super.key});

  @override
  ConsumerState<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends ConsumerState<PerformanceScreen> {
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

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ref.read(apiProvider).forexOverview(accountId: accountId, preset: preset);
      final accounts = asList(result['accounts']);
      accountId ??= accounts.isEmpty ? null : accounts.first['id']?.toString();
      if (mounted) setState(() => overview = result);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = asList(overview['accounts']);
    final snapshot = asMap(overview['snapshot']);
    final currency = snapshot['currency']?.toString() ?? 'NAD';
    final journal = asList(overview['journal']);
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: accounts.isEmpty
          ? const EmptyView(title: 'No performance yet', message: 'Create a forex account and record trading days to see results.')
          : PageBody(children: [
              const PageHeader(title: 'Performance', subtitle: 'Results come from the daily journal. Fees are already inside the net figure.'),
              if (accounts.length > 1)
                ChoiceField(label: 'Account', value: accountId ?? '', options: [for (final item in accounts) (item['id'].toString(), item['name'].toString())], onChanged: (value) { accountId = value; load(); }),
              RangeBar(preset: preset, onChanged: (value) { preset = value; load(); }),
              const SizedBox(height: 12),
              ResponsiveGrid(children: [
                StatCard(label: 'Net in range', value: money(snapshot['monthlyProfitLoss'], currency: currency), icon: Icons.show_chart_rounded, color: AppColors.blue),
                StatCard(label: 'Win days', value: '${snapshot['winDays'] ?? 0}', icon: Icons.thumb_up_rounded, color: AppColors.green),
                StatCard(label: 'Loss days', value: '${snapshot['lossDays'] ?? 0}', icon: Icons.thumb_down_rounded, color: AppColors.red),
                StatCard(label: 'Flat days', value: '${snapshot['flatDays'] ?? 0}', icon: Icons.horizontal_rule_rounded, color: AppColors.muted),
                StatCard(label: 'Target progress', value: percent(snapshot['targetPercent']), icon: Icons.flag_rounded, color: AppColors.orange),
                StatCard(label: 'Loss limit used', value: percent(snapshot['lossUtilization']), icon: Icons.shield_rounded, color: AppColors.purple),
              ]),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, constraints) {
                final charts = [
                  ChartCard(title: 'Balance', child: BalanceLine(points: asList(overview['actualGrowth']))),
                  ChartCard(title: 'Profit and loss', child: NamedPie(slices: asList(overview['profitVsLoss']))),
                  ChartCard(title: 'Monthly result', child: CashBars(points: asList(overview['monthlyPerformance']))),
                ];
                if (constraints.maxWidth < 900) {
                  return Column(children: [for (final chart in charts) Padding(padding: const EdgeInsets.only(bottom: 12), child: chart)]);
                }
                return Column(children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: charts[0]), const SizedBox(width: 12), Expanded(child: charts[1])]),
                  const SizedBox(height: 12),
                  charts[2],
                ]);
              }),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Journal',
                child: journal.isEmpty
                    ? const Text('No days in this range.')
                    : isMobile(context)
                        ? Column(children: [for (final day in journal) _mobileDay(day, currency)])
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowColor: WidgetStateProperty.all(AppColors.black),
                              headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              columns: const [
                                DataColumn(label: Text('Date')),
                                DataColumn(label: Text('Open'), numeric: true),
                                DataColumn(label: Text('Profit'), numeric: true),
                                DataColumn(label: Text('Loss'), numeric: true),
                                DataColumn(label: Text('Fees'), numeric: true),
                                DataColumn(label: Text('Net'), numeric: true),
                                DataColumn(label: Text('Close'), numeric: true),
                                DataColumn(label: Text('Status')),
                                DataColumn(label: Text('')),
                              ],
                              rows: [
                                for (final day in journal)
                                  DataRow(cells: [
                                    DataCell(Text(prettyDate(day['date']))),
                                    DataCell(Text(money(day['openingBalance'], currency: currency))),
                                    DataCell(Text(money(day['profit'], currency: currency))),
                                    DataCell(Text(money(day['loss'], currency: currency))),
                                    DataCell(Text(money(day['fees'], currency: currency))),
                                    DataCell(Text(money(day['netResult'], currency: currency))),
                                    DataCell(Text(money(day['closingBalance'], currency: currency))),
                                    DataCell(StatusChip(day['targetStatus']?.toString() ?? '')),
                                    DataCell(DeleteButton(tooltip: 'Delete trading day', onPressed: () => _deleteDay(day))),
                                  ]),
                              ],
                            ),
                          ),
              ),
            ]),
    );
  }

  Future<void> _deleteDay(Map<String, dynamic> day) async {
    final ok = await confirmAction(context, 'Delete ${prettyDate(day['date'])}? Later days will be rebuilt from the new chain.');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteJournal(day['id'].toString()), success: 'Trading day deleted');
    load();
  }

  Widget _mobileDay(Map<String, dynamic> day, String currency) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(prettyDate(day['date']), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('Net ${money(day['netResult'], currency: currency)} · close ${money(day['closingBalance'], currency: currency)}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(day['targetStatus']?.toString() ?? ''),
            DeleteButton(tooltip: 'Delete trading day', onPressed: () => _deleteDay(day)),
          ],
        ),
      ),
    );
  }
}
