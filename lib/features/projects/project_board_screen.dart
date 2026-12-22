import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';
import 'project_ui.dart';

class ProjectBoardScreen extends ConsumerStatefulWidget {
  const ProjectBoardScreen({super.key});

  @override
  ConsumerState<ProjectBoardScreen> createState() => _ProjectBoardScreenState();
}

class _ProjectBoardScreenState extends ConsumerState<ProjectBoardScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> tasks = [];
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
      final page = await api.tasks(projectId: blank(projectId), size: 100);
      final listed = await api.projects();
      if (!mounted) return;
      setState(() {
        tasks = asList(page['items']);
        projects = listed;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, dynamic>> columnOf(String status) {
    if (status == 'OTHER') {
      const known = {'BACKLOG', 'TODO', 'IN_PROGRESS', 'IN_REVIEW', 'BLOCKED', 'COMPLETED'};
      return tasks.where((item) => !known.contains(item['status']?.toString())).toList();
    }
    return tasks.where((item) => item['status']?.toString() == status).toList();
  }

  Future<void> move(Map<String, dynamic> task, String status) async {
    if (task['status'] == status || status == 'OTHER') return;
    await runAction(context, () async {
      await changeTaskStatus(context, ref.read(apiProvider), task['id'].toString(), status);
    });
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) {
    final options = [('', 'All projects'), for (final item in projects) (item['id'].toString(), item['name'].toString())];
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Board',
            subtitle: 'Drag a card to change its status. The new status is saved immediately.',
            action: AddButton(tooltip: 'New task', onPressed: () => openTaskForm(context, ref.read(apiProvider), projectId: blank(projectId), onSaved: load)),
          ),
          const ProjectNav(),
          if (options.length > 1)
            ChoiceField(label: 'Project', value: projectId, options: options, onChanged: (value) {
              projectId = value;
              load();
            }),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final column in kanbanColumns)
                  SizedBox(
                    width: isMobile(context) ? 260 : 300,
                    child: DragTarget<Map<String, dynamic>>(
                      onAcceptWithDetails: (details) => move(details.data, column.$1),
                      builder: (context, candidate, rejected) {
                        final items = columnOf(column.$1);
                        return Card(
                          color: candidate.isEmpty ? null : AppColors.orange.withValues(alpha: 0.12),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.circle, size: 10, color: taskStatusColor(column.$1)),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(column.$2, style: const TextStyle(fontWeight: FontWeight.w800))),
                                    Pill('${items.length}', taskStatusColor(column.$1)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: ListView(
                                    children: [
                                      for (final task in items)
                                        Draggable<Map<String, dynamic>>(
                                          data: task,
                                          feedback: Material(child: SizedBox(width: 240, child: _Card(task: task))),
                                          childWhenDragging: Opacity(opacity: 0.35, child: _Card(task: task)),
                                          child: _Card(
                                            task: task,
                                            onTap: () => openTaskSheet(context, ref.read(apiProvider), task['id'].toString(), onChanged: load),
                                            onStatus: (status) => move(task, status),
                                            onDelete: () async {
                                              final removed = await deleteTaskNow(context, ref.read(apiProvider), task);
                                              if (removed && mounted) load();
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.task, this.onTap, this.onStatus, this.onDelete});
  final Map<String, dynamic> task;
  final VoidCallback? onTap;
  final ValueChanged<String>? onStatus;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: hexColor(task['projectColor'], AppColors.muted), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(task['projectName']?.toString() ?? 'No project', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TaskStatusMenu(status: task['status']?.toString() ?? '', onChanged: onStatus),
                  Pill(optionLabel(taskPriorities, task['priority']?.toString() ?? ''), priorityColor(task['priority']?.toString() ?? '')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.event_rounded, size: 14, color: task['overdue'] == true && task['status'] != 'COMPLETED' ? AppColors.red : AppColors.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      task['dueDate'] == null ? 'No due date' : 'Due ${prettyDate(task['dueDate'])}',
                      style: TextStyle(fontSize: 12, color: task['overdue'] == true && task['status'] != 'COMPLETED' ? AppColors.red : null),
                    ),
                  ),
                  Text(percent(task['progressPercent']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  if (onDelete != null) DeleteButton(tooltip: 'Delete task', onPressed: onDelete!),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
