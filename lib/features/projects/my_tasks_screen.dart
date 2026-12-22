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

class MyTasksScreen extends ConsumerStatefulWidget {
  const MyTasksScreen({super.key});

  @override
  ConsumerState<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends ConsumerState<MyTasksScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> tasks = [];
  String bucket = 'today';
  String query = '';
  String status = '';
  String priority = '';
  String sortKey = 'due';
  bool ascending = true;
  int page = 0;
  int total = 0;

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
      final result = await ref.read(apiProvider).tasks(q: query, status: blank(status), priority: blank(priority), bucket: bucket, page: page, size: 50);
      if (!mounted) return;
      setState(() {
        tasks = asList(result['items']);
        total = (result['total'] as num?)?.toInt() ?? tasks.length;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void sortBy(String key) {
    setState(() {
      if (sortKey == key) {
        ascending = !ascending;
      } else {
        sortKey = key;
        ascending = true;
      }
    });
  }

  Future<void> changeStatus(Map<String, dynamic> task, String next) async {
    await setTaskStatus(context, ref.read(apiProvider), task, next);
    if (mounted) load();
  }

  Future<void> download(String format) async {
    await runAction(context, () async {
      if (format == 'csv') {
        final rows = sortTasks(tasks, sortKey, ascending);
        await saveCsv('joelfinance-tasks', const ['Title', 'Project', 'Status', 'Priority', 'Start', 'Due', 'Progress'], [
          for (final task in rows)
            [
              task['title']?.toString() ?? '',
              task['projectName']?.toString() ?? '',
              task['status']?.toString() ?? '',
              task['priority']?.toString() ?? '',
              task['startDate']?.toString() ?? '',
              task['dueDate']?.toString() ?? '',
              task['progressPercent']?.toString() ?? '',
            ],
        ]);
      } else {
        final bytes = await ref.read(apiProvider).exportTasks(format);
        await saveBytes('joelfinance-tasks', format, bytes);
      }
    }, success: 'Task export saved');
  }

  Widget dropdown(String label, String value, String anyLabel, List<(String, String)> options, ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        DropdownMenuItem(value: '', child: Text(anyLabel)),
        for (final item in options) DropdownMenuItem(value: item.$1, child: Text(item.$2, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (next) {
        onChanged(next ?? '');
        page = 0;
        load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = sortTasks(tasks, sortKey, ascending);
    final phone = isMobile(context);
    final search = TextField(
      decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search tasks', isDense: true),
      onSubmitted: (value) {
        query = value;
        page = 0;
        load();
      },
    );
    final statusFilter = dropdown('Status', status, 'Any status', taskStatuses, (value) => status = value);
    final priorityFilter = dropdown('Priority', priority, 'Any priority', taskPriorities, (value) => priority = value);
    final export = PopupMenuButton<String>(
      tooltip: 'Export tasks',
      onSelected: download,
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'xlsx', child: Text('Excel (.xlsx)')),
        PopupMenuItem(value: 'csv', child: Text('CSV')),
        PopupMenuItem(value: 'pdf', child: Text('PDF')),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(border: Border.all(color: lineColor(context)), borderRadius: BorderRadius.circular(12)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.download_rounded, size: 18), SizedBox(width: 6), Text('Export', style: TextStyle(fontWeight: FontWeight.w700))]),
      ),
    );

    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'My tasks', subtitle: 'Every task as a sheet. Tap a row for full details, tap a status to change it.', action: AddButton(tooltip: 'New task', onPressed: () => openTaskForm(context, ref.read(apiProvider), onSaved: load))),
        const ProjectNav(),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in const [('today', 'Today'), ('upcoming', 'Upcoming'), ('overdue', 'Overdue'), ('completed', 'Completed'), ('unscheduled', 'Unscheduled'), ('all', 'All')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(item.$2),
                    selected: bucket == item.$1,
                    selectedColor: AppColors.orange,
                    labelStyle: TextStyle(color: bucket == item.$1 ? Colors.white : null, fontWeight: FontWeight.w600),
                    onSelected: (_) {
                      bucket = item.$1;
                      page = 0;
                      load();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (phone) ...[
          search,
          const SizedBox(height: 10),
          Row(children: [Expanded(child: statusFilter), const SizedBox(width: 10), Expanded(child: priorityFilter)]),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: sortKey,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sort by', isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'title', child: Text('Task')),
                    DropdownMenuItem(value: 'project', child: Text('Project')),
                    DropdownMenuItem(value: 'status', child: Text('Status')),
                    DropdownMenuItem(value: 'priority', child: Text('Priority')),
                    DropdownMenuItem(value: 'start', child: Text('Start date')),
                    DropdownMenuItem(value: 'due', child: Text('Due date')),
                    DropdownMenuItem(value: 'progress', child: Text('Progress')),
                  ],
                  onChanged: (value) => setState(() => sortKey = value ?? 'due'),
                ),
              ),
              IconButton(tooltip: ascending ? 'Ascending' : 'Descending', onPressed: () => setState(() => ascending = !ascending), icon: Icon(ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded)),
              export,
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(flex: 3, child: search),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: statusFilter),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: priorityFilter),
              const SizedBox(width: 10),
              export,
            ],
          ),
        const SizedBox(height: 12),
        TaskCounts(tasks: tasks),
        const SizedBox(height: 12),
        TaskTable(
          tasks: rows,
          sortKey: sortKey,
          ascending: ascending,
          onSort: sortBy,
          onOpen: (task) => openTaskSheet(context, ref.read(apiProvider), task['id'].toString(), onChanged: load),
          onStatus: changeStatus,
          onDelete: (task) async {
            final removed = await deleteTaskNow(context, ref.read(apiProvider), task);
            if (removed && mounted) load();
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('${rows.length} of $total', style: const TextStyle(color: AppColors.muted)),
            const Spacer(),
            IconButton(onPressed: page == 0 ? null : () { page -= 1; load(); }, icon: const Icon(Icons.chevron_left_rounded)),
            Text('${page + 1}'),
            IconButton(onPressed: (page + 1) * 50 >= total ? null : () { page += 1; load(); }, icon: const Icon(Icons.chevron_right_rounded)),
          ],
        ),
      ]),
    );
  }
}
