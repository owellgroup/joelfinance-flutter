import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';

class ProjectReportsScreen extends ConsumerStatefulWidget {
  const ProjectReportsScreen({super.key});

  @override
  ConsumerState<ProjectReportsScreen> createState() => _ProjectReportsScreenState();
}

class _ProjectReportsScreenState extends ConsumerState<ProjectReportsScreen> {
  bool loading = true;
  String? error;
  Map<String, dynamic> data = {};
  List<Map<String, dynamic>> projects = [];
  String projectId = '';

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
      final analytics = await api.projectAnalytics(projectId: blank(projectId));
      final listed = await api.projects();
      if (!mounted) return;
      setState(() {
        data = analytics;
        projects = listed;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, dynamic>> slices(dynamic value) {
    return asList(value).map((item) => {'name': item['name'], 'amount': item['count'], 'color': item['color']}).toList();
  }

  Future<void> download(String format) async {
    await runAction(context, () async {
      final bytes = await ref.read(apiProvider).exportProjects(format, projectId: blank(projectId));
      await saveBytes('joelfinance-projects', format, bytes);
    }, success: 'Report saved');
  }

  @override
  Widget build(BuildContext context) {
    final options = [('', 'All projects'), for (final item in projects) (item['id'].toString(), item['name'].toString())];
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        const PageHeader(title: 'Project reports', subtitle: 'Completion, overdue work, and budget use. Downloads use the same figures.'),
        const ProjectNav(),
        if (options.length > 1)
          ChoiceField(label: 'Project', value: projectId, options: options, onChanged: (value) {
            projectId = value;
            load();
          }),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(onPressed: () => download('csv'), child: const Text('CSV')),
            FilledButton(onPressed: () => download('xlsx'), child: const Text('Excel')),
            FilledButton(onPressed: () => download('pdf'), child: const Text('PDF / print')),
          ],
        ),
        const SizedBox(height: 12),
        ResponsiveGrid(children: [
          StatCard(label: 'Projects', value: '${data['totalProjects'] ?? 0}', icon: Icons.account_tree_rounded, color: AppColors.orange),
          StatCard(label: 'Completed tasks', value: '${data['completedTasks'] ?? 0}', icon: Icons.check_circle_rounded, color: AppColors.green),
          StatCard(label: 'Overdue tasks', value: '${data['overdueTasks'] ?? 0}', icon: Icons.warning_rounded, color: AppColors.red),
          StatCard(label: 'Avg completion', value: percent(data['averageCompletion']), icon: Icons.donut_large_rounded, color: AppColors.blue),
          StatCard(label: 'Task completion', value: percent(data['taskCompletionRate']), icon: Icons.task_alt_rounded, color: AppColors.purple),
          StatCard(label: 'Budget use', value: percent(data['budgetUtilization']), icon: Icons.payments_rounded, color: AppColors.black),
        ]),
        const SizedBox(height: 12),
        ChartCard(title: 'Tasks by status', child: NamedPie(slices: slices(data['tasksByStatus']))),
        const SizedBox(height: 12),
        ChartCard(title: 'Tasks by priority', child: NamedPie(slices: slices(data['tasksByPriority']))),
        const SizedBox(height: 12),
        ChartCard(title: 'Projects by category', child: NamedPie(slices: slices(data['projectsByCategory']))),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Completion over time',
          child: asList(data['completionOverTime']).isEmpty
              ? const Text('Completed and overdue counts appear as tasks move through the year.')
              : DataBoard(
                  columns: const ['Month', 'Completed', 'Overdue'],
                  rows: [
                    for (final item in asList(data['completionOverTime'])) [item['label']?.toString() ?? '', '${item['completed'] ?? 0}', '${item['overdue'] ?? 0}'],
                  ],
                ),
        ),
      ]),
    );
  }
}
