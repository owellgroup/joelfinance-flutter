import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool loading = true;
  String? error;
  String module = 'personal';
  String report = 'cashflow';
  String preset = 'THIS_MONTH';
  String? accountId;
  List<Map<String, dynamic>> accounts = [];
  Map<String, dynamic> table = {};

  static const personalReports = [
    ('cashflow', 'Cash flow'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
    ('yearly-expense', 'Yearly expenses'),
    ('savings', 'Savings'),
    ('category', 'Categories'),
    ('pocket', 'Pocket money'),
  ];

  static const forexReports = [
    ('journal', 'Journal'),
    ('weekly', 'Weekly'),
    ('monthly', 'Monthly'),
    ('yearly', 'Yearly'),
    ('growth', 'Growth'),
    ('pnl', 'Profit and loss'),
    ('targets', 'Targets'),
    ('million', 'Million path'),
  ];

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
      if (accounts.isEmpty) accounts = await api.forexAccounts();
      accountId ??= accounts.isEmpty ? null : accounts.first['id']?.toString();
      final result = await api.report(module, report: report, accountId: module == 'forex' ? accountId : null, preset: preset);
      if (mounted) setState(() => table = result);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> download(String format) async {
    await runAction(context, () async {
      final bytes = await ref.read(apiProvider).export(module: module, format: format, report: report, accountId: module == 'forex' ? accountId : null, preset: preset);
      final mime = switch (format) {
        'xlsx' => MimeType.microsoftExcel,
        'pdf' => MimeType.pdf,
        _ => MimeType.csv,
      };
      await FileSaver.instance.saveFile(name: 'joelfinance-$module-$report', bytes: Uint8List.fromList(bytes), fileExtension: format, mimeType: mime);
    }, success: 'Report downloaded');
  }

  String _rowId(int index) {
    final ids = table['rowIds'] as List?;
    if (ids == null || index >= ids.length) return '';
    return ids[index]?.toString() ?? '';
  }

  String _rowKind(int index) {
    final kinds = table['rowKinds'] as List?;
    if (kinds == null || index >= kinds.length) return '';
    return kinds[index]?.toString() ?? '';
  }

  Future<void> _deleteRow(int index) async {
    final id = _rowId(index);
    final kind = _rowKind(index);
    if (id.isEmpty || kind.isEmpty) return;
    final ok = await confirmAction(context, 'Delete this ${kind.toLowerCase()} record?');
    if (!ok || !mounted) return;
    final api = ref.read(apiProvider);
    await runAction(context, () async {
      switch (kind) {
        case 'INCOME':
          await api.skipIncome(id);
        case 'EXPENSE':
          await api.skipExpense(id);
        case 'POCKET':
          await api.deletePocket(id);
        case 'GOAL':
          await api.deleteGoal(id);
        case 'JOURNAL':
          await api.deleteJournal(id);
        case 'PROJECT':
          await api.deleteProject(id);
        case 'TASK':
          await api.deleteTask(id);
      }
    }, success: 'Record deleted');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final options = module == 'forex' ? forexReports : personalReports;
    final columns = (table['columns'] as List?)?.map((item) => item.toString()).toList() ?? [];
    final rows = (table['rows'] as List?)?.map((row) => (row as List).map((cell) => cell.toString()).toList()).toList() ?? [];
    final totals = (table['totals'] as List?)?.map((item) => item.toString()).toList() ?? [];
    final canDeleteAny = [for (var i = 0; i < rows.length; i++) _rowId(i)].any((id) => id.isNotEmpty);
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        const PageHeader(title: 'Reports', subtitle: 'Preview the same numbers that download to CSV, Excel, or PDF.'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(label: const Text('Personal'), selected: module == 'personal', selectedColor: AppColors.orange, onSelected: (_) { module = 'personal'; report = 'cashflow'; load(); }),
            ChoiceChip(label: const Text('Forex'), selected: module == 'forex', selectedColor: AppColors.orange, onSelected: (_) { module = 'forex'; report = 'journal'; load(); }),
          ],
        ),
        const SizedBox(height: 12),
        ChoiceField(label: 'Report', value: report, options: options, onChanged: (value) { report = value; load(); }),
        if (module == 'forex' && accounts.isNotEmpty)
          ChoiceField(label: 'Account', value: accountId ?? accounts.first['id'].toString(), options: [for (final item in accounts) (item['id'].toString(), item['name'].toString())], onChanged: (value) { accountId = value; load(); }),
        RangeBar(preset: preset, onChanged: (value) { preset = value; load(); }),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: () => download('csv'), child: const Text('CSV')),
            FilledButton(onPressed: () => download('xlsx'), child: const Text('Excel')),
            FilledButton(onPressed: () => download('pdf'), child: const Text('PDF')),
          ],
        ),
        const SizedBox(height: 12),
        Text(table['title']?.toString() ?? 'Report', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const EmptyView(title: 'Nothing to report', message: 'This range has no rows yet.')
        else if (isMobile(context))
          Column(
            children: [
              for (var index = 0; index < rows.length; index++)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < columns.length && i < rows[index].length; i++)
                          Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${columns[i]}: ${rows[index][i]}')),
                        if (_rowId(index).isNotEmpty) Align(alignment: Alignment.centerRight, child: DeleteButton(onPressed: () => _deleteRow(index))),
                      ],
                    ),
                  ),
                ),
            ],
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(AppColors.black),
                headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                columns: [
                  for (final column in columns) DataColumn(label: Text(column)),
                  if (canDeleteAny) const DataColumn(label: Text('')),
                ],
                rows: [
                  for (var index = 0; index < rows.length; index++)
                    DataRow(cells: [
                      for (final cell in rows[index]) DataCell(Text(cell)),
                      if (canDeleteAny) DataCell(_rowId(index).isEmpty ? const SizedBox.shrink() : DeleteButton(onPressed: () => _deleteRow(index))),
                    ]),
                  if (totals.isNotEmpty)
                    DataRow(cells: [
                      for (final cell in [
                        ...totals,
                        for (var i = totals.length; i < columns.length; i++) '',
                      ].take(columns.length))
                        DataCell(Text(cell, style: const TextStyle(fontWeight: FontWeight.w800))),
                      if (canDeleteAny) const DataCell(SizedBox.shrink()),
                    ]),
                ],
              ),
            ),
          ),
      ]),
    );
  }
}
