import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';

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
  int sortColumn = 0;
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

  List<Map<String, dynamic>> sorted() {
    final copy = [...tasks];
    copy.sort((a, b) {
      final left = _sortValue(a);
      final right = _sortValue(b);
      return ascending ? left.compareTo(right) : right.compareTo(left);
    });
    return copy;
  }

  String _sortValue(Map<String, dynamic> task) {
    return switch (sortColumn) {
      1 => task['projectName']?.toString() ?? '',
      2 => task['status']?.toString() ?? '',
      3 => task['priority']?.toString() ?? '',
      4 => task['dueDate']?.toString() ?? '',
      _ => task['title']?.toString() ?? '',
    };
  }

  Future<void> download(String format) async {
    await runAction(context, () async {
      if (format == 'csv') {
        final rows = sorted();
        await saveCsv('joelfinance-tasks', const ['Title', 'Project', 'Status', 'Priority', 'Due', 'Progress'], [
          for (final task in rows)
            [
              task['title']?.toString() ?? '',
              task['projectName']?.toString() ?? '',
              task['status']?.toString() ?? '',
              task['priority']?.toString() ?? '',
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

  @override
  Widget build(BuildContext context) {
    final rows = sorted();
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'My tasks', subtitle: 'Today, upcoming, overdue, and everything else you have scheduled.', action: AddButton(tooltip: 'New task', onPressed: () => openTaskForm(context, ref.read(apiProvider), onSaved: load))),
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
                    labelStyle: TextStyle(color: bucket == item.$1 ? Colors.white : null),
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: isMobile(context) ? double.infinity : 220,
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search tasks'),
                onSubmitted: (value) {
                  query = value;
                  page = 0;
                  load();
                },
              ),
            ),
            DropdownButton<String>(
              value: status,
              items: [
                const DropdownMenuItem(value: '', child: Text('Any status')),
                for (final item in taskStatuses) DropdownMenuItem(value: item.$1, child: Text(item.$2)),
              ],
              onChanged: (value) {
                status = value ?? '';
                page = 0;
                load();
              },
            ),
            DropdownButton<String>(
              value: priority,
              items: [
                const DropdownMenuItem(value: '', child: Text('Any priority')),
                for (final item in taskPriorities) DropdownMenuItem(value: item.$1, child: Text(item.$2)),
              ],
              onChanged: (value) {
                priority = value ?? '';
                page = 0;
                load();
              },
            ),
            FilledButton(onPressed: () => download('csv'), child: const Text('CSV')),
            FilledButton(onPressed: () => download('xlsx'), child: const Text('Excel')),
            FilledButton(onPressed: () => download('pdf'), child: const Text('PDF')),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(['Title', 'Project', 'Status', 'Priority', 'Due'][i] + (sortColumn == i ? (ascending ? ' ↑' : ' ↓') : '')),
                    onPressed: () {
                      setState(() {
                        if (sortColumn == i) {
                          ascending = !ascending;
                        } else {
                          sortColumn = i;
                          ascending = true;
                        }
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        DataBoard(
          columns: const ['Title', 'Project', 'Status', 'Priority', 'Due', 'Progress'],
          rows: [
            for (final task in rows)
              [
                task['title']?.toString() ?? '',
                task['projectName']?.toString() ?? '',
                task['status']?.toString().replaceAll('_', ' ') ?? '',
                task['priority']?.toString() ?? '',
                task['dueDate'] == null ? '' : prettyDate(task['dueDate']),
                percent(task['progressPercent']),
              ],
          ],
          onTap: (index) => openTaskSheet(context, ref.read(apiProvider), rows[index]['id'].toString(), onChanged: load),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('${rows.length} of $total'),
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
