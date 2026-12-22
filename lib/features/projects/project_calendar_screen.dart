import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'project_shared.dart';
import 'project_ui.dart';

String _eventType(String type) => switch (type) {
      'TASK' => 'Task',
      'MILESTONE' => 'Milestone',
      'PROJECT_START' => 'Project start',
      'PROJECT_DEADLINE' => 'Project deadline',
      _ => type.replaceAll('_', ' '),
    };

Color _eventColor(Map<String, dynamic> event) => hexColor(event['color'], AppColors.blue);

class ProjectCalendarScreen extends ConsumerStatefulWidget {
  const ProjectCalendarScreen({super.key});

  @override
  ConsumerState<ProjectCalendarScreen> createState() => _ProjectCalendarScreenState();
}

class _ProjectCalendarScreenState extends ConsumerState<ProjectCalendarScreen> {
  bool loading = true;
  String? error;
  DateTime focus = DateTime.now();
  DateTime selected = DateTime.now();
  String mode = 'month';
  List<Map<String, dynamic>> events = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  DateTime get rangeStart {
    if (mode == 'day') return DateTime(focus.year, focus.month, focus.day);
    if (mode == 'week') {
      final monday = focus.subtract(Duration(days: focus.weekday - 1));
      return DateTime(monday.year, monday.month, monday.day);
    }
    return DateTime(focus.year, focus.month, 1);
  }

  DateTime get rangeEnd {
    if (mode == 'day') return rangeStart;
    if (mode == 'week') return rangeStart.add(const Duration(days: 6));
    return DateTime(focus.year, focus.month + 1, 0);
  }

  String get title {
    if (mode == 'day') return DateFormat('EEEE, d MMMM yyyy').format(focus);
    if (mode == 'week') return '${DateFormat('d MMM').format(rangeStart)} – ${DateFormat('d MMM yyyy').format(rangeEnd)}';
    return DateFormat('MMMM yyyy').format(focus);
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final listed = await ref.read(apiProvider).projectCalendar(isoDate(rangeStart), isoDate(rangeEnd));
      if (!mounted) return;
      setState(() => events = listed);
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void shift(int direction) {
    setState(() {
      if (mode == 'day') {
        focus = focus.add(Duration(days: direction));
        selected = focus;
      } else if (mode == 'week') {
        focus = focus.add(Duration(days: 7 * direction));
        selected = focus;
      } else {
        focus = DateTime(focus.year, focus.month + direction, 1);
        final now = DateTime.now();
        selected = now.year == focus.year && now.month == focus.month ? now : focus;
      }
    });
    load();
  }

  void today() {
    setState(() {
      focus = DateTime.now();
      selected = DateTime.now();
    });
    load();
  }

  List<Map<String, dynamic>> onDay(DateTime day) {
    final key = isoDate(day);
    return events.where((item) => item['date']?.toString() == key).toList();
  }

  void openEvent(Map<String, dynamic> event) {
    final taskId = event['taskId']?.toString();
    final projectId = event['projectId']?.toString();
    if (taskId != null && taskId.isNotEmpty) {
      openTaskSheet(context, ref.read(apiProvider), taskId, onChanged: load);
    } else if (projectId != null && projectId.isNotEmpty) {
      context.go('/projects/workspace/$projectId');
    }
  }

  Future<void> deleteEvent(Map<String, dynamic> event) async {
    final type = event['type']?.toString() ?? '';
    final api = ref.read(apiProvider);
    if (type == 'TASK') {
      final id = event['taskId']?.toString();
      if (id == null || id.isEmpty) return;
      final removed = await deleteTaskNow(context, api, {'id': id, 'title': event['title']});
      if (removed) load();
      return;
    }
    if (type == 'MILESTONE') {
      final id = event['milestoneId']?.toString();
      if (id == null || id.isEmpty) return;
      final ok = await confirmAction(context, 'Delete this milestone?');
      if (!ok || !mounted) return;
      await runAction(context, () => api.deleteProjectMilestone(id), success: 'Milestone deleted');
      load();
      return;
    }
    final projectId = event['projectId']?.toString();
    if (projectId == null || projectId.isEmpty) return;
    final ok = await confirmAction(context, 'Delete this project and its tasks?');
    if (!ok || !mounted) return;
    await runAction(context, () => api.deleteProject(projectId), success: 'Project deleted');
    load();
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        const PageHeader(title: 'Calendar', subtitle: 'Starts, deadlines, tasks, and milestones from your projects.'),
        const ProjectNav(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton.outlined(onPressed: () => shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
                    Expanded(child: Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
                    IconButton.outlined(onPressed: () => shift(1), icon: const Icon(Icons.chevron_right_rounded)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton(onPressed: today, child: const Text('Today')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(selectedBackgroundColor: AppColors.orange, selectedForegroundColor: Colors.white, visualDensity: VisualDensity.compact),
                          segments: const [
                            ButtonSegment(value: 'month', label: Text('Month')),
                            ButtonSegment(value: 'week', label: Text('Week')),
                            ButtonSegment(value: 'day', label: Text('Day')),
                            ButtonSegment(value: 'agenda', label: Text('Agenda')),
                          ],
                          selected: {mode},
                          onSelectionChanged: (value) {
                            mode = value.first;
                            load();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    _Legend('Task', AppColors.blue),
                    _Legend('Milestone', AppColors.purple),
                    _Legend('Deadline', AppColors.red),
                    _Legend('Project start', AppColors.orange),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (mode == 'agenda')
          _Agenda(events: events, onOpen: openEvent, onDelete: deleteEvent)
        else if (mode == 'day')
          _DayPanel(day: focus, events: onDay(focus), onOpen: openEvent, onDelete: deleteEvent)
        else if (mode == 'week')
          _Week(start: rangeStart, eventsOf: onDay, onOpen: openEvent, onDelete: deleteEvent)
        else ...[
          _Month(focus: focus, selected: selected, eventsOf: onDay, onSelect: (day) => setState(() => selected = day), onOpen: openEvent),
          const SizedBox(height: 12),
          _DayPanel(day: selected, events: onDay(selected), onOpen: openEvent, onDelete: deleteEvent),
        ],
        const SizedBox(height: 16),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ],
    );
  }
}

class _Month extends StatelessWidget {
  const _Month({required this.focus, required this.selected, required this.eventsOf, required this.onSelect, required this.onOpen});
  final DateTime focus;
  final DateTime selected;
  final List<Map<String, dynamic>> Function(DateTime day) eventsOf;
  final void Function(DateTime day) onSelect;
  final void Function(Map<String, dynamic> event) onOpen;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(focus.year, focus.month, 1);
    final days = DateUtils.getDaysInMonth(focus.year, focus.month);
    final leading = first.weekday - 1;
    final weeks = ((leading + days) / 7).ceil();
    final line = lineColor(context);
    final now = DateTime.now();
    return LayoutBuilder(builder: (context, box) {
      final phone = box.maxWidth < 560;
      final height = phone ? 58.0 : 128.0;
      const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line),
        ),
        child: Column(
          children: [
            Container(
              color: AppColors.black,
              height: 38,
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(child: Center(child: Text(phone ? names[i].substring(0, 1) : names[i], style: TextStyle(color: i >= 5 ? AppColors.orange : Colors.white, fontWeight: FontWeight.w700, fontSize: 13)))),
                ],
              ),
            ),
            for (var week = 0; week < weeks; week++)
              Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: Builder(builder: (context) {
                        final dayNumber = week * 7 + column - leading + 1;
                        final inMonth = dayNumber >= 1 && dayNumber <= days;
                        final day = DateTime(focus.year, focus.month, dayNumber);
                        final items = inMonth ? eventsOf(day) : const <Map<String, dynamic>>[];
                        final isToday = inMonth && DateUtils.isSameDay(day, now);
                        final isSelected = inMonth && DateUtils.isSameDay(day, selected);
                        return InkWell(
                          onTap: inMonth ? () => onSelect(day) : null,
                          child: Container(
                            height: height,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: !inMonth
                                  ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.04)
                                  : isSelected
                                      ? AppColors.orange.withValues(alpha: 0.10)
                                      : column >= 5
                                          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.02)
                                          : null,
                              border: Border(right: column == 6 ? BorderSide.none : BorderSide(color: line), top: BorderSide(color: line)),
                            ),
                            child: inMonth
                                ? Column(
                                    crossAxisAlignment: phone ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(color: isToday ? AppColors.orange : null, shape: BoxShape.circle, border: isSelected && !isToday ? Border.all(color: AppColors.orange) : null),
                                        child: Text('$dayNumber', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isToday ? Colors.white : null)),
                                      ),
                                      const SizedBox(height: 3),
                                      if (phone)
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: 3,
                                          runSpacing: 3,
                                          children: [for (final event in items.take(4)) Container(width: 7, height: 7, decoration: BoxDecoration(color: event['overdue'] == true ? AppColors.red : _eventColor(event), shape: BoxShape.circle))],
                                        )
                                      else ...[
                                        for (final event in items.take(3))
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 2),
                                            child: InkWell(
                                              onTap: () => onOpen(event),
                                              child: Container(
                                                width: double.infinity,
                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                                decoration: BoxDecoration(color: _eventColor(event).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(5), border: Border(left: BorderSide(color: event['overdue'] == true ? AppColors.red : _eventColor(event), width: 3))),
                                                child: Text(event['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                              ),
                                            ),
                                          ),
                                        if (items.length > 3) Text('+${items.length - 3} more', style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600)),
                                      ],
                                    ],
                                  )
                                : null,
                          ),
                        );
                      }),
                    ),
                ],
              ),
          ],
        ),
      );
    });
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event, required this.onOpen, required this.onDelete});
  final Map<String, dynamic> event;
  final void Function(Map<String, dynamic> event) onOpen;
  final Future<void> Function(Map<String, dynamic> event) onDelete;

  @override
  Widget build(BuildContext context) {
    final color = event['overdue'] == true ? AppColors.red : _eventColor(event);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(event),
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(_eventType(event['type']?.toString() ?? ''), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              if (event['overdue'] == true) const Padding(padding: EdgeInsets.only(left: 8), child: Pill('Overdue', AppColors.red)),
              DeleteButton(tooltip: 'Delete', onPressed: () => onDelete(event)),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.day, required this.events, required this.onOpen, required this.onDelete});
  final DateTime day;
  final List<Map<String, dynamic>> events;
  final void Function(Map<String, dynamic> event) onOpen;
  final Future<void> Function(Map<String, dynamic> event) onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(DateFormat('EEEE, d MMMM').format(day), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                if (DateUtils.isSameDay(day, DateTime.now())) const Pill('Today', AppColors.orange),
                const SizedBox(width: 8),
                Pill('${events.length} item${events.length == 1 ? '' : 's'}', AppColors.muted),
              ],
            ),
            const SizedBox(height: 12),
            if (events.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Nothing planned for this day.', style: TextStyle(color: AppColors.muted)))
            else
              for (final event in events) _EventTile(event: event, onOpen: onOpen, onDelete: onDelete),
          ],
        ),
      ),
    );
  }
}

class _Week extends StatelessWidget {
  const _Week({required this.start, required this.eventsOf, required this.onOpen, required this.onDelete});
  final DateTime start;
  final List<Map<String, dynamic>> Function(DateTime day) eventsOf;
  final void Function(Map<String, dynamic> event) onOpen;
  final Future<void> Function(Map<String, dynamic> event) onDelete;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 760) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final day in days)
              if (eventsOf(day).isEmpty)
                // Empty days stay as one slim line so the week is easy to scan.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(child: Text(DateFormat('EEE, d MMM').format(day), style: const TextStyle(fontWeight: FontWeight.w700))),
                        if (DateUtils.isSameDay(day, DateTime.now())) ...[const Pill('Today', AppColors.orange), const SizedBox(width: 8)],
                        const Text('Nothing planned', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                )
              else
                _DayPanel(day: day, events: eventsOf(day), onOpen: onOpen, onDelete: onDelete),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final day in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(color: DateUtils.isSameDay(day, DateTime.now()) ? AppColors.orange : AppColors.black, borderRadius: BorderRadius.circular(8)),
                          child: Column(
                            children: [
                              Text(DateFormat('EEE').format(day), style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                              Text('${day.day}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (eventsOf(day).isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Center(child: Text('—', style: TextStyle(color: AppColors.muted)))),
                        for (final event in eventsOf(day))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: InkWell(
                              onTap: () => onOpen(event),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                decoration: BoxDecoration(color: _eventColor(event).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6), border: Border(left: BorderSide(color: event['overdue'] == true ? AppColors.red : _eventColor(event), width: 3))),
                                child: Text(event['title']?.toString() ?? '', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.events, required this.onOpen, required this.onDelete});
  final List<Map<String, dynamic>> events;
  final void Function(Map<String, dynamic> event) onOpen;
  final Future<void> Function(Map<String, dynamic> event) onDelete;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const EmptyView(title: 'No dates in this range', message: 'Tasks and deadlines you schedule will appear here.');
    final sorted = [...events]..sort((a, b) => (a['date']?.toString() ?? '').compareTo(b['date']?.toString() ?? ''));
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final event in sorted) {
      groups.putIfAbsent(event['date']?.toString() ?? '', () => []).add(event);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Row(
              children: [
                Text(
                  parseDate(entry.key) == null ? entry.key : DateFormat('EEEE, d MMMM').format(parseDate(entry.key)!),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                if (parseDate(entry.key) != null && DateUtils.isSameDay(parseDate(entry.key), DateTime.now())) ...[const SizedBox(width: 8), const Pill('Today', AppColors.orange)],
              ],
            ),
          ),
          for (final event in entry.value) _EventTile(event: event, onOpen: onOpen, onDelete: onDelete),
        ],
      ],
    );
  }
}
