import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/api.dart';
import '../../core/charts.dart';
import '../../core/format.dart';
import '../../core/forms.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class PersonalFinanceScreen extends ConsumerStatefulWidget {
  const PersonalFinanceScreen({super.key});

  @override
  ConsumerState<PersonalFinanceScreen> createState() => _PersonalFinanceScreenState();
}

class _PersonalFinanceScreenState extends ConsumerState<PersonalFinanceScreen> {
  bool loading = true;
  String? error;
  String preset = 'THIS_MONTH';
  Map<String, dynamic> profile = {};
  Map<String, dynamic> overview = {};
  Map<String, dynamic> ledger = {};
  Map<String, dynamic> pocket = {};
  int page = 0;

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
      final nextProfile = await api.profile();
      Map<String, dynamic> nextOverview = {};
      Map<String, dynamic> nextLedger = {};
      Map<String, dynamic> nextPocket = {};
      if (nextProfile['setupCompleted'] == true) {
        nextOverview = await api.financeOverview(preset: preset);
        nextLedger = await api.ledger(preset: preset, page: page);
        final now = DateTime.now();
        nextPocket = await api.pocket(year: now.year, month: now.month);
      }
      if (!mounted) return;
      setState(() {
        profile = nextProfile;
        overview = nextOverview;
        ledger = nextLedger;
        pocket = nextPocket;
      });
    } on ApiException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RemoteBody(
      loading: loading,
      error: error,
      onRetry: load,
      child: profile['setupCompleted'] == true ? _dashboard() : _SetupWizard(onDone: load),
    );
  }

  Widget _dashboard() {
    final summary = asMap(overview['summary']);
    final currency = summary['currency']?.toString() ?? profile['currency']?.toString() ?? 'NAD';
    final rows = asList(ledger['items']);
    return PageBody(children: [
      const PageHeader(title: 'Personal finance', subtitle: 'Remaining is income minus expenses. Actual cash uses received income and paid expenses.'),
      RangeBar(preset: preset, onChanged: (value) {
        preset = value;
        page = 0;
        load();
      }),
      const SizedBox(height: 16),
      ResponsiveGrid(children: [
        StatCard(label: 'Income', value: money(summary['totalExpectedIncome'], currency: currency), icon: Icons.payments_rounded, color: AppColors.blue),
        StatCard(label: 'Expenses', value: money(asDouble(summary['totalPaidExpenses']) + asDouble(summary['totalCommittedUnpaid']), currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red, hint: 'Subtracted from income'),
        StatCard(label: 'Remaining', value: money(asDouble(summary['totalExpectedIncome']) - asDouble(summary['totalPaidExpenses']) - asDouble(summary['totalCommittedUnpaid']), currency: currency), icon: Icons.account_balance_wallet_rounded, color: AppColors.green, hint: 'Income minus expenses'),
        StatCard(label: 'Actual cash', value: money(summary['actualCash'], currency: currency), icon: Icons.account_balance_wallet_rounded, color: AppColors.green),
        StatCard(label: 'Received', value: money(summary['totalReceivedIncome'], currency: currency), icon: Icons.check_circle_rounded, color: AppColors.green),
        StatCard(label: 'Paid expenses', value: money(summary['totalPaidExpenses'], currency: currency), icon: Icons.receipt_long_rounded, color: AppColors.red),
        StatCard(label: 'Unpaid commitments', value: money(summary['totalCommittedUnpaid'], currency: currency), icon: Icons.schedule_rounded, color: AppColors.orange),
        StatCard(label: 'Unallocated', value: money(summary['unallocated'], currency: currency), icon: Icons.pie_chart_outline_rounded, color: AppColors.purple),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, constraints) {
        final charts = [
          ChartCard(title: 'Income vs expenses', child: CashBars(points: asList(overview['incomeVsExpenses']))),
          ChartCard(title: 'Expense mix', child: NamedPie(slices: asList(overview['expenseBreakdown']))),
        ];
        if (constraints.maxWidth < 900) return Column(children: [charts[0], const SizedBox(height: 12), charts[1]]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: charts[0]), const SizedBox(width: 12), Expanded(child: charts[1])]);
      }),
      const SizedBox(height: 12),
      _PocketPanel(pocket: pocket, currency: currency, onChanged: load),
      const SizedBox(height: 12),
      SectionCard(
        title: 'Ledger',
        trailing: Text('Opening ${money(ledger['openingBalance'], currency: currency)} · Closing ${money(ledger['closingBalance'], currency: currency)}'),
        child: Column(
          children: [
            LedgerTable(
              rows: rows,
              currency: currency,
              onDelete: (row) async {
                final kind = row['kind']?.toString() ?? '';
                final ok = await confirmAction(context, 'Delete this ${kind.toLowerCase()} entry?');
                if (!ok || !mounted) return;
                if (kind == 'INCOME') {
                  await runAction(this.context, () => ref.read(apiProvider).skipIncome(row['id'].toString()), success: 'Income deleted');
                } else {
                  await runAction(this.context, () => ref.read(apiProvider).skipExpense(row['id'].toString()), success: 'Expense deleted');
                }
                load();
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text('Income ${money(ledger['totalIncome'], currency: currency)} · Expenses ${money(ledger['totalExpense'], currency: currency)}'),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(onPressed: page == 0 ? null : () { page -= 1; load(); }, icon: const Icon(Icons.chevron_left_rounded)),
                    Text('${page + 1}'),
                    IconButton(
                      onPressed: rows.length < 20 ? null : () { page += 1; load(); },
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ]);
  }
}

class _PocketPanel extends ConsumerWidget {
  const _PocketPanel({required this.pocket, required this.currency, required this.onChanged});
  final Map<String, dynamic> pocket;
  final String currency;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = asList(pocket['transactions']);
    return SectionCard(
      title: 'Pocket money',
      trailing: AddButton(tooltip: 'Record pocket spending', onPressed: () => _spend(context, ref)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text('Allocated ${money(pocket['allocated'], currency: currency)}'),
              Text('Spent ${money(pocket['spent'], currency: currency)}'),
              Text('Left ${money(pocket['remaining'], currency: currency)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => _allocate(context, ref), child: const Text('Change this month’s allocation')),
          ),
          if (txns.isEmpty) const Text('No pocket spending recorded this month.') else
            for (final txn in txns)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(txn['description']?.toString() ?? ''),
                subtitle: Text(prettyDate(txn['date'])),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MoneyText(-asDouble(txn['amount']), currency: currency, signed: true),
                    DeleteButton(
                      tooltip: 'Delete pocket spending',
                      onPressed: () async {
                        final ok = await confirmAction(context, 'Delete this pocket spending?');
                        if (!ok || !context.mounted) return;
                        await runAction(context, () => ref.read(apiProvider).deletePocket(txn['id'].toString()), success: 'Pocket spending deleted');
                        onChanged();
                      },
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _allocate(BuildContext context, WidgetRef ref) async {
    final amount = TextEditingController(text: pocket['allocated']?.toString() ?? '0');
    final notes = TextEditingController();
    await showAppForm(
      context,
      title: 'Pocket allocation',
      child: _SimpleForm(
        fields: [
          AppField(controller: amount, label: 'Amount', number: true, requiredField: true),
          AppField(controller: notes, label: 'Notes'),
        ],
        label: 'Save allocation',
        onSubmit: () async {
          final now = DateTime.now();
          await ref.read(apiProvider).allocatePocket({
            'amount': readAmount(amount),
            'year': now.year,
            'month': now.month,
            'notes': notes.text,
          });
        },
        onDone: onChanged,
      ),
    );
  }

  Future<void> _spend(BuildContext context, WidgetRef ref) async {
    final amount = TextEditingController();
    final description = TextEditingController();
    final notes = TextEditingController();
    var date = DateTime.now();
    await showAppForm(
      context,
      title: 'Pocket spending',
      child: _DatedForm(
        amount: amount,
        description: description,
        notes: notes,
        initialDate: date,
        onDate: (value) => date = value,
        onSubmit: (chosen) => ref.read(apiProvider).spendPocket({
          'amount': readAmount(amount),
          'description': description.text.trim(),
          'date': isoDate(chosen),
          'notes': notes.text,
        }),
        onDone: onChanged,
      ),
    );
  }
}

class _SimpleForm extends StatefulWidget {
  const _SimpleForm({required this.fields, required this.label, required this.onSubmit, required this.onDone});
  final List<Widget> fields;
  final String label;
  final Future<void> Function() onSubmit;
  final VoidCallback onDone;

  @override
  State<_SimpleForm> createState() => _SimpleFormState();
}

class _SimpleFormState extends State<_SimpleForm> {
  final _form = GlobalKey<FormState>();
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        children: [
          ...widget.fields,
          SubmitBar(
            label: widget.label,
            busy: busy,
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              setState(() => busy = true);
              final ok = await runAction(context, widget.onSubmit, success: 'Saved');
              if (!mounted) return;
              setState(() => busy = false);
              if (!ok || !context.mounted) return;
              Navigator.pop(context);
              widget.onDone();
            },
          ),
        ],
      ),
    );
  }
}

class _DatedForm extends StatefulWidget {
  const _DatedForm({required this.amount, required this.description, required this.notes, required this.initialDate, required this.onDate, required this.onSubmit, required this.onDone});
  final TextEditingController amount;
  final TextEditingController description;
  final TextEditingController notes;
  final DateTime initialDate;
  final ValueChanged<DateTime> onDate;
  final Future<void> Function(DateTime date) onSubmit;
  final VoidCallback onDone;

  @override
  State<_DatedForm> createState() => _DatedFormState();
}

class _DatedFormState extends State<_DatedForm> {
  final _form = GlobalKey<FormState>();
  late DateTime date = widget.initialDate;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        children: [
          AppField(controller: widget.description, label: 'Description', requiredField: true),
          AppField(controller: widget.amount, label: 'Amount', number: true, requiredField: true),
          DateField(label: 'Date', value: date, onPick: (value) => setState(() => date = value)),
          AppField(controller: widget.notes, label: 'Notes'),
          SubmitBar(
            label: 'Save',
            busy: busy,
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              setState(() => busy = true);
              final ok = await runAction(context, () => widget.onSubmit(date), success: 'Saved');
              if (!mounted) return;
              setState(() => busy = false);
              if (!ok || !context.mounted) return;
              Navigator.pop(context);
              widget.onDone();
            },
          ),
        ],
      ),
    );
  }
}

class _SetupWizard extends ConsumerStatefulWidget {
  const _SetupWizard({required this.onDone});
  final VoidCallback onDone;

  @override
  ConsumerState<_SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends ConsumerState<_SetupWizard> {
  final _form = GlobalKey<FormState>();
  final income = TextEditingController();
  final name = TextEditingController(text: 'Salary');
  final pocket = TextEditingController(text: '0');
  final savings = TextEditingController(text: '0');
  String currency = 'NAD';
  String frequency = 'MONTHLY';
  DateTime paymentDate = DateTime.now();
  bool fixed = true;
  bool autoConfirm = false;
  int step = 0;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return PageBody(children: [
      const PageHeader(title: 'Set up personal finance', subtitle: 'This creates your income schedule. Nothing is marked received until you confirm it.'),
      LinearProgressIndicator(value: (step + 1) / 3, color: AppColors.orange, backgroundColor: AppColors.lightOrange),
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (step == 0) ...[
                  AppField(controller: name, label: 'Income name', requiredField: true),
                  AppField(controller: income, label: 'Amount each payment', number: true, requiredField: true),
                  ChoiceField(label: 'Currency', value: currency, options: const [('NAD', 'Namibia dollar (N\$)'), ('USD', 'US dollar'), ('ZAR', 'South African rand'), ('EUR', 'Euro')], onChanged: (value) => setState(() => currency = value)),
                ],
                if (step == 1) ...[
                  ChoiceField(label: 'How often', value: frequency, options: frequencies, onChanged: (value) => setState(() => frequency = value)),
                  DateField(label: 'First payment date', value: paymentDate, onPick: (value) => setState(() => paymentDate = value)),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Fixed amount'), value: fixed, onChanged: (value) => setState(() => fixed = value)),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mark future income received automatically'), subtitle: const Text('Leave this off if you want to confirm each payment.'), value: autoConfirm, onChanged: (value) => setState(() => autoConfirm = value)),
                ],
                if (step == 2) ...[
                  AppField(controller: pocket, label: 'Monthly pocket money', number: true, requiredField: true),
                  AppField(controller: savings, label: 'Planned monthly savings', number: true, requiredField: true, hint: 'This is an allocation, not cash moved yet'),
                  const SizedBox(height: 8),
                  Text('You will receive ${money(readAmount(income), currency: currency)} on a ${frequency.toLowerCase().replaceAll('_', ' ')} schedule starting ${prettyDate(isoDate(paymentDate))}.'),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (step > 0) TextButton(onPressed: () => setState(() => step -= 1), child: const Text('Back')),
                    const Spacer(),
                    FilledButton(
                      onPressed: busy ? null : () async {
                        if (!_form.currentState!.validate()) return;
                        if (step < 2) {
                          setState(() => step += 1);
                          return;
                        }
                        setState(() => busy = true);
                        final ok = await runAction(context, () => ref.read(apiProvider).setup({
                          'monthlyIncome': readAmount(income),
                          'currency': currency,
                          'frequency': frequency,
                          'paymentDate': isoDate(paymentDate),
                          'fixed': fixed,
                          'autoConfirm': autoConfirm,
                          'pocketMoney': readAmount(pocket),
                          'monthlySavings': readAmount(savings),
                          'incomeName': name.text.trim(),
                        }), success: 'Personal finance is ready');
                        if (!mounted) return;
                        setState(() => busy = false);
                        if (ok) widget.onDone();
                      },
                      child: Text(step == 2 ? 'Create setup' : 'Continue'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ]);
  }
}
