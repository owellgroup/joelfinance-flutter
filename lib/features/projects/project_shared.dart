import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_ui.dart';

const projectStatuses = [
  ('PLANNING', 'Planning'),
  ('NOT_STARTED', 'Not started'),
  ('ACTIVE', 'Active'),
  ('IN_PROGRESS', 'In progress'),
  ('ON_HOLD', 'On hold'),
  ('UNDER_REVIEW', 'Under review'),
  ('COMPLETED', 'Completed'),
  ('CANCELLED', 'Cancelled'),
];

const projectPriorities = [
  ('LOW', 'Low'),
  ('MEDIUM', 'Medium'),
  ('HIGH', 'High'),
  ('URGENT', 'Urgent'),
  ('CRITICAL', 'Critical'),
];

const taskStatuses = [
  ('BACKLOG', 'Backlog'),
  ('TODO', 'To do'),
  ('PLANNED', 'Planned'),
  ('IN_PROGRESS', 'In progress'),
  ('IN_REVIEW', 'In review'),
  ('BLOCKED', 'Blocked'),
  ('ON_HOLD', 'On hold'),
  ('COMPLETED', 'Completed'),
  ('CANCELLED', 'Cancelled'),
];

const taskPriorities = [
  ('LOW', 'Low'),
  ('NORMAL', 'Normal'),
  ('MEDIUM', 'Medium'),
  ('HIGH', 'High'),
  ('URGENT', 'Urgent'),
  ('CRITICAL', 'Critical'),
];

const taskFrequencies = [
  ('', 'Does not repeat'),
  ('DAILY', 'Daily'),
  ('WEEKLY', 'Weekly'),
  ('BIWEEKLY', 'Every two weeks'),
  ('MONTHLY', 'Monthly'),
  ('YEARLY', 'Yearly'),
  ('CUSTOM', 'Custom interval'),
];

const kanbanColumns = [
  ('BACKLOG', 'Backlog'),
  ('TODO', 'To do'),
  ('IN_PROGRESS', 'In progress'),
  ('IN_REVIEW', 'In review'),
  ('BLOCKED', 'Blocked'),
  ('COMPLETED', 'Completed'),
  ('OTHER', 'Other'),
];

class ProjectNav extends StatelessWidget {
  const ProjectNav({super.key});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    const items = [
      ('/projects', 'Dashboard'),
      ('/projects/board', 'Board'),
      ('/projects/tasks', 'My tasks'),
      ('/projects/calendar', 'Calendar'),
      ('/projects/timeline', 'Timeline'),
      ('/projects/reports', 'Reports'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(item.$2),
                  selected: location == item.$1,
                  selectedColor: AppColors.orange,
                  labelStyle: TextStyle(color: location == item.$1 ? Colors.white : null, fontWeight: FontWeight.w600),
                  onSelected: (_) => context.go(item.$1),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DataBoard extends StatelessWidget {
  const DataBoard({super.key, required this.columns, required this.rows, this.onTap});
  final List<String> columns;
  final List<List<String>> rows;
  final void Function(int index)? onTap;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const EmptyView(title: 'Nothing here yet', message: 'Records you add will show in this table.');
    if (isMobile(context)) {
      return Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: onTap == null ? null : () => onTap!(i),
                title: Text(rows[i].isEmpty ? '' : rows[i].first, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(rows[i].skip(1).where((cell) => cell.isNotEmpty).join(' · ')),
              ),
            ),
        ],
      );
    }
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          headingRowColor: WidgetStateProperty.all(AppColors.black),
          headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          columns: [for (final column in columns) DataColumn(label: Text(column))],
          rows: [
            for (var i = 0; i < rows.length; i++)
              DataRow(
                onSelectChanged: onTap == null ? null : (_) => onTap!(i),
                cells: [for (final cell in rows[i]) DataCell(Text(cell))],
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> saveBytes(String name, String extension, List<int> bytes) async {
  final mime = switch (extension) {
    'xlsx' => MimeType.microsoftExcel,
    'pdf' => MimeType.pdf,
    _ => MimeType.csv,
  };
  await FileSaver.instance.saveFile(name: name, bytes: Uint8List.fromList(bytes), fileExtension: extension, mimeType: mime);
}

Future<void> saveCsv(String name, List<String> columns, List<List<String>> rows) async {
  final buffer = StringBuffer('${columns.map(_csv).join(',')}\n');
  for (final row in rows) {
    buffer.writeln(row.map(_csv).join(','));
  }
  await saveBytes(name, 'csv', utf8.encode(buffer.toString()));
}

String _csv(String value) => '"${value.replaceAll('"', '""')}"';

String? blank(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

Map<String, dynamic> projectBody({
  required String name,
  required String description,
  required String? categoryId,
  required String categoryName,
  required String color,
  required DateTime? start,
  required DateTime? deadline,
  required String priority,
  required String status,
  required String budget,
  required String currency,
  required String notes,
  required String objectives,
  required String tags,
}) {
  return {
    'name': name.trim(),
    'description': blank(description),
    'categoryId': categoryId,
    'categoryName': blank(categoryName),
    'color': blank(color) ?? '#FF8A00',
    'startDate': start == null ? null : isoDate(start),
    'deadline': deadline == null ? null : isoDate(deadline),
    'priority': priority,
    'status': status,
    'estimatedBudget': asDouble(budget.replaceAll(',', '')),
    'currency': currency.trim().isEmpty ? 'NAD' : currency.trim().toUpperCase(),
    'notes': blank(notes),
    'objectives': blank(objectives),
    'tags': tags.split(',').map((item) => item.trim()).where((item) => item.isNotEmpty).toList(),
  };
}

Future<void> openProjectForm(BuildContext context, Api api, {Map<String, dynamic>? existing, required VoidCallback onSaved}) async {
  final categories = await api.projectCategories();
  if (!context.mounted) return;
  await showAppForm(
    context,
    title: existing == null ? 'New project' : 'Edit project',
    child: _ProjectForm(api: api, categories: categories, existing: existing, onSaved: onSaved),
  );
}

class _ProjectForm extends StatefulWidget {
  const _ProjectForm({required this.api, required this.categories, this.existing, required this.onSaved});
  final Api api;
  final List<Map<String, dynamic>> categories;
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  @override
  State<_ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends State<_ProjectForm> {
  final formKey = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.existing?['name']?.toString() ?? '');
  late final description = TextEditingController(text: widget.existing?['description']?.toString() ?? '');
  late final categoryName = TextEditingController();
  late final color = TextEditingController(text: widget.existing?['color']?.toString() ?? '#FF8A00');
  late final budget = TextEditingController(text: widget.existing?['estimatedBudget']?.toString() ?? '0');
  late final currency = TextEditingController(text: widget.existing?['currency']?.toString() ?? 'NAD');
  late final notes = TextEditingController(text: widget.existing?['notes']?.toString() ?? '');
  late final objectives = TextEditingController(text: widget.existing?['objectives']?.toString() ?? '');
  late final tags = TextEditingController(text: (widget.existing?['tags'] as List?)?.join(', ') ?? '');
  late String categoryId = widget.existing?['categoryId']?.toString() ?? '';
  late String priority = widget.existing?['priority']?.toString() ?? 'MEDIUM';
  late String status = widget.existing?['status']?.toString() ?? 'PLANNING';
  late DateTime? start = parseDate(widget.existing?['startDate']);
  late DateTime? deadline = parseDate(widget.existing?['deadline']);
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final options = [('', 'Select a category'), for (final item in widget.categories) (item['id'].toString(), item['name'].toString())];
    if (categoryId.isNotEmpty && options.every((item) => item.$1 != categoryId)) categoryId = '';
    return Form(
      key: formKey,
      child: Column(
        children: [
          AppField(controller: name, label: 'Project name', requiredField: true),
          AppField(controller: description, label: 'Description', lines: 3),
          ChoiceField(label: 'Category', value: categoryId, options: options, onChanged: (value) => setState(() => categoryId = value)),
          if (widget.categories.any((item) => item['systemCategory'] != true))
            Wrap(
              spacing: 6,
              children: [
                for (final item in widget.categories.where((item) => item['systemCategory'] != true))
                  InputChip(
                    label: Text(item['name']?.toString() ?? ''),
                    onDeleted: () async {
                      final ok = await confirmAction(context, 'Delete category ${item['name']}?');
                      if (!ok || !context.mounted) return;
                      await runAction(context, () => widget.api.deleteProjectCategory(item['id'].toString()), success: 'Category deleted');
                      widget.categories.removeWhere((row) => row['id']?.toString() == item['id']?.toString());
                      if (categoryId == item['id']?.toString()) categoryId = '';
                      setState(() {});
                    },
                  ),
              ],
            ),
          AppField(controller: categoryName, label: 'Or type a new category'),
          AppField(controller: color, label: 'Color', hint: '#FF8A00'),
          OptionalDate(label: 'Start date', value: start, onPick: (value) => setState(() => start = value)),
          OptionalDate(label: 'Deadline', value: deadline, onPick: (value) => setState(() => deadline = value)),
          ChoiceField(label: 'Priority', value: priority, options: projectPriorities, onChanged: (value) => setState(() => priority = value)),
          ChoiceField(label: 'Status', value: status, options: projectStatuses, onChanged: (value) => setState(() => status = value)),
          AppField(controller: budget, label: 'Estimated budget', number: true),
          AppField(controller: currency, label: 'Currency'),
          AppField(controller: objectives, label: 'Objectives', lines: 2),
          AppField(controller: notes, label: 'Notes', lines: 2),
          AppField(controller: tags, label: 'Tags', hint: 'comma separated'),
          SubmitBar(
            label: widget.existing == null ? 'Create project' : 'Save project',
            busy: busy,
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              setState(() => busy = true);
              final ok = await runAction(context, () async {
                await widget.api.saveProject(
                  projectBody(
                    name: name.text,
                    description: description.text,
                    categoryId: blank(categoryId),
                    categoryName: categoryName.text,
                    color: color.text,
                    start: start,
                    deadline: deadline,
                    priority: priority,
                    status: status,
                    budget: budget.text,
                    currency: currency.text,
                    notes: notes.text,
                    objectives: objectives.text,
                    tags: tags.text,
                  ),
                  id: widget.existing?['id']?.toString(),
                );
              }, success: widget.existing == null ? 'Project created' : 'Project updated');
              if (!context.mounted) return;
              setState(() => busy = false);
              if (ok) {
                Navigator.pop(context);
                widget.onSaved();
              }
            },
          ),
        ],
      ),
    );
  }
}

class OptionalDate extends StatelessWidget {
  const OptionalDate({super.key, required this.label, required this.value, required this.onPick});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final picked = await showDatePicker(context: context, initialDate: value ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
          if (picked != null) onPick(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: value == null
                ? const Icon(Icons.calendar_today_rounded, size: 18)
                : IconButton(onPressed: () => onPick(null), icon: const Icon(Icons.close_rounded)),
          ),
          child: Text(value == null ? 'Not set' : prettyDate(isoDate(value!))),
        ),
      ),
    );
  }
}

Future<void> openTaskForm(BuildContext context, Api api, {String? projectId, Map<String, dynamic>? existing, required VoidCallback onSaved}) async {
  final projects = await api.projects();
  final page = await api.tasks(projectId: projectId, size: 100);
  if (!context.mounted) return;
  await showAppForm(
    context,
    title: existing == null ? 'New task' : 'Edit task',
    child: _TaskForm(api: api, projects: projects, tasks: asList(page['items']), projectId: projectId, existing: existing, onSaved: onSaved),
  );
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.api, required this.projects, required this.tasks, this.projectId, this.existing, required this.onSaved});
  final Api api;
  final List<Map<String, dynamic>> projects;
  final List<Map<String, dynamic>> tasks;
  final String? projectId;
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

String _progressText(Object? value) {
  final number = num.tryParse(value?.toString() ?? '');
  if (number == null || number == 0) return '';
  return number == number.roundToDouble() ? number.toInt().toString() : number.toString();
}

class _TaskFormState extends State<_TaskForm> {
  final formKey = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.existing?['title']?.toString() ?? '');
  late final description = TextEditingController(text: widget.existing?['description']?.toString() ?? '');
  late final category = TextEditingController(text: widget.existing?['category']?.toString() ?? '');
  late final minutes = TextEditingController(text: widget.existing?['estimatedMinutes']?.toString() ?? '');
  late final notes = TextEditingController(text: widget.existing?['notes']?.toString() ?? '');
  late final tags = TextEditingController(text: widget.existing?['tags']?.toString() ?? '');
  late final interval = TextEditingController(text: '1');
  late final progress = TextEditingController(text: _progressText(widget.existing?['progressPercent']));
  late String projectId = widget.existing?['projectId']?.toString() ?? widget.projectId ?? '';
  late String priority = widget.existing?['priority']?.toString() ?? 'NORMAL';
  late String status = widget.existing?['status']?.toString() ?? 'TODO';
  late String frequency = widget.existing?['frequency']?.toString() ?? '';
  late String dependsOn = '';
  late String scope = 'THIS_ONLY';
  late bool myDay = widget.existing?['myDay'] == true;
  late DateTime? start = parseDate(widget.existing?['startDate']);
  late DateTime? due = parseDate(widget.existing?['dueDate']);
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final projectOptions = [('', 'No project'), for (final item in widget.projects) (item['id'].toString(), item['name'].toString())];
    if (projectId.isNotEmpty && projectOptions.every((item) => item.$1 != projectId)) projectId = '';
    final dependencyOptions = [
      ('', 'No dependency'),
      for (final item in widget.tasks)
        if (item['id']?.toString() != widget.existing?['id']?.toString()) (item['id'].toString(), item['title'].toString()),
    ];
    return Form(
      key: formKey,
      child: Column(
        children: [
          AppField(controller: title, label: 'Task title', requiredField: true),
          AppField(controller: description, label: 'Description', lines: 3),
          ChoiceField(label: 'Project', value: projectId, options: projectOptions, onChanged: (value) => setState(() => projectId = value)),
          AppField(controller: category, label: 'Category'),
          OptionalDate(label: 'Start date', value: start, onPick: (value) => setState(() => start = value)),
          OptionalDate(label: 'Due date', value: due, onPick: (value) => setState(() => due = value)),
          ChoiceField(label: 'Priority', value: priority, options: taskPriorities, onChanged: (value) => setState(() => priority = value)),
          ChoiceField(label: 'Status', value: status, options: taskStatuses, onChanged: (value) => setState(() => status = value)),
          AppField(controller: minutes, label: 'Estimated minutes', number: true),
          AppField(controller: progress, label: 'Progress (%)', number: true),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('My day'), value: myDay, onChanged: (value) => setState(() => myDay = value)),
          ChoiceField(label: 'Repeats', value: frequency, options: taskFrequencies, onChanged: (value) => setState(() => frequency = value)),
          if (frequency == 'CUSTOM') AppField(controller: interval, label: 'Every N days', number: true),
          if (widget.existing?['scheduleId'] != null)
            ChoiceField(label: 'Apply changes to', value: scope, options: const [('THIS_ONLY', 'This task only'), ('THIS_AND_FUTURE', 'This and future'), ('ALL_FUTURE', 'All future occurrences')], onChanged: (value) => setState(() => scope = value)),
          ChoiceField(label: 'Depends on', value: dependsOn, options: dependencyOptions, onChanged: (value) => setState(() => dependsOn = value)),
          AppField(controller: notes, label: 'Notes', lines: 2),
          AppField(controller: tags, label: 'Tags'),
          SubmitBar(
            label: widget.existing == null ? 'Create task' : 'Save task',
            busy: busy,
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              setState(() => busy = true);
              final ok = await runAction(context, () async {
                await widget.api.saveTask({
                  'title': title.text.trim(),
                  'description': blank(description.text),
                  'projectId': blank(projectId),
                  'category': blank(category.text),
                  'startDate': start == null ? null : isoDate(start!),
                  'dueDate': due == null ? null : isoDate(due!),
                  'priority': priority,
                  'status': status,
                  'estimatedMinutes': minutes.text.trim().isEmpty ? null : int.tryParse(minutes.text),
                  'progressPercent': progress.text.trim().isEmpty ? null : (num.tryParse(progress.text.trim())?.clamp(0, 100)),
                  'notes': blank(notes.text),
                  'tags': blank(tags.text),
                  'myDay': myDay,
                  'frequency': blank(frequency),
                  'intervalDays': frequency == 'CUSTOM' ? int.tryParse(interval.text) : null,
                  'dependsOnId': blank(dependsOn),
                  'scope': scope,
                }, id: widget.existing?['id']?.toString());
              }, success: widget.existing == null ? 'Task created' : 'Task updated');
              if (!context.mounted) return;
              setState(() => busy = false);
              if (ok) {
                Navigator.pop(context);
                widget.onSaved();
              }
            },
          ),
        ],
      ),
    );
  }
}

Future<void> changeTaskStatus(BuildContext context, Api api, String id, String status) async {
  try {
    await api.taskStatus(id, status);
  } on ApiException catch (error) {
    if (!error.message.toLowerCase().contains('acknowledge')) rethrow;
    if (!context.mounted) return;
    final ok = await confirmAction(context, error.message);
    if (!ok) return;
    await api.taskStatus(id, status, acknowledge: true);
  }
}

Future<void> openTaskSheet(BuildContext context, Api api, String id, {required VoidCallback onChanged}) async {
  final task = await api.task(id);
  if (!context.mounted) return;
  await showAppForm(context, title: task['title']?.toString() ?? 'Task', child: _TaskSheet(api: api, task: task, onChanged: onChanged));
}

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.api, required this.task, required this.onChanged});
  final Api api;
  final Map<String, dynamic> task;
  final VoidCallback onChanged;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  late Map<String, dynamic> task = widget.task;
  final subtask = TextEditingController();
  final check = TextEditingController();

  Future<void> reload() async {
    final next = await widget.api.task(task['id'].toString());
    if (mounted) setState(() => task = next);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final subtasks = asList(task['subtasks']);
    final checklist = asList(task['checklist']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: hexColor(task['projectColor'], AppColors.muted), shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(task['projectName']?.toString() ?? 'No project', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600))),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Status', style: TextStyle(fontWeight: FontWeight.w700)),
            TaskStatusMenu(
              status: task['status']?.toString() ?? '',
              onChanged: (value) async {
                await runAction(context, () async {
                  await changeTaskStatus(context, widget.api, task['id'].toString(), value);
                  await reload();
                }, success: 'Status changed to ${optionLabel(taskStatuses, value)}');
              },
            ),
            Pill(optionLabel(taskPriorities, task['priority']?.toString() ?? ''), priorityColor(task['priority']?.toString() ?? '')),
            if (task['overdue'] == true && task['status'] != 'COMPLETED') const Pill('Overdue', AppColors.red),
            if (task['myDay'] == true) const Pill('My day', AppColors.purple),
            if (task['frequency'] != null) Pill('Repeats ${optionLabel(taskFrequencies, task['frequency'].toString())}', AppColors.blue),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: (asDouble(task['progressPercent']) / 100).clamp(0.0, 1.0),
                  minHeight: 9,
                  color: task['status'] == 'COMPLETED' ? AppColors.green : AppColors.orange,
                  backgroundColor: AppColors.orange.withValues(alpha: 0.15),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(percent(task['progressPercent']), style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 14),
        DetailGrid(items: [
          ('Start date', task['startDate'] == null ? '' : prettyDate(task['startDate'])),
          ('Due date', task['dueDate'] == null ? '' : prettyDate(task['dueDate'])),
          ('Category', task['category']?.toString() ?? ''),
          ('Estimated time', _duration(task['estimatedMinutes'])),
          ('Time logged', _duration(task['actualMinutes'])),
          ('Completed', task['completedAt'] == null ? '' : prettyDate(task['completedAt'].toString().split('T').first)),
          ('Subtasks', '${task['subtaskDone'] ?? 0} of ${task['subtaskTotal'] ?? 0} done'),
          ('Checklist', '${task['checklistDone'] ?? 0} of ${task['checklistTotal'] ?? 0} done'),
          if ((task['tags']?.toString() ?? '').isNotEmpty) ('Tags', task['tags'].toString()),
          if (task['dependsOn'] is List && (task['dependsOn'] as List).isNotEmpty) ('Depends on', '${(task['dependsOn'] as List).length} task(s)'),
        ]),
        if ((task['description']?.toString() ?? '').isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Description', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(task['description'].toString()),
        ],
        if ((task['notes']?.toString() ?? '').isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Notes', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(task['notes'].toString()),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            // Opens the full edit form (title, project, dates, priority, status, notes...) on top of this sheet.
            await openTaskForm(context, widget.api, existing: task, onSaved: reload);
          },
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Edit task'),
        ),
        const SizedBox(height: 16),
        const Text('Subtasks', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final item in subtasks)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: item['completed'] == true,
            title: Text(item['title']?.toString() ?? ''),
            secondary: DeleteButton(
              tooltip: 'Delete subtask',
              onPressed: () async {
                final ok = await confirmAction(context, 'Delete this subtask?');
                if (!ok || !context.mounted) return;
                await runAction(context, () async {
                  await widget.api.deleteSubtask(item['id'].toString());
                  await reload();
                }, success: 'Subtask deleted');
              },
            ),
            onChanged: (value) async {
              await runAction(context, () async {
                await widget.api.saveSubtask(task['id'].toString(), {'title': item['title'], 'completed': value == true}, id: item['id'].toString());
                await reload();
              });
            },
          ),
        Row(
          children: [
            Expanded(child: AppField(controller: subtask, label: 'Add subtask')),
            IconButton(
              onPressed: () async {
                if (subtask.text.trim().isEmpty) return;
                await runAction(context, () async {
                  await widget.api.saveSubtask(task['id'].toString(), {'title': subtask.text.trim(), 'completed': false});
                  subtask.clear();
                  await reload();
                });
              },
              icon: const Icon(Icons.add_rounded, color: AppColors.orange),
            ),
          ],
        ),
        const Text('Checklist', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final item in checklist)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: item['done'] == true,
            title: Text(item['label']?.toString() ?? ''),
            secondary: IconButton(
              onPressed: () async {
                await runAction(context, () async {
                  await widget.api.deleteChecklist(item['id'].toString());
                  await reload();
                });
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
            onChanged: (value) async {
              await runAction(context, () async {
                await widget.api.saveChecklist(task['id'].toString(), {'label': item['label'], 'done': value == true}, id: item['id'].toString());
                await reload();
              });
            },
          ),
        Row(
          children: [
            Expanded(child: AppField(controller: check, label: 'Add checklist item')),
            IconButton(
              onPressed: () async {
                if (check.text.trim().isEmpty) return;
                await runAction(context, () async {
                  await widget.api.saveChecklist(task['id'].toString(), {'label': check.text.trim(), 'done': false});
                  check.clear();
                  await reload();
                });
              },
              icon: const Icon(Icons.add_rounded, color: AppColors.orange),
            ),
          ],
        ),
        if (task['scheduleId'] != null)
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(onPressed: () => widget.api.taskSchedule(task['scheduleId'].toString(), 'PAUSED').then((_) => reload()), child: const Text('Pause repeat')),
              OutlinedButton(onPressed: () => widget.api.taskSchedule(task['scheduleId'].toString(), 'ACTIVE').then((_) => reload()), child: const Text('Resume')),
              OutlinedButton(onPressed: () => widget.api.taskSchedule(task['scheduleId'].toString(), 'STOPPED').then((_) => reload()), child: const Text('Stop repeat')),
            ],
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red, side: const BorderSide(color: AppColors.red)),
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () async {
            final ok = await confirmAction(context, 'Delete this task?');
            if (!ok || !context.mounted) return;
            final removed = await runAction(context, () => widget.api.deleteTask(task['id'].toString()), success: 'Task removed');
            if (removed && context.mounted) {
              Navigator.pop(context);
              widget.onChanged();
            }
          },
          label: const Text('Delete task'),
        ),
      ],
    );
  }
}

String _duration(dynamic minutes) {
  final total = (minutes is num ? minutes : num.tryParse(minutes?.toString() ?? ''))?.toInt() ?? 0;
  if (total <= 0) return '';
  final hours = total ~/ 60;
  final rest = total % 60;
  if (hours == 0) return '${rest}m';
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

/// Changes a task's status from a list or table and reports the result.
Future<bool> deleteTaskNow(BuildContext context, Api api, Map<String, dynamic> task) async {
  final ok = await confirmAction(context, 'Delete ${task['title'] ?? 'this task'}?');
  if (!ok || !context.mounted) return false;
  return runAction(context, () => api.deleteTask(task['id'].toString()), success: 'Task deleted');
}

Future<void> setTaskStatus(BuildContext context, Api api, Map<String, dynamic> task, String status) async {
  if (task['status']?.toString() == status) return;
  await runAction(
    context,
    () => changeTaskStatus(context, api, task['id'].toString(), status),
    success: 'Status changed to ${optionLabel(taskStatuses, status)}',
  );
}

Future<void> pickAndUpload(BuildContext context, Api api, String projectId, {String? taskId, required VoidCallback onSaved}) async {
  final picked = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom, allowedExtensions: const ['pdf', 'docx', 'xlsx', 'csv', 'png', 'jpg', 'jpeg', 'zip']);
  final file = picked?.files.single;
  if (file == null || file.bytes == null) return;
  if (!context.mounted) return;
  await runAction(context, () async {
    await api.uploadProjectFile(projectId, file.bytes!, file.name, taskId: taskId);
  }, success: 'File uploaded');
  onSaved();
}
