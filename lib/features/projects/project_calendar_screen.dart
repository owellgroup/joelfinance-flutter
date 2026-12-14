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

class ProjectCalendarScreen extends ConsumerStatefulWidget {
  const ProjectCalendarScreen({super.key});

  @override
  ConsumerState<ProjectCalendarScreen> createState() => _ProjectCalendarScreenState();
}

class _ProjectCalendarScreenState extends ConsumerState<ProjectCalendarScreen> {
  bool loading = true;
  String? error;
  DateTime focus = DateTime.now();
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

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final start = mode == 'agenda' ? DateTime(focus.year, focus.month, 1) : rangeStart;
      final end = mode == 'agenda' ? DateTime(focus.year, focus.month + 1, 0) : rangeEnd;
      final listed = await ref.read(apiProvider).projectCalendar(isoDate(start), isoDate(end));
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
      } else if (mode == 'week') {
        focus = focus.add(Duration(days: 7 * direction));
      } else {
        focus = DateTime(focus.year, focus.month + direction, 1);
      }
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

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        const PageHeader(title: 'Calendar', subtitle: 'Starts, deadlines, tasks, and milestones from your projects.'),
        const ProjectNav(),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(onPressed: () => shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Text(prettyDate(isoDate(focus)), style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(onPressed: () => shift(1), icon: const Icon(Icons.chevron_right_rounded)),
            for (final item in const [('month', 'Month'), ('week', 'Week'), ('day', 'Day'), ('agenda', 'Agenda')])
              ChoiceChip(
                label: Text(item.$2),
                selected: mode == item.$1,
                selectedColor: AppColors.orange,
                labelStyle: TextStyle(color: mode == item.$1 ? Colors.white : null),
                onSelected: (_) {
                  mode = item.$1;
                  load();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (mode == 'agenda' || mode == 'day')
          _Agenda(events: mode == 'day' ? onDay(focus) : events, onOpen: openEvent)
        else if (mode == 'week')
          _Week(start: rangeStart, eventsOf: onDay, onOpen: openEvent)
        else
          _Month(focus: focus, eventsOf: onDay, onOpen: openEvent),
      ]),
    );
  }
}

class _Month extends StatelessWidget {
  const _Month({required this.focus, required this.eventsOf, required this.onOpen});
  final DateTime focus;
  final List<Map<String, dynamic>> Function(DateTime day) eventsOf;
  final void Function(Map<String, dynamic> event) onOpen;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(focus.year, focus.month, 1);
    final days = DateUtils.getDaysInMonth(focus.year, focus.month);
    final leading = first.weekday - 1;
    final cells = leading + days;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, childAspectRatio: 0.8),
      itemCount: cells,
      itemBuilder: (context, index) {
        if (index < leading) return const SizedBox.shrink();
        final day = DateTime(focus.year, focus.month, index - leading + 1);
        final items = eventsOf(day);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${day.day}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                for (final event in items.take(3))
                  InkWell(
                    onTap: () => onOpen(event),
                    child: Text(event['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: event['overdue'] == true ? AppColors.red : AppColors.blue)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Week extends StatelessWidget {
  const _Week({required this.start, required this.eventsOf, required this.onOpen});
  final DateTime start;
  final List<Map<String, dynamic>> Function(DateTime day) eventsOf;
  final void Function(Map<String, dynamic> event) onOpen;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 7; i++)
            SizedBox(
              width: 180,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(prettyDate(isoDate(start.add(Duration(days: i)))), style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      for (final event in eventsOf(start.add(Duration(days: i))))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(event['title']?.toString() ?? '', style: const TextStyle(fontSize: 13)),
                          onTap: () => onOpen(event),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.events, required this.onOpen});
  final List<Map<String, dynamic>> events;
  final void Function(Map<String, dynamic> event) onOpen;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const EmptyView(title: 'No dates in this range', message: 'Tasks and deadlines you schedule will appear here.');
    final sorted = [...events]..sort((a, b) => (a['date']?.toString() ?? '').compareTo(b['date']?.toString() ?? ''));
    return Column(
      children: [
        for (final event in sorted)
          Card(
            child: ListTile(
              title: Text(event['title']?.toString() ?? ''),
              subtitle: Text('${prettyDate(event['date'])} · ${event['type']?.toString().replaceAll('_', ' ') ?? ''}'),
              trailing: event['overdue'] == true ? const StatusChip('OVERDUE') : null,
              onTap: () => onOpen(event),
            ),
          ),
      ],
    );
  }
}
