import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';

class ProjectTimelineScreen extends ConsumerStatefulWidget {
  const ProjectTimelineScreen({super.key});

  @override
  ConsumerState<ProjectTimelineScreen> createState() => _ProjectTimelineScreenState();
}

class _ProjectTimelineScreenState extends ConsumerState<ProjectTimelineScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> projects = [];
  List<Map<String, dynamic>> tasks = [];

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
      final listed = await api.projects();
      final page = await api.tasks(bucket: 'all', size: 100);
      if (!mounted) return;
      setState(() {
        projects = listed;
        tasks = asList(page['items']);
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _deleteProject(Map<String, dynamic> project) async {
    final ok = await confirmAction(context, 'Delete ${project['name'] ?? 'this project'} and its tasks?');
    if (!ok || !mounted) return;
    await runAction(context, () => ref.read(apiProvider).deleteProject(project['id'].toString()), success: 'Project deleted');
    load();
  }

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    final removed = await deleteTaskNow(context, ref.read(apiProvider), task);
    if (removed) load();
  }

  @override
  Widget build(BuildContext context) {
    final dated = projects.where((item) => item['startDate'] != null || item['deadline'] != null).toList();
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        const PageHeader(title: 'Timeline', subtitle: 'Project windows and task due dates on one schedule.'),
        const ProjectNav(),
        if (dated.isEmpty) const EmptyView(title: 'No dated projects', message: 'Add a start date or deadline to see a project on the timeline.'),
        for (final project in dated) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => context.go('/projects/workspace/${project['id']}'),
                        child: Text(project['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                    DeleteButton(tooltip: 'Delete project', onPressed: () => _deleteProject(project)),
                  ],
                ),
                const SizedBox(height: 4),
                _Bar(start: parseDate(project['startDate']), end: parseDate(project['deadline']), color: colorOf(project['color'], AppColors.orange), label: '${project['startDate'] ?? '—'} → ${project['deadline'] ?? '—'}'),
                for (final task in tasks.where((item) => item['projectId']?.toString() == project['id']?.toString() && item['dueDate'] != null))
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 12),
                    child: Row(
                      children: [
                        Expanded(child: _Bar(start: parseDate(task['startDate']) ?? parseDate(task['dueDate']), end: parseDate(task['dueDate']), color: AppColors.blue, label: task['title']?.toString() ?? '')),
                        DeleteButton(tooltip: 'Delete task', onPressed: () => _deleteTask(task)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ]),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.start, required this.end, required this.color, required this.label});
  final DateTime? start;
  final DateTime? end;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final from = start ?? end ?? DateTime.now();
    final to = end ?? start ?? from;
    final span = to.difference(from).inDays.abs().clamp(1, 365);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (span / 60).clamp(0.15, 1),
            minHeight: 10,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      ],
    );
  }
}
