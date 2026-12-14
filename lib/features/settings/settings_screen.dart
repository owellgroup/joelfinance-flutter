import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/widgets.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool loading = true;
  String? error;
  String theme = 'SYSTEM';
  String currency = 'NAD';
  bool autoConfirm = false;
  bool compact = false;
  final name = TextEditingController();
  final currentPassword = TextEditingController();
  final nextPassword = TextEditingController();
  List<Map<String, dynamic>> notes = [];
  int unread = 0;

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
      final settings = await api.settings();
      final notifications = await api.notifications();
      if (!mounted) return;
      name.text = settings['displayName']?.toString() ?? '';
      setState(() {
        theme = settings['theme']?.toString() ?? 'SYSTEM';
        currency = settings['currency']?.toString() ?? 'NAD';
        autoConfirm = settings['autoConfirmIncome'] == true;
        compact = settings['compactTables'] == true;
        notes = asList(notifications['items']);
        unread = (notifications['unread'] as num?)?.toInt() ?? 0;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    final ok = await runAction(context, () async {
      await ref.read(apiProvider).saveSettings({
        'theme': theme,
        'currency': currency,
        'displayName': name.text.trim(),
        'autoConfirmIncome': autoConfirm,
        'compactTables': compact,
      });
      await ref.read(sessionProvider).refreshUser();
    }, success: 'Settings saved');
    if (ok) load();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: PageBody(children: [
        PageHeader(title: 'Settings', subtitle: user['email']?.toString() ?? '', action: IconButton(tooltip: 'Sign out', onPressed: () async {
          final ok = await confirmAction(context, 'Sign out of JoelFinance on this device?');
          if (ok) await ref.read(sessionProvider).signOut();
        }, icon: const Icon(Icons.logout_rounded))),
        SectionCard(
          title: 'Profile',
          child: Column(
            children: [
              AppField(controller: name, label: 'Display name'),
              ChoiceField(label: 'Theme', value: theme, options: const [('SYSTEM', 'Match device'), ('LIGHT', 'Light'), ('DARK', 'Dark')], onChanged: (value) => setState(() => theme = value)),
              ChoiceField(label: 'Currency', value: currency, options: const [('NAD', 'Namibia dollar'), ('USD', 'US dollar'), ('ZAR', 'South African rand'), ('EUR', 'Euro')], onChanged: (value) => setState(() => currency = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Auto-confirm income'), subtitle: const Text('New schedules can still override this.'), value: autoConfirm, onChanged: (value) => setState(() => autoConfirm = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Compact tables'), value: compact, onChanged: (value) => setState(() => compact = value)),
              SubmitBar(label: 'Save settings', onPressed: save),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Password',
          child: Column(
            children: [
              AppField(controller: currentPassword, label: 'Current password', requiredField: true, obscure: true),
              AppField(controller: nextPassword, label: 'New password', requiredField: true, hint: 'At least 8 characters', obscure: true),
              SubmitBar(
                label: 'Change password',
                onPressed: () async {
                  if (nextPassword.text.length < 8) {
                    toast(context, 'Use at least 8 characters.', error: true);
                    return;
                  }
                  final ok = await runAction(context, () => ref.read(apiProvider).changePassword(currentPassword.text, nextPassword.text), success: 'Password updated');
                  if (ok) {
                    currentPassword.clear();
                    nextPassword.clear();
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Notifications',
          trailing: unread == 0 ? null : TextButton(onPressed: () async { await runAction(context, () => ref.read(apiProvider).readAllNotifications()); load(); }, child: Text('Mark $unread read')),
          child: notes.isEmpty
              ? const Text('No notifications yet. Due income, overdue expenses, and forex alerts appear here.')
              : Column(
                  children: [
                    for (final note in notes)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(note['title']?.toString() ?? '', style: TextStyle(fontWeight: note['read'] == true ? FontWeight.w500 : FontWeight.w800)),
                        subtitle: Text('${note['body'] ?? ''}\n${prettyDate(note['noticeDate'])}'),
                        isThreeLine: true,
                        trailing: note['read'] == true
                            ? null
                            : IconButton(
                                tooltip: 'Mark read',
                                onPressed: () async {
                                  await runAction(context, () => ref.read(apiProvider).readNotification(note['id'].toString()));
                                  load();
                                },
                                icon: const Icon(Icons.mark_email_read_rounded),
                              ),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }
}
