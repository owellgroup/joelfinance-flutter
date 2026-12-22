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
import 'project_ui.dart';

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

  Future<void> changeStatus(Map<String, dynamic> task, String next) async {
    await setTaskStatus(context, ref.read(apiProvider), task, next);
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) {
    final attention = asList(data['attention']);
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
        const SizedBox(height: 14),
        if (search != null) ...[
          _SearchResults(result: search!, onOpen: (id) => context.go('/projects/workspace/$id')),
          const SizedBox(height: 14),
        ],
        StatStrip(tiles: [
          StatTile(label: 'Projects', value: '${data['totalProjects'] ?? 0}', icon: Icons.account_tree_rounded, color: AppColors.orange),
          StatTile(label: 'Active', value: '${data['activeProjects'] ?? 0}', icon: Icons.play_circle_rounded, color: AppColors.green),
          StatTile(label: 'Completed', value: '${data['completedProjects'] ?? 0}', icon: Icons.check_circle_rounded, color: AppColors.blue),
          StatTile(label: 'On hold', value: '${data['onHoldProjects'] ?? 0}', icon: Icons.pause_circle_rounded, color: AppColors.purple),
          StatTile(label: 'Overdue', value: '${data['overdueProjects'] ?? 0}', icon: Icons.warning_rounded, color: AppColors.red),
          StatTile(label: 'Open tasks', value: '${data['pendingTasks'] ?? 0}', icon: Icons.checklist_rounded, color: AppColors.black),
        ]),
        const SizedBox(height: 14),
        CardWrap(minWidth: 280, children: [
          ChartCard(title: 'Completion', child: NamedPie(slices: _counts(data['completion']))),
          ChartCard(title: 'Task status', child: NamedPie(slices: _counts(data['taskStatus']))),
          ChartCard(title: 'Priority', child: NamedPie(slices: _counts(data['priorities']))),
        ]),
        const SizedBox(height: 20),
        Text('Projects (${projects.length})', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in const [('', 'All'), ('ACTIVE', 'Active'), ('COMPLETED', 'Completed'), ('ON_HOLD', 'On hold'), ('ARCHIVED', 'Archived')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(item.$2),
                    selected: status == item.$1,
                    selectedColor: AppColors.orange,
                    labelStyle: TextStyle(color: status == item.$1 ? Colors.white : null, fontWeight: FontWeight.w600),
                    onSelected: (_) {
                      status = item.$1;
                      load();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.filter_list_rounded), hintText: 'Filter projects by name'),
          onSubmitted: (value) {
            query = value;
            load();
          },
        ),
        const SizedBox(height: 14),
        if (projects.isEmpty)
          const EmptyView(title: 'No projects yet', message: 'Use New project to create the first one.')
        else
          CardWrap(
            minWidth: 340,
            children: [
              for (final item in projects)
                ProjectCard(
                  project: item,
                  onOpen: () => context.go('/projects/workspace/${item['id']}'),
                  onEdit: () => openProjectForm(context, ref.read(apiProvider), existing: item, onSaved: load),
                  onDelete: () async {
                    final ok = await confirmAction(context, 'Delete ${item['name'] ?? 'this project'} and its tasks?');
                    if (!ok || !context.mounted) return;
                    await runAction(context, () => ref.read(apiProvider).deleteProject(item['id'].toString()), success: 'Project deleted');
                    load();
                  },
                ),
            ],
          ),
        const SizedBox(height: 22),
        Text('Needs attention', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Overdue and due-soon tasks. Tap a status to update it.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        if (attention.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Row(children: [Icon(Icons.check_circle_rounded, color: AppColors.green), SizedBox(width: 10), Expanded(child: Text('Nothing needs attention right now.'))])))
        else
          TaskTable(
            tasks: attention,
            onOpen: (task) => openTaskSheet(context, ref.read(apiProvider), task['id'].toString(), onChanged: load),
            onStatus: changeStatus,
            onDelete: (task) async {
              final removed = await deleteTaskNow(context, ref.read(apiProvider), task);
              if (removed && mounted) load();
            },
          ),
        const SizedBox(height: 22),
        Text('Recent activity', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _Activity(items: asList(data['activity'])),
        const SizedBox(height: 16),
      ]),
    );
  }

  List<Map<String, dynamic>> _counts(dynamic value) {
    return asList(value).map((item) => {'name': item['name'], 'amount': item['count'], 'color': item['color']}).toList();
  }
}

class _Activity extends StatelessWidget {
  const _Activity({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Activity appears after you create or change a project.')));
    }
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: lineColor(context)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: AppColors.orange.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: const Icon(Icons.bolt_rounded, size: 18, color: AppColors.orange),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(items[i]['description']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if ((items[i]['projectName']?.toString() ?? '').isNotEmpty) items[i]['projectName'].toString(),
                            _when(items[i]['createdAt']),
                          ].where((part) => part.isNotEmpty).join(' · '),
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _when(dynamic value) {
    final text = value?.toString() ?? '';
    if (text.length < 10) return text;
    return prettyDate(text.substring(0, 10));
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
      return const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No matches.')));
    }
    return SectionCard(
      title: 'Search results',
      child: Column(
        children: [
          for (final item in projects)
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.folder_rounded, color: AppColors.orange), title: Text(item['name']?.toString() ?? ''), subtitle: const Text('Project'), onTap: () => onOpen(item['id'].toString())),
          for (final item in tasks)
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.checklist_rounded, color: AppColors.blue), title: Text(item['title']?.toString() ?? ''), subtitle: Text(item['projectName']?.toString() ?? 'Task')),
          for (final item in notes)
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.sticky_note_2_rounded, color: AppColors.purple), title: Text(item['title']?.toString() ?? ''), subtitle: const Text('Note')),
        ],
      ),
    );
  }
}
