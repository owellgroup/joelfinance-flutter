import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';

Color hexColor(dynamic value, [Color fallback = AppColors.orange]) {
  final text = value?.toString().replaceAll('#', '') ?? '';
  if (text.length != 6) return fallback;
  final number = int.tryParse(text, radix: 16);
  return number == null ? fallback : Color(0xFF000000 | number);
}

String optionLabel(List<(String, String)> options, String code) {
  for (final option in options) {
    if (option.$1 == code) return option.$2;
  }
  if (code.isEmpty) return '';
  final text = code.replaceAll('_', ' ').toLowerCase();
  return text[0].toUpperCase() + text.substring(1);
}

Color taskStatusColor(String status) => switch (status) {
      'COMPLETED' => AppColors.green,
      'IN_PROGRESS' => AppColors.orange,
      'BLOCKED' => AppColors.red,
      'IN_REVIEW' => AppColors.purple,
      'TODO' || 'PLANNED' => AppColors.blue,
      _ => AppColors.muted,
    };

Color projectStatusColor(String status) => switch (status) {
      'COMPLETED' => AppColors.green,
      'ACTIVE' || 'IN_PROGRESS' => AppColors.orange,
      'UNDER_REVIEW' => AppColors.purple,
      'PLANNING' || 'NOT_STARTED' => AppColors.blue,
      _ => AppColors.muted,
    };

Color priorityColor(String priority) => switch (priority) {
      'CRITICAL' || 'URGENT' => AppColors.red,
      'HIGH' => AppColors.orange,
      'MEDIUM' || 'NORMAL' => AppColors.blue,
      _ => AppColors.muted,
    };

Color lineColor(BuildContext context) => Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12);

class Pill extends StatelessWidget {
  const Pill(this.label, this.color, {super.key, this.dropdown = false});
  final String label;
  final Color color;
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(10, 4, dropdown ? 4 : 10, 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700))),
          if (dropdown) Icon(Icons.arrow_drop_down_rounded, size: 18, color: color),
        ],
      ),
    );
  }
}

/// A coloured status pill. When [onChanged] is given, tapping it opens a menu to change the status.
class TaskStatusMenu extends StatelessWidget {
  const TaskStatusMenu({super.key, required this.status, this.onChanged});
  final String status;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final pill = Pill(optionLabel(taskStatuses, status), taskStatusColor(status), dropdown: onChanged != null);
    if (onChanged == null) return pill;
    return PopupMenuButton<String>(
      tooltip: 'Change status',
      padding: EdgeInsets.zero,
      onSelected: (value) {
        if (value != status) onChanged!(value);
      },
      itemBuilder: (context) => [
        for (final item in taskStatuses)
          PopupMenuItem(
            value: item.$1,
            child: Row(
              children: [
                Icon(Icons.circle, size: 10, color: taskStatusColor(item.$1)),
                const SizedBox(width: 10),
                Expanded(child: Text(item.$2)),
                if (item.$1 == status) const Icon(Icons.check_rounded, size: 18, color: AppColors.orange),
              ],
            ),
          ),
      ],
      child: pill,
    );
  }
}

int _priorityRank(String value) => switch (value) {
      'CRITICAL' => 0,
      'URGENT' => 1,
      'HIGH' => 2,
      'MEDIUM' => 3,
      'NORMAL' => 4,
      _ => 5,
    };

List<Map<String, dynamic>> sortTasks(List<Map<String, dynamic>> tasks, String key, bool ascending) {
  final copy = [...tasks];
  int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
    String text(Map<String, dynamic> item, String field) => (item[field]?.toString() ?? '').toLowerCase();
    String date(Map<String, dynamic> item, String field) => item[field]?.toString() ?? '9999-12-31';
    return switch (key) {
      'project' => text(a, 'projectName').compareTo(text(b, 'projectName')),
      'status' => text(a, 'status').compareTo(text(b, 'status')),
      'priority' => _priorityRank(a['priority']?.toString() ?? '').compareTo(_priorityRank(b['priority']?.toString() ?? '')),
      'start' => date(a, 'startDate').compareTo(date(b, 'startDate')),
      'due' => date(a, 'dueDate').compareTo(date(b, 'dueDate')),
      'progress' => asDouble(a['progressPercent']).compareTo(asDouble(b['progressPercent'])),
      _ => text(a, 'title').compareTo(text(b, 'title')),
    };
  }

  copy.sort((a, b) => ascending ? compare(a, b) : compare(b, a));
  return copy;
}

class TaskCounts extends StatelessWidget {
  const TaskCounts({super.key, required this.tasks});
  final List<Map<String, dynamic>> tasks;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    var overdue = 0;
    for (final task in tasks) {
      final status = task['status']?.toString() ?? '';
      counts[status] = (counts[status] ?? 0) + 1;
      if (task['overdue'] == true && status != 'COMPLETED') overdue++;
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Pill('${tasks.length} tasks', AppColors.black),
        for (final item in taskStatuses)
          if ((counts[item.$1] ?? 0) > 0) Pill('${item.$2} ${counts[item.$1]}', taskStatusColor(item.$1)),
        if (overdue > 0) Pill('Overdue $overdue', AppColors.red),
      ],
    );
  }
}

String _short(dynamic value) {
  final date = parseDate(value);
  return date == null ? value?.toString() ?? '' : DateFormat('d MMM yyyy').format(date);
}

class _Col {
  const _Col(this.key, this.label, this.width, {this.sortable = true});
  final String key;
  final String label;
  final double width;
  final bool sortable;
}

/// Spreadsheet-style task list: a header row, gridlines, one row per task. Tap a row for full details.
/// On narrow screens it turns into one tidy card per task.
class TaskTable extends StatelessWidget {
  const TaskTable({
    super.key,
    required this.tasks,
    required this.onOpen,
    required this.onStatus,
    this.sortKey,
    this.ascending = true,
    this.onSort,
    this.showProject = true,
    this.onDelete,
  });

  final List<Map<String, dynamic>> tasks;
  final void Function(Map<String, dynamic> task) onOpen;
  final void Function(Map<String, dynamic> task, String status) onStatus;
  final String? sortKey;
  final bool ascending;
  final ValueChanged<String>? onSort;
  final bool showProject;
  final void Function(Map<String, dynamic> task)? onDelete;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            children: [
              const Icon(Icons.table_rows_rounded, size: 40, color: AppColors.orange),
              const SizedBox(height: 8),
              const Text('No tasks here yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Tasks you add will show in this sheet.', style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6))),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 640) return _Cards(tasks: tasks, onOpen: onOpen, onStatus: onStatus, showProject: showProject, onDelete: onDelete);
      final fixed = [
        const _Col('#', '#', 44, sortable: false),
        if (showProject) const _Col('project', 'Project', 140),
        const _Col('status', 'Status', 136),
        const _Col('priority', 'Priority', 94),
        const _Col('start', 'Start', 106),
        const _Col('due', 'Due', 106),
        const _Col('progress', 'Progress', 124),
        if (onDelete != null) const _Col('delete', '', 52, sortable: false),
      ];
      final used = fixed.fold<double>(0, (sum, item) => sum + item.width);
      final titleWidth = (box.maxWidth - used - 2).clamp(220.0, double.infinity);
      final columns = [fixed.first, _Col('title', 'Task', titleWidth), ...fixed.skip(1)];
      final total = used + titleWidth;
      final line = lineColor(context);

      final table = SizedBox(
        width: total,
        child: Column(
          children: [
            Container(
              color: AppColors.black,
              child: Row(
                children: [
                  for (final column in columns)
                    InkWell(
                      onTap: column.sortable && onSort != null ? () => onSort!(column.key) : null,
                      child: Container(
                        width: column.width,
                        height: 44,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: const BoxDecoration(border: Border(right: BorderSide(color: Color(0x33FFFFFF)))),
                        child: Row(
                          children: [
                            Flexible(child: Text(column.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))),
                            if (sortKey == column.key) Icon(ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: AppColors.orange),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (var i = 0; i < tasks.length; i++)
              Material(
                color: i.isOdd ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.035) : Colors.transparent,
                child: InkWell(
                  onTap: () => onOpen(tasks[i]),
                  child: Row(
                    children: [
                      for (final column in columns)
                        Container(
                          width: column.width,
                          height: 58,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(border: Border(right: BorderSide(color: line), bottom: BorderSide(color: line))),
                          child: _cell(context, column.key, i, tasks[i]),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line),
        ),
        child: total <= box.maxWidth ? table : SingleChildScrollView(scrollDirection: Axis.horizontal, child: table),
      );
    });
  }

  Widget _cell(BuildContext context, String key, int index, Map<String, dynamic> task) {
    final status = task['status']?.toString() ?? '';
    final overdue = task['overdue'] == true && status != 'COMPLETED';
    switch (key) {
      case '#':
        return Text('${index + 1}', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600));
      case 'title':
        final subtasks = (task['subtaskTotal'] as num?)?.toInt() ?? 0;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(task['title']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (subtasks > 0) Text('${task['subtaskDone'] ?? 0}/$subtasks subtasks', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        );
      case 'project':
        final name = task['projectName']?.toString();
        return Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: hexColor(task['projectColor'], AppColors.muted), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Expanded(child: Text(name == null || name.isEmpty ? 'No project' : name, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        );
      case 'status':
        return TaskStatusMenu(status: status, onChanged: (value) => onStatus(task, value));
      case 'priority':
        final priority = task['priority']?.toString() ?? '';
        return Pill(optionLabel(taskPriorities, priority), priorityColor(priority));
      case 'start':
        return Text(task['startDate'] == null ? '—' : _short(task['startDate']));
      case 'due':
        return Text(task['dueDate'] == null ? '—' : _short(task['dueDate']), style: TextStyle(color: overdue ? AppColors.red : null, fontWeight: overdue ? FontWeight.w700 : null));
      case 'progress':
        final value = (asDouble(task['progressPercent']) / 100).clamp(0.0, 1.0);
        return Row(
          children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: value, minHeight: 7, color: status == 'COMPLETED' ? AppColors.green : AppColors.orange, backgroundColor: AppColors.orange.withValues(alpha: 0.15)))),
            const SizedBox(width: 8),
            Text('${(value * 100).round()}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        );
      case 'delete':
        return onDelete == null ? const SizedBox.shrink() : DeleteButton(tooltip: 'Delete task', onPressed: () => onDelete!(task));
    }
    return const SizedBox.shrink();
  }
}

class _Cards extends StatelessWidget {
  const _Cards({required this.tasks, required this.onOpen, required this.onStatus, required this.showProject, this.onDelete});
  final List<Map<String, dynamic>> tasks;
  final void Function(Map<String, dynamic> task) onOpen;
  final void Function(Map<String, dynamic> task, String status) onStatus;
  final bool showProject;
  final void Function(Map<String, dynamic> task)? onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final task in tasks)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onOpen(task),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    if (showProject) ...[
                      const SizedBox(height: 2),
                      Text(task['projectName']?.toString() ?? 'No project', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TaskStatusMenu(status: task['status']?.toString() ?? '', onChanged: (value) => onStatus(task, value)),
                        Pill(optionLabel(taskPriorities, task['priority']?.toString() ?? ''), priorityColor(task['priority']?.toString() ?? '')),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.event_rounded, size: 16, color: AppColors.muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${task['startDate'] == null ? 'No start' : prettyDate(task['startDate'])}  →  ${task['dueDate'] == null ? 'No due date' : prettyDate(task['dueDate'])}',
                            style: TextStyle(fontSize: 13, color: task['overdue'] == true && task['status'] != 'COMPLETED' ? AppColors.red : null),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (asDouble(task['progressPercent']) / 100).clamp(0.0, 1.0),
                              minHeight: 7,
                              color: task['status'] == 'COMPLETED' ? AppColors.green : AppColors.orange,
                              backgroundColor: AppColors.orange.withValues(alpha: 0.15),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(percent(task['progressPercent']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        if (onDelete != null) DeleteButton(tooltip: 'Delete task', onPressed: () => onDelete!(task)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lays children out in 1, 2 or 3 equal columns depending on the available width.
class CardWrap extends StatelessWidget {
  const CardWrap({super.key, required this.children, this.minWidth = 320, this.maxColumns = 3});
  final List<Widget> children;
  final double minWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      const gap = 12.0;
      final columns = ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, maxColumns);
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final child in children) SizedBox(width: width, child: child)],
      );
    });
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, required this.icon, required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact stat tiles: 2 per row on phones, 3 on tablets, 6 on wide screens.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.tiles});
  final List<StatTile> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      const gap = 10.0;
      final columns = box.maxWidth >= 1000 ? 6 : box.maxWidth >= 640 ? 3 : 2;
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(spacing: gap, runSpacing: gap, children: [for (final tile in tiles) SizedBox(width: width, child: tile)]);
    });
  }
}

class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.project, required this.onOpen, required this.onEdit, this.onDelete});
  final Map<String, dynamic> project;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final color = hexColor(project['color']);
    final status = project['status']?.toString() ?? '';
    final priority = project['priority']?.toString() ?? '';
    final progress = (asDouble(project['progressPercent']) / 100).clamp(0.0, 1.0);
    final currency = project['currency']?.toString() ?? 'NAD';
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 5, color: color),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(project['name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  const SizedBox(height: 2),
                  Text(project['category']?.toString() ?? 'No category', style: TextStyle(color: muted, fontSize: 13)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Pill(optionLabel(projectStatuses, status), projectStatusColor(status)),
                      if (priority.isNotEmpty) Pill(optionLabel(projectPriorities, priority), priorityColor(priority)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(value: progress, minHeight: 8, color: color, backgroundColor: color.withValues(alpha: 0.15)))),
                      const SizedBox(width: 10),
                      Text(percent(project['progressPercent']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${project['completedTasks'] ?? 0} of ${project['taskCount'] ?? 0} tasks done', style: TextStyle(color: muted, fontSize: 12)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.flag_rounded, size: 16, color: muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(project['deadline'] == null ? 'No deadline' : 'Deadline ${prettyDate(project['deadline'])}', style: const TextStyle(fontSize: 13))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.account_balance_wallet_rounded, size: 16, color: muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text('${money(project['actualSpending'], currency: currency)} of ${money(project['estimatedBudget'], currency: currency)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_rounded, size: 16), label: const Text('Edit'))),
                      const SizedBox(width: 8),
                      Expanded(child: FilledButton.icon(onPressed: onOpen, icon: const Icon(Icons.open_in_new_rounded, size: 16), label: const Text('Open'))),
                      if (onDelete != null) DeleteButton(tooltip: 'Delete project', onPressed: onDelete!),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DetailGrid extends StatelessWidget {
  const DetailGrid({super.key, required this.items});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      const gap = 8.0;
      final columns = box.maxWidth >= 280 ? 2 : 1;
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      final fill = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final item in items)
            Container(
              width: width,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.$1, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(item.$2.isEmpty ? '—' : item.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      );
    });
  }
}
