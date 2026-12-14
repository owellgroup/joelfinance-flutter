import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';

class ProjectDashboardScreen extends ConsumerStatefulWidget {
  const ProjectDashboardScreen({super.key});

  @override
  ConsumerState<ProjectDashboardScreen> createState() => _ProjectDashboardScreenState();
}

class _ProjectDashboardScreenState extends ConsumerState<ProjectDashboardScreen> {
  bool loading = true;
  String? error;
  Map<String, dynamic> data = {};
  List<Map<String, dynamic>> projects = [];
  String query = '';
  String status = '';
  Map<String, dynamic>? search;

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
      final dashboard = await api.projectDashboard();
      final listed = await api.projects(q: query, status: blank(status));
      if (!mounted) return;
      setState(() {
        data = dashboard;
        projects = listed;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> runSearch(String value) async {
    if (value.trim().isEmpty) {
      setState(() => search = null);
      return;
    }
    final result = await ref.read(apiProvider).projectSearch(value.trim());
    if (mounted) setState(() => search = result);
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(
          title: 'Project Management',
          subtitle: 'Projects, tasks, budgets, and deadlines stay separate from personal cash until you link an expense.',
          action: AddButton(tooltip: 'New project', onPressed: () => openProjectForm(context, ref.read(apiProvider), onSaved: load)),
        ),
        const ProjectNav(),
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search projects, tasks, and notes'),
          onSubmitted: runSearch,
        ),
        const SizedBox(height: 12),
        if (search != null) _SearchResults(result: search!, onOpen: (id) => context.go('/projects/workspace/$id')),
        ResponsiveGrid(children: [
          StatCard(label: 'Projects', value: '${data['totalProjects'] ?? 0}', icon: Icons.account_tree_rounded, color: AppColors.orange),
          StatCard(label: 'Active', value: '${data['activeProjects'] ?? 0}', icon: Icons.play_circle_rounded, color: AppColors.green),
          StatCard(label: 'Completed', value: '${data['completedProjects'] ?? 0}', icon: Icons.check_circle_rounded, color: AppColors.blue),
          StatCard(label: 'On hold', value: '${data['onHoldProjects'] ?? 0}', icon: Icons.pause_circle_rounded, color: AppColors.purple),
          StatCard(label: 'Overdue projects', value: '${data['overdueProjects'] ?? 0}', icon: Icons.warning_rounded, color: AppColors.red),
          StatCard(label: 'Open tasks', value: '${data['pendingTasks'] ?? 0}', icon: Icons.checklist_rounded, color: AppColors.black),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, constraints) {
          final charts = [
            ChartCard(title: 'Completion', child: NamedPie(slices: _counts(data['completion']))),
            ChartCard(title: 'Task status', child: NamedPie(slices: _counts(data['taskStatus']))),
            ChartCard(title: 'Priority', child: NamedPie(slices: _counts(data['priorities']))),
          ];
          if (constraints.maxWidth < 900) return Column(children: [for (final chart in charts) Padding(padding: const EdgeInsets.only(bottom: 12), child: chart)]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final chart in charts) Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: chart))]);
        }),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: Text('All projects', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            DropdownButton<String>(
              value: status,
              items: const [
                DropdownMenuItem(value: '', child: Text('All statuses')),
                DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                DropdownMenuItem(value: 'COMPLETED', child: Text('Completed')),
                DropdownMenuItem(value: 'ON_HOLD', child: Text('On hold')),
                DropdownMenuItem(value: 'ARCHIVED', child: Text('Archived')),
              ],
              onChanged: (value) {
                status = value ?? '';
                load();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(hintText: 'Filter by name'),
          onSubmitted: (value) {
            query = value;
            load();
          },
        ),
        const SizedBox(height: 12),
        if (projects.isEmpty)
          const EmptyView(title: 'No projects yet', message: 'Use New project to create the first one.')
        else
          Column(
            children: [
              for (final item in projects)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text('${item['category'] ?? 'No category'} · ${(item['status'] ?? '').toString().replaceAll('_', ' ')} · ${item['priority'] ?? ''}'),
                        Text('Deadline ${item['deadline'] == null ? 'not set' : prettyDate(item['deadline'])} · ${percent(item['progressPercent'])}'),
                        Wrap(
                          children: [
                            TextButton(onPressed: () => openProjectForm(context, ref.read(apiProvider), existing: item, onSaved: load), child: const Text('Edit')),
                            TextButton(onPressed: () => context.go('/projects/workspace/${item['id']}'), child: const Text('Open')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        DataBoard(
          columns: const ['Project', 'Category', 'Status', 'Priority', 'Deadline', 'Progress', 'Budget', 'Spent'],
          rows: [
            for (final item in projects)
              [
                item['name']?.toString() ?? '',
                item['category']?.toString() ?? '',
                item['status']?.toString().replaceAll('_', ' ') ?? '',
                item['priority']?.toString() ?? '',
                item['deadline'] == null ? '' : prettyDate(item['deadline']),
                percent(item['progressPercent']),
                money(item['estimatedBudget'], currency: item['currency']?.toString() ?? 'NAD'),
                money(item['actualSpending'], currency: item['currency']?.toString() ?? 'NAD'),
              ],
          ],
          onTap: (index) => context.go('/projects/workspace/${projects[index]['id']}'),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Needs attention',
          child: _TaskList(items: asList(data['attention']), onOpen: (id) => openTaskSheet(context, ref.read(apiProvider), id, onChanged: load)),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Recent activity',
          child: asList(data['activity']).isEmpty
              ? const Text('Activity appears after you create or change a project.')
              : Column(
                  children: [
                    for (final item in asList(data['activity']))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item['description']?.toString() ?? ''),
                        subtitle: Text('${item['projectName'] ?? ''} · ${item['createdAt'] ?? ''}'),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }

  List<Map<String, dynamic>> _counts(dynamic value) {
    return asList(value).map((item) => {'name': item['name'], 'amount': item['count'], 'color': item['color']}).toList();
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.result, required this.onOpen});
  final Map<String, dynamic> result;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final projects = asList(result['projects']);
    final tasks = asList(result['tasks']);
    final notes = asList(result['notes']);
    if (projects.isEmpty && tasks.isEmpty && notes.isEmpty) {
      return const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('No matches.'));
    }
    return SectionCard(
      title: 'Search results',
      child: Column(
        children: [
          for (final item in projects)
            ListTile(contentPadding: EdgeInsets.zero, title: Text(item['name']?.toString() ?? ''), subtitle: const Text('Project'), onTap: () => onOpen(item['id'].toString())),
          for (final item in tasks) ListTile(contentPadding: EdgeInsets.zero, title: Text(item['title']?.toString() ?? ''), subtitle: Text(item['projectName']?.toString() ?? 'Task')),
          for (final item in notes) ListTile(contentPadding: EdgeInsets.zero, title: Text(item['title']?.toString() ?? ''), subtitle: const Text('Note')),
        ],
      ),
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({required this.items, required this.onOpen});
  final List<Map<String, dynamic>> items;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Text('No tasks need attention.');
    return Column(
      children: [
        for (final item in items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item['title']?.toString() ?? ''),
            subtitle: Text('${item['projectName'] ?? 'No project'} · ${item['dueDate'] == null ? 'No due date' : prettyDate(item['dueDate'])}'),
            trailing: StatusChip(item['status']?.toString() ?? ''),
            onTap: () => onOpen(item['id'].toString()),
          ),
      ],
    );
  }
}
