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
import 'project_ui.dart';

class ProjectWorkspaceScreen extends ConsumerStatefulWidget {
  const ProjectWorkspaceScreen({super.key, required this.projectId});
  final String projectId;

  @override
  ConsumerState<ProjectWorkspaceScreen> createState() => _ProjectWorkspaceScreenState();
}

class _ProjectWorkspaceScreenState extends ConsumerState<ProjectWorkspaceScreen> {
  bool loading = true;
  String? error;
  Map<String, dynamic> project = {};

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
      final item = await ref.read(apiProvider).project(widget.projectId);
      if (!mounted) return;
      setState(() => project = item);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = project['currency']?.toString() ?? 'NAD';
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: DefaultTabController(
        length: 7,
        child: Column(
          children: [
            PageHeader(
              title: project['name']?.toString() ?? 'Project',
              subtitle: project['category']?.toString() ?? '',
              action: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => openProjectForm(context, ref.read(apiProvider), existing: project, onSaved: load),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Edit project'),
                  ),
                  IconButton(
                    tooltip: project['archived'] == true ? 'Restore' : 'Archive',
                    onPressed: () async {
                      final archived = project['archived'] == true;
                      final ok = await confirmAction(context, archived ? 'Restore this project?' : 'Archive this project?');
                      if (!ok || !context.mounted) return;
                      await runAction(context, () => ref.read(apiProvider).archiveProject(widget.projectId, !archived), success: archived ? 'Project restored' : 'Project archived');
                      load();
                    },
                    icon: Icon(project['archived'] == true ? Icons.unarchive_rounded : Icons.archive_rounded),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () async {
                      final ok = await confirmAction(context, 'Delete this project and its tasks? This cannot be undone.');
                      if (!ok || !context.mounted) return;
                      final removed = await runAction(context, () => ref.read(apiProvider).deleteProject(widget.projectId), success: 'Project deleted');
                      if (removed && context.mounted) context.go('/projects');
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Overview'),
                Tab(text: 'Tasks'),
                Tab(text: 'Milestones'),
                Tab(text: 'Budget'),
                Tab(text: 'Notes'),
                Tab(text: 'Files'),
                Tab(text: 'Activity'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _Overview(project: project, currency: currency),
                  _Tasks(projectId: widget.projectId),
                  _Milestones(projectId: widget.projectId),
                  _Budget(projectId: widget.projectId, currency: currency, onChanged: load),
                  _Notes(projectId: widget.projectId),
                  _Files(projectId: widget.projectId),
                  _Activity(projectId: widget.projectId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.project, required this.currency});
  final Map<String, dynamic> project;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pill(optionLabel(projectStatuses, project['status']?.toString() ?? ''), projectStatusColor(project['status']?.toString() ?? '')),
          Pill(optionLabel(projectPriorities, project['priority']?.toString() ?? ''), priorityColor(project['priority']?.toString() ?? '')),
        ]),
        const SizedBox(height: 12),
        Text(project['description']?.toString() ?? 'No description yet.'),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(value: (asDouble(project['progressPercent']) / 100).clamp(0.0, 1.0), color: AppColors.orange, backgroundColor: AppColors.orange.withValues(alpha: 0.15), minHeight: 9))),
            const SizedBox(width: 10),
            Text(percent(project['progressPercent']), style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 14),
        DetailGrid(items: [
          ('Start date', project['startDate'] == null ? '' : prettyDate(project['startDate'])),
          ('Deadline', project['deadline'] == null ? '' : prettyDate(project['deadline'])),
          ('Tasks done', '${project['completedTasks'] ?? 0} of ${project['taskCount'] ?? 0}'),
          ('Budget', money(project['estimatedBudget'], currency: currency)),
          ('Spent', money(project['actualSpending'], currency: currency)),
          ('Left', money(project['remainingBudget'], currency: currency)),
        ]),
        if ((project['objectives']?.toString() ?? '').isNotEmpty) ...[const SizedBox(height: 12), Text(project['objectives'].toString())],
        if (project['tags'] is List && (project['tags'] as List).isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, children: [for (final tag in project['tags'] as List) Chip(label: Text(tag.toString()))]),
        ],
      ],
    );
  }
}

class _Tasks extends ConsumerStatefulWidget {
  const _Tasks({required this.projectId});
  final String projectId;

  @override
  ConsumerState<_Tasks> createState() => _TasksState();
}

class _TasksState extends ConsumerState<_Tasks> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> tasks = [];
  String sortKey = 'due';
  bool ascending = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final page = await ref.read(apiProvider).tasks(projectId: widget.projectId, bucket: 'all', size: 100);
      if (mounted) setState(() { tasks = asList(page['items']); error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 16),
        children: [
          Row(
            children: [
              Expanded(child: tasks.isEmpty ? const SizedBox.shrink() : TaskCounts(tasks: tasks)),
              const SizedBox(width: 8),
              AddButton(tooltip: 'New task', onPressed: () => openTaskForm(context, ref.read(apiProvider), projectId: widget.projectId, onSaved: load)),
            ],
          ),
          const SizedBox(height: 12),
          TaskTable(
            tasks: sortTasks(tasks, sortKey, ascending),
            showProject: false,
            sortKey: sortKey,
            ascending: ascending,
            onSort: (key) => setState(() {
              if (sortKey == key) {
                ascending = !ascending;
              } else {
                sortKey = key;
                ascending = true;
              }
            }),
            onOpen: (task) => openTaskSheet(context, ref.read(apiProvider), task['id'].toString(), onChanged: load),
            onDelete: (task) async {
              final removed = await deleteTaskNow(context, ref.read(apiProvider), task);
              if (removed && mounted) load();
            },
            onStatus: (task, status) async {
              await setTaskStatus(context, ref.read(apiProvider), task, status);
              if (mounted) load();
            },
          ),
        ],
      ),
    );
  }
}

class _Milestones extends ConsumerStatefulWidget {
  const _Milestones({required this.projectId});
  final String projectId;
  @override
  ConsumerState<_Milestones> createState() => _MilestonesState();
}

class _MilestonesState extends ConsumerState<_Milestones> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final listed = await ref.read(apiProvider).projectMilestones(widget.projectId);
      if (mounted) setState(() { items = listed; error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  Future<void> edit({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: existing?['name']?.toString() ?? '');
    final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
    var status = existing?['status']?.toString() ?? 'PLANNING';
    var date = parseDate(existing?['targetDate']);
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: existing == null ? 'New milestone' : 'Edit milestone',
      child: Form(
        key: formKey,
        child: StatefulBuilder(builder: (context, setLocal) {
          return Column(
            children: [
              AppField(controller: name, label: 'Name', requiredField: true),
              OptionalDate(label: 'Target date', value: date, onPick: (value) => setLocal(() => date = value)),
              ChoiceField(label: 'Status', value: status, options: projectStatuses, onChanged: (value) => setLocal(() => status = value)),
              AppField(controller: notes, label: 'Notes', lines: 2),
              SubmitBar(label: 'Save milestone', onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final ok = await runAction(context, () async {
                  await ref.read(apiProvider).saveProjectMilestone(widget.projectId, {
                    'name': name.text.trim(),
                    'targetDate': date == null ? null : isoDate(date!),
                    'status': status,
                    'notes': blank(notes.text),
                  }, id: existing?['id']?.toString());
                }, success: 'Milestone saved');
                if (ok && context.mounted) {
                  Navigator.pop(context);
                  load();
                }
              }),
            ],
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: ListView(
        children: [
          Align(alignment: Alignment.centerRight, child: AddButton(tooltip: 'New milestone', onPressed: () => edit())),
          for (final item in items)
            ListTile(
              title: Text(item['name']?.toString() ?? ''),
              subtitle: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(item['targetDate'] == null ? 'No date' : prettyDate(item['targetDate'])),
                  StatusChip(item['status']?.toString() ?? ''),
                ],
              ),
              trailing: IconButton(onPressed: () async {
                final ok = await confirmAction(context, 'Remove this milestone?');
                if (!context.mounted || !ok) return;
                await runAction(context, () => ref.read(apiProvider).deleteProjectMilestone(item['id'].toString()), success: 'Milestone removed');
                load();
              }, icon: const Icon(Icons.delete_outline_rounded)),
              onTap: () => edit(existing: item),
            ),
          if (items.isEmpty) const EmptyView(title: 'No milestones', message: 'Mark the dates this project needs to hit.'),
        ],
      ),
    );
  }
}

class _Budget extends ConsumerStatefulWidget {
  const _Budget({required this.projectId, required this.currency, required this.onChanged});
  final String projectId;
  final String currency;
  final VoidCallback onChanged;
  @override
  ConsumerState<_Budget> createState() => _BudgetState();
}

class _BudgetState extends ConsumerState<_Budget> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final listed = await ref.read(apiProvider).projectExpenses(widget.projectId);
      if (mounted) setState(() { items = listed; error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  Future<void> add() async {
    final description = TextEditingController();
    final amount = TextEditingController();
    final category = TextEditingController();
    final notes = TextEditingController();
    var date = DateTime.now();
    var method = 'BANK_TRANSFER';
    var link = false;
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Record project expense',
      child: Form(
        key: formKey,
        child: StatefulBuilder(builder: (context, setLocal) {
          return Column(
            children: [
              AppField(controller: description, label: 'Description', requiredField: true),
              AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
              AppField(controller: category, label: 'Category'),
              DateField(label: 'Date', value: date, onPick: (value) => setLocal(() => date = value)),
              ChoiceField(label: 'Payment method', value: method, options: paymentMethods, onChanged: (value) => setLocal(() => method = value)),
              AppField(controller: notes, label: 'Notes', lines: 2),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Link to personal finance'),
                subtitle: const Text('Records one paid personal expense in the Projects category. Project budget and cash are not both reduced.'),
                value: link,
                onChanged: (value) => setLocal(() => link = value),
              ),
              SubmitBar(label: 'Save expense', onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final ok = await runAction(context, () async {
                  await ref.read(apiProvider).saveProjectExpense(widget.projectId, {
                    'description': description.text.trim(),
                    'amount': asDouble(amount.text.replaceAll(',', '')),
                    'currency': widget.currency,
                    'category': blank(category.text),
                    'transactionDate': isoDate(date),
                    'paymentMethod': method,
                    'notes': blank(notes.text),
                    'linkToPersonalFinance': link,
                  });
                }, success: 'Expense recorded');
                if (ok && context.mounted) {
                  Navigator.pop(context);
                  load();
                  widget.onChanged();
                }
              }),
            ],
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: ListView(
        children: [
          Align(alignment: Alignment.centerRight, child: AddButton(tooltip: 'Add expense', onPressed: add)),
          for (final item in items)
            ListTile(
              title: Text(item['description']?.toString() ?? ''),
              subtitle: Text('${prettyDate(item['transactionDate'])}${item['financeExpenseId'] == null ? '' : ' · linked to personal finance'}'),
              trailing: MoneyText(item['amount'], currency: item['currency']?.toString() ?? widget.currency),
              onLongPress: () async {
                if (item['financeExpenseId'] != null) {
                  toast(context, 'Delete the linked personal expense from Expenses, then remove this record.');
                  return;
                }
                final ok = await confirmAction(context, 'Remove this project expense?');
                if (!context.mounted || !ok) return;
                await runAction(context, () => ref.read(apiProvider).deleteProjectExpense(item['id'].toString()), success: 'Expense removed');
                load();
                widget.onChanged();
              },
            ),
          if (items.isEmpty) const EmptyView(title: 'No project spending', message: 'Expenses here stay inside the project budget unless you link one to personal finance.'),
        ],
      ),
    );
  }
}

class _Notes extends ConsumerStatefulWidget {
  const _Notes({required this.projectId});
  final String projectId;
  @override
  ConsumerState<_Notes> createState() => _NotesState();
}

class _NotesState extends ConsumerState<_Notes> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final listed = await ref.read(apiProvider).projectNotes(widget.projectId);
      if (mounted) setState(() { items = listed; error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  Future<void> edit({Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: existing?['title']?.toString() ?? '');
    final content = TextEditingController(text: existing?['content']?.toString() ?? '');
    final tags = TextEditingController(text: existing?['tags']?.toString() ?? '');
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: existing == null ? 'New note' : 'Edit note',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            AppField(controller: title, label: 'Title', requiredField: true),
            AppField(controller: content, label: 'Note', lines: 5, requiredField: true),
            AppField(controller: tags, label: 'Tags'),
            SubmitBar(label: 'Save note', onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final ok = await runAction(context, () async {
                await ref.read(apiProvider).saveProjectNote(widget.projectId, {
                  'title': title.text.trim(),
                  'content': content.text.trim(),
                  'tags': blank(tags.text),
                }, id: existing?['id']?.toString());
              }, success: 'Note saved');
              if (!mounted || !ok) return;
              Navigator.pop(context);
              load();
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: ListView(
        children: [
          Align(alignment: Alignment.centerRight, child: AddButton(tooltip: 'New note', onPressed: () => edit())),
          for (final item in items)
            ListTile(
              title: Text(item['title']?.toString() ?? ''),
              subtitle: Text(item['content']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(onPressed: () async {
                final ok = await confirmAction(context, 'Delete this note?');
                if (!context.mounted || !ok) return;
                await runAction(context, () => ref.read(apiProvider).deleteProjectNote(item['id'].toString()), success: 'Note removed');
                load();
              }, icon: const Icon(Icons.delete_outline_rounded)),
              onTap: () => edit(existing: item),
            ),
          if (items.isEmpty) const EmptyView(title: 'No notes', message: 'Keep decisions and research with the project.'),
        ],
      ),
    );
  }
}

class _Files extends ConsumerStatefulWidget {
  const _Files({required this.projectId});
  final String projectId;
  @override
  ConsumerState<_Files> createState() => _FilesState();
}

class _FilesState extends ConsumerState<_Files> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final listed = await ref.read(apiProvider).projectFiles(widget.projectId);
      if (mounted) setState(() { items = listed; error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: ListView(
        children: [
          Align(alignment: Alignment.centerRight, child: AddButton(tooltip: 'Upload file', onPressed: () => pickAndUpload(context, ref.read(apiProvider), widget.projectId, onSaved: load))),
          for (final item in items)
            ListTile(
              title: Text(item['fileName']?.toString() ?? ''),
              subtitle: Text('${item['sizeBytes'] ?? 0} bytes'),
              trailing: IconButton(onPressed: () async {
                final ok = await confirmAction(context, 'Remove this file?');
                if (!context.mounted || !ok) return;
                await runAction(context, () => ref.read(apiProvider).deleteProjectFile(item['id'].toString()), success: 'File removed');
                load();
              }, icon: const Icon(Icons.delete_outline_rounded)),
              onTap: () async {
                await runAction(context, () async {
                  final bytes = await ref.read(apiProvider).downloadProjectFile(item['id'].toString());
                  final name = item['fileName']?.toString() ?? 'file';
                  final dot = name.lastIndexOf('.');
                  final extension = dot < 0 ? 'bin' : name.substring(dot + 1);
                  await saveBytes(dot < 0 ? name : name.substring(0, dot), extension, bytes);
                }, success: 'File saved');
              },
            ),
          if (items.isEmpty) const EmptyView(title: 'No files', message: 'Upload PDF, Word, Excel, CSV, images, or ZIP files up to 20 MB.'),
        ],
      ),
    );
  }
}

class _Activity extends ConsumerStatefulWidget {
  const _Activity({required this.projectId});
  final String projectId;
  @override
  ConsumerState<_Activity> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<_Activity> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final listed = await ref.read(apiProvider).projectActivities(widget.projectId);
      if (mounted) setState(() { items = listed; error = null; loading = false; });
    } on ApiException catch (failure) {
      if (mounted) setState(() { error = failure.message; loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: items.isEmpty
          ? const EmptyView(title: 'No activity yet', message: 'Creates, edits, and status changes are recorded here.')
          : ListView(
              children: [
                for (final item in items)
                  ListTile(
                    title: Text(item['description']?.toString() ?? ''),
                    subtitle: Text('${item['action'] ?? ''} · ${item['createdAt'] ?? ''}'),
                  ),
              ],
            ),
    );
  }
}
