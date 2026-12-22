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
  String theme = 'LIGHT';
  String currency = 'NAD';
  bool autoConfirm = false;
  bool compact = false;
  final name = TextEditingController();
  final currentPassword = TextEditingController();
  final nextPassword = TextEditingController();
  final confirmPassword = TextEditingController();
  List<Map<String, dynamic>> notes = [];
  List<Map<String, dynamic>> admins = [];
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
      List<Map<String, dynamic>> people = [];
      try {
        people = await api.admins();
      } catch (_) {}
      if (!mounted) return;
      name.text = settings['displayName']?.toString() ?? '';
      setState(() {
        theme = settings['theme']?.toString() == 'DARK' ? 'DARK' : 'LIGHT';
        currency = settings['currency']?.toString() ?? 'NAD';
        autoConfirm = settings['autoConfirmIncome'] == true;
        compact = settings['compactTables'] == true;
        notes = asList(notifications['items']);
        unread = (notifications['unread'] as num?)?.toInt() ?? 0;
        admins = people;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _addAdmin() async {
    final email = TextEditingController();
    final name = TextEditingController();
    final password = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Add admin',
      child: Form(
        key: formKey,
        child: Column(
          children: [
            AppField(controller: name, label: 'Full name', requiredField: true),
            AppField(controller: email, label: 'Email', requiredField: true),
            AppField(controller: password, label: 'Password', requiredField: true, obscure: true, hint: 'At least 8 characters'),
            SubmitBar(label: 'Add admin', onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              if (password.text.length < 8) {
                toast(context, 'Use at least 8 characters.', error: true);
                return;
              }
              final ok = await runAction(context, () => ref.read(apiProvider).createAdmin({
                'email': email.text.trim(),
                'fullName': name.text.trim(),
                'password': password.text,
              }), success: 'Admin added');
              if (!ok || !mounted) return;
              Navigator.pop(context);
              load();
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _editAdmin(Map<String, dynamic> admin) async {
    final name = TextEditingController(text: admin['fullName']?.toString() ?? '');
    final password = TextEditingController();
    var enabled = admin['enabled'] != false;
    final formKey = GlobalKey<FormState>();
    await showAppForm(
      context,
      title: 'Edit admin',
      child: Form(
        key: formKey,
        child: StatefulBuilder(builder: (context, setLocal) {
          return Column(
            children: [
              AppField(controller: name, label: 'Full name', requiredField: true),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Account enabled'), value: enabled, onChanged: admin['self'] == true ? null : (value) => setLocal(() => enabled = value)),
              AppField(controller: password, label: 'New password', obscure: true, hint: 'Leave blank to keep the current password'),
              SubmitBar(label: 'Save admin', onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                if (password.text.isNotEmpty && password.text.length < 8) {
                  toast(context, 'Use at least 8 characters.', error: true);
                  return;
                }
                final ok = await runAction(context, () async {
                  await ref.read(apiProvider).updateAdmin(admin['id'].toString(), {'fullName': name.text.trim(), 'enabled': enabled});
                  if (password.text.isNotEmpty) {
                    await ref.read(apiProvider).resetAdminPassword(admin['id'].toString(), password.text);
                  }
                }, success: 'Admin updated');
                if (!ok || !context.mounted) return;
                Navigator.pop(context);
                load();
              }),
            ],
          );
        }),
      ),
    );
  }

  Future<void> _removeAdmin(Map<String, dynamic> admin) async {
    final ok = await confirmAction(context, 'Remove ${admin['email']}? Accounts with finance records should be disabled instead.');
    if (!ok || !mounted) return;
    final removed = await runAction(context, () => ref.read(apiProvider).deleteAdmin(admin['id'].toString()), success: 'Admin removed');
    if (removed) load();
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
              ChoiceField(label: 'Theme', value: theme, options: const [('LIGHT', 'White'), ('DARK', 'Dark')], onChanged: (value) => setState(() => theme = value)),
              ChoiceField(label: 'Currency', value: currency, options: const [('NAD', 'Namibia dollar'), ('USD', 'US dollar'), ('ZAR', 'South African rand'), ('EUR', 'Euro')], onChanged: (value) => setState(() => currency = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Auto-confirm income'), subtitle: const Text('New schedules can still override this.'), value: autoConfirm, onChanged: (value) => setState(() => autoConfirm = value)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Compact tables'), value: compact, onChanged: (value) => setState(() => compact = value)),
              SubmitBar(label: 'Save settings', onPressed: save),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Change password',
          child: Column(
            children: [
              const Align(alignment: Alignment.centerLeft, child: Text('Update the password for the account you are signed in with.')),
              const SizedBox(height: 12),
              AppField(controller: currentPassword, label: 'Current password', requiredField: true, obscure: true),
              AppField(controller: nextPassword, label: 'New password', requiredField: true, hint: 'At least 8 characters', obscure: true),
              AppField(controller: confirmPassword, label: 'Confirm new password', requiredField: true, obscure: true),
              SubmitBar(
                label: 'Change password',
                onPressed: () async {
                  if (nextPassword.text.length < 8) {
                    toast(context, 'Use at least 8 characters.', error: true);
                    return;
                  }
                  if (nextPassword.text != confirmPassword.text) {
                    toast(context, 'The new passwords do not match.', error: true);
                    return;
                  }
                  final ok = await runAction(context, () => ref.read(apiProvider).changePassword(currentPassword.text, nextPassword.text), success: 'Password updated');
                  if (ok) {
                    currentPassword.clear();
                    nextPassword.clear();
                    confirmPassword.clear();
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Administrators',
          trailing: TextButton(onPressed: _addAdmin, child: const Text('Add admin')),
          child: admins.isEmpty
              ? const Text('Administrators you add can sign in and manage JoelFinance.')
              : Column(
                  children: [
                    for (final admin in admins)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(admin['fullName']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${admin['email'] ?? ''}${admin['enabled'] == true ? '' : ' · disabled'}'),
                              Wrap(
                                children: [
                                  TextButton(onPressed: () => _editAdmin(admin), child: const Text('Edit')),
                                  if (admin['self'] != true) TextButton.icon(onPressed: () => _removeAdmin(admin), icon: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('Delete')),
                                ],
                              ),
                            ],
                          ),
                        ),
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
                        trailing: Wrap(
                          children: [
                            if (note['read'] != true)
                              IconButton(
                                tooltip: 'Mark read',
                                onPressed: () async {
                                  await runAction(context, () => ref.read(apiProvider).readNotification(note['id'].toString()));
                                  load();
                                },
                                icon: const Icon(Icons.mark_email_read_rounded),
                              ),
                            DeleteButton(
                              tooltip: 'Delete notification',
                              onPressed: () async {
                                final ok = await confirmAction(context, 'Delete this notification?');
                                if (!ok || !context.mounted) return;
                                await runAction(context, () => ref.read(apiProvider).deleteNotification(note['id'].toString()), success: 'Notification deleted');
                                load();
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }
}
