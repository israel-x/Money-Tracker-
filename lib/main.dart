import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'services/ledger.dart';
import 'services/sms_bridge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Ledger.instance.open();
  runApp(const MoneyTrackerApp());
}

const Color ink = Color(0xFF101114);
const Color panel = Color(0xFF1B1C20);
const Color panel2 = Color(0xFF25262B);
const Color yellow = Color(0xFFFFD642);
const Color green = Color(0xFF72D6A0);
const Color orange = Color(0xFFFFA45B);

class MoneyTrackerApp extends StatefulWidget {
  const MoneyTrackerApp({super.key});
  @override
  State<MoneyTrackerApp> createState() => _MoneyTrackerAppState();
}

class _MoneyTrackerAppState extends State<MoneyTrackerApp> {
  bool amharic = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Money Tracker',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: yellow, secondary: yellow, surface: panel),
      appBarTheme: const AppBarTheme(backgroundColor: ink, foregroundColor: Colors.white, centerTitle: true),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: panel2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      useMaterial3: true,
    ),
    home: MainShell(amharic: amharic, onLanguage: (v) => setState(() => amharic = v)),
  );
}

String money(num value, String currency) {
  final f = NumberFormat('#,##0.##');
  return '${currency == 'ETB' ? 'ETB' : currency} ${f.format(value)}';
}

class MainShell extends StatefulWidget {
  final bool amharic;
  final ValueChanged<bool> onLanguage;
  const MainShell({super.key, required this.amharic, required this.onLanguage});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int tab = 0;
  List<Map<String, Object?>> accounts = [];
  List<Map<String, Object?>> txs = [];
  bool loading = true;
  String status = 'SMS tracking not enabled';
  StreamSubscription? smsSub;

  String t(String en, String am) => widget.amharic ? am : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    SmsBridge.messages.listen((messages) async {
      for (final message in messages) {
        await Ledger.instance.importSms(message);
      }
      await refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) syncPendingSms();
  }

  Future<void> syncPendingSms() async {
    try {
      final pending = await SmsBridge.takePending();
      for (final sms in pending) {
        await Ledger.instance.importSms(sms);
      }
      if (pending.isNotEmpty) await refresh();
    } catch (_) {}
  }

  Future<void> refresh() async {
    final a = await Ledger.instance.accounts();
    final tx = await Ledger.instance.transactions();
    if (mounted) setState(() { accounts = a; txs = tx; loading = false; });
  }

  Future<void> addAccount() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const AccountForm()));
    if (changed == true) refresh();
  }

  Future<void> addTransaction() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => TransactionForm(accounts: accounts)));
    if (changed == true) refresh();
  }

  double get assets => accounts.where((a) => a['exclude'] != 1 && a['kind'] != 'I owe / Payables' && a['kind'] != 'Credit card').fold<double>(0, (s, a) => s + ((a['balance'] as num?)?.toDouble() ?? 0));
  double get liabilities => accounts.where((a) => a['exclude'] != 1 && (a['kind'] == 'I owe / Payables' || a['kind'] == 'Credit card')).fold<double>(0, (s, a) => s + ((a['balance'] as num?)?.toDouble() ?? 0));
  double get netWorth => assets - liabilities;

  @override
  Widget build(BuildContext context) {
    final pages = [
      dashboard(),
      TransactionList(transactions: txs, onRefresh: refresh),
      AccountsPage(accounts: accounts, onAdd: addAccount, onRefresh: refresh),
      InsightsPage(transactions: txs, accounts: accounts),
      SettingsPage(amharic: widget.amharic, onLanguage: widget.onLanguage, status: status, onSms: enableSms),
    ];
    return Scaffold(
      body: SafeArea(child: loading ? const Center(child: CircularProgressIndicator()) : pages[tab]),
      floatingActionButton: FloatingActionButton(
        backgroundColor: yellow, foregroundColor: ink, onPressed: addTransaction,
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: panel, shape: const CircularNotchedRectangle(), notchMargin: 7,
        child: SizedBox(height: 62, child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          nav(Icons.home_outlined, t('Home','መነሻ'), 0),
          nav(Icons.receipt_long_outlined, t('Transactions','ግብይቶች'), 1),
          const SizedBox(width: 45),
          nav(Icons.account_balance_wallet_outlined, t('Accounts','ሂሳቦች'), 2),
          nav(Icons.insights_outlined, t('Insights','ግንዛቤ'), 3),
        ])),
      ),
    );
  }

  Widget nav(IconData icon, String label, int index) => InkWell(
    onTap: () => setState(() => tab = index),
    child: SizedBox(width: 66, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, color: tab == index ? yellow : Colors.white54, size: 22),
      Text(label, style: TextStyle(fontSize: 10, color: tab == index ? yellow : Colors.white54)),
    ])),
  );

  Widget dashboard() {
    final recent = txs.take(5).toList();
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 90), children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: yellow, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.account_balance_wallet, color: ink)),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Money Tracker', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)), Text('Your money, organized.', style: TextStyle(color: Colors.white54))])),
          IconButton(onPressed: () => setState(() => tab = 4), icon: const Icon(Icons.settings_outlined)),
        ]),
        const SizedBox(height: 18),
        Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: const Color(0xFF302A18), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF5B4B1D))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('NET WORTH', style: TextStyle(color: Colors.white70, letterSpacing: 1.2)),
          const SizedBox(height: 8),
          Text(money(netWorth, 'ETB'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: metric('Assets', assets, green)),
            const SizedBox(width: 10),
            Expanded(child: metric('Liabilities', liabilities, orange)),
          ]),
        ])),
        const SizedBox(height: 18),
        sectionHeader('Accounts & Wallets', action: 'Add', onTap: addAccount),
        if (accounts.isEmpty) empty('No accounts yet', 'Add cash, a bank account, wallet, or debt account.'),
        ...accounts.take(6).map(accountRow),
        const SizedBox(height: 12),
        sectionHeader('Recent transactions', action: 'View all', onTap: () => setState(() => tab = 1)),
        if (recent.isEmpty) empty('No transactions yet', 'Tap + to add income, an expense, or a transfer.'),
        ...recent.map(transactionRow),
        const SizedBox(height: 12),
        sectionHeader('SMS tracking'),
        Card(color: panel, child: ListTile(
          leading: const Icon(Icons.sms_outlined, color: yellow),
          title: const Text('Automatic SMS tracking'),
          subtitle: Text(status, style: const TextStyle(color: Colors.white60)),
          trailing: TextButton(onPressed: enableSms, child: const Text('Set up')),
        )),
        const SizedBox(height: 8),
        const Text('Historical SMS import is limited to the last three calendar months. Only supported financial messages should be imported.', style: TextStyle(color: Colors.white38, fontSize: 12)),
      ]),
    );
  }

  Widget metric(String label, double value, Color color) => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(14)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Colors.white60)),
    const SizedBox(height: 5),
    Text(money(value, 'ETB'), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
  ]));

  Widget sectionHeader(String title, {String? action, VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))), if (action != null) TextButton(onPressed: onTap, child: Text(action))]),
  );

  Widget empty(String title, String subtitle) => Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16)), child: Column(children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 5), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54))]));

  Widget accountRow(Map<String, Object?> a) => Card(color: panel, child: ListTile(
    leading: CircleAvatar(backgroundColor: yellow, foregroundColor: ink, child: Icon(iconFor(a['icon'] as String? ?? 'wallet'))),
    title: Text('${a['name']}'),
    subtitle: Text('${a['kind']} • ${a['currency']}'),
    trailing: Text(money((a['balance'] as num?) ?? 0, '${a['currency']}'), style: const TextStyle(fontWeight: FontWeight.bold)),
  ));

  Widget transactionRow(Map<String, Object?> tx) {
    final type = '${tx['type']}';
    final amount = (tx['amount'] as num?)?.toDouble() ?? 0;
    final c = type == 'Income' ? green : type == 'Expense' ? orange : yellow;
    return Card(color: panel, child: ListTile(
      leading: CircleAvatar(backgroundColor: panel2, child: Icon(type == 'Income' ? Icons.south_west : type == 'Expense' ? Icons.north_east : Icons.swap_horiz, color: c)),
      title: Text('${tx['title'] ?? tx['category'] ?? type}'),
      subtitle: Text('${tx['category']} • ${tx['date']}'),
      trailing: Text('${type == 'Income' ? '+' : type == 'Expense' ? '−' : ''}${money(amount, '${tx['currency']}')}', style: TextStyle(color: c, fontWeight: FontWeight.bold)),
    ));
  }

  Future<void> enableSms() async {
    final statusPermission = await Permission.sms.request();
    if (!statusPermission.isGranted) {
      if (mounted) setState(() => status = 'SMS permission not granted');
      return;
    }
    try {
      final result = await SmsBridge.importLastThreeMonths();
      for (final sms in result) {
        await Ledger.instance.importSms(sms);
      }
      await syncPendingSms();
      if (mounted) setState(() => status = 'SMS permission granted; scanned ${result.length} accessible messages');
      await refresh();
    } on PlatformException catch (e) {
      if (mounted) setState(() => status = 'SMS scan unavailable: ${e.message ?? 'unknown error'}');
    } catch (_) {
      if (mounted) setState(() => status = 'SMS permission granted; scan could not complete');
    }
  }
}

IconData iconFor(String icon) {
  switch (icon) {
    case 'bank': return Icons.account_balance;
    case 'cash': return Icons.payments_outlined;
    case 'card': return Icons.credit_card;
    case 'debt': return Icons.handshake_outlined;
    case 'investment': return Icons.trending_up;
    case 'wallet': return Icons.account_balance_wallet_outlined;
    default: return Icons.account_balance_wallet_outlined;
  }
}

class AccountsPage extends StatelessWidget {
  final List<Map<String, Object?>> accounts;
  final VoidCallback onAdd;
  final VoidCallback onRefresh;
  const AccountsPage({super.key, required this.accounts, required this.onAdd, required this.onRefresh});
  @override
  Widget build(BuildContext context) {
    final assets = accounts.where((a) => a['exclude'] != 1 && !['I owe / Payables', 'Credit card'].contains(a['kind'])).fold<double>(0, (s, a) => s + ((a['balance'] as num?)?.toDouble() ?? 0));
    final liabilities = accounts.where((a) => a['exclude'] != 1 && ['I owe / Payables', 'Credit card'].contains(a['kind'])).fold<double>(0, (s, a) => s + ((a['balance'] as num?)?.toDouble() ?? 0));
    return Scaffold(appBar: AppBar(title: const Text('Accounts & Net Worth'), actions: [IconButton(onPressed: onAdd, icon: const Icon(Icons.add))]), body: ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [Expanded(child: smallMetric('Assets', assets, green)), const SizedBox(width: 10), Expanded(child: smallMetric('Liabilities', liabilities, orange))]),
      const SizedBox(height: 12),
      smallMetric('Net Worth', assets - liabilities, yellow),
      const SizedBox(height: 20),
      Row(children: [const Expanded(child: Text('All accounts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))), FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: const Text('Add account'))]),
      const SizedBox(height: 8),
      if (accounts.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Text('Add your first account to begin.', textAlign: TextAlign.center)),
      ...accounts.map((a) => Card(color: panel, child: ListTile(leading: CircleAvatar(backgroundColor: yellow, foregroundColor: ink, child: Icon(iconFor(a['icon'] as String? ?? 'wallet'))), title: Text('${a['name']}'), subtitle: Text('${a['kind']} • ${a['currency']}'), trailing: Text(money((a['balance'] as num?) ?? 0, '${a['currency']}'))))),
      const SizedBox(height: 18),
      const Text('Receivables and payables can be created as account types. Record repayments as linked transactions so balances stay consistent.', style: TextStyle(color: Colors.white54)),
    ]));
  }
  Widget smallMetric(String title, double value, Color color) => Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: Colors.white54)), const SizedBox(height: 8), Text(money(value, 'ETB'), style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold))]));
}

class AccountForm extends StatefulWidget {
  const AccountForm({super.key});
  @override
  State<AccountForm> createState() => _AccountFormState();
}
class _AccountFormState extends State<AccountForm> {
  final name = TextEditingController();
  final amount = TextEditingController(text: '0');
  final note = TextEditingController();
  String kind = 'Default';
  String currency = 'ETB';
  String icon = 'wallet';
  bool exclude = false;
  bool saving = false;
  final kinds = ['Default', 'Cash', 'Debit card', 'Credit card', 'Virtual account', 'Investment', 'Owes me / Receivables', 'I owe / Payables'];
  @override
  void dispose() { name.dispose(); amount.dispose(); note.dispose(); super.dispose(); }
  Future<void> save() async {
    final n = name.text.trim();
    final v = double.tryParse(amount.text.replaceAll(',', ''));
    if (n.isEmpty || v == null || v < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter an account name and a valid non-negative opening amount.')));
      return;
    }
    setState(() => saving = true);
    await Ledger.instance.addAccount(name: n, kind: kind, currency: currency, balance: v, icon: icon, exclude: exclude, note: note.text.trim());
    if (mounted) Navigator.pop(context, true);
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Add Account'), leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), actions: [IconButton(onPressed: saving ? null : save, icon: const Icon(Icons.check))]), body: ListView(padding: const EdgeInsets.all(16), children: [
    fieldLabel('Account name'), TextField(controller: name, decoration: const InputDecoration(hintText: 'e.g. CBE, Cash, Telebirr')),
    fieldLabel('Type'), DropdownButtonFormField(value: kind, items: kinds.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => kind = v ?? kind)),
    fieldLabel('Currency'), DropdownButtonFormField(value: currency, items: ['ETB', 'USD', 'EUR', 'GBP', 'KES'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => currency = v ?? currency)),
    fieldLabel('Opening amount'), TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: '0')),
    fieldLabel('Icon'), Wrap(spacing: 10, children: ['wallet', 'cash', 'bank', 'card', 'debt', 'investment'].map((e) => ChoiceChip(label: Text(e), selected: icon == e, onSelected: (_) => setState(() => icon = e))).toList()),
    SwitchListTile(value: exclude, onChanged: (v) => setState(() => exclude = v), title: const Text('Exclude from totals'), contentPadding: EdgeInsets.zero),
    fieldLabel('Note'), TextField(controller: note, maxLines: 3, decoration: const InputDecoration(hintText: 'Optional note')),
    const SizedBox(height: 20), FilledButton(onPressed: saving ? null : save, child: const Text('Save Account')),
  ]));
}

Widget fieldLabel(String label) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 7), child: Text(label, style: const TextStyle(color: yellow, fontWeight: FontWeight.w600)));

class TransactionForm extends StatefulWidget {
  final List<Map<String, Object?>> accounts;
  const TransactionForm({super.key, required this.accounts});
  @override
  State<TransactionForm> createState() => _TransactionFormState();
}
class _TransactionFormState extends State<TransactionForm> {
  final amount = TextEditingController();
  final title = TextEditingController();
  final note = TextEditingController();
  String type = 'Expense';
  String category = 'Food';
  String currency = 'ETB';
  int? from;
  int? to;
  int? account;
  DateTime date = DateTime.now();
  bool saving = false;
  final expenseCats = ['WiFi','Tax','I owe','Shopping','Food','Phone','Entertainment','Education','Beauty','Sports','Social','Transportation','Clothing','Car','Alcohol','Cigarettes','Electronics','Travel','Health','Pets','Repairs','Housing','Home','Gifts','Donations','Lottery','Snacks','Kids','Vegetables','Fruits','Bank Fees','Family Support','Business Expense','Utilities','Savings & Investments','Groceries','Debt Payments'];
  final incomeCats = ['Salary','Business Revenue','Freelance','Rental Income','Other Income','Refund','Investment Income'];
  @override
  void dispose() { amount.dispose(); title.dispose(); note.dispose(); super.dispose(); }
  Future<void> save() async {
    final v = double.tryParse(amount.text.replaceAll(',', ''));
    if (v == null || v <= 0) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter an amount greater than zero.'))); return; }
    if (type == 'Transfer' && (from == null || to == null || from == to)) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select two different accounts.'))); return; }
    if (type != 'Transfer' && widget.accounts.isNotEmpty && account == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select an account.'))); return; }
    setState(() => saving = true);
    await Ledger.instance.addTransaction(type: type, amount: v, category: type == 'Transfer' ? 'Transfer' : category, title: title.text.trim(), note: note.text.trim(), date: date, currency: currency, accountId: account, fromAccountId: from, toAccountId: to);
    if (mounted) Navigator.pop(context, true);
  }
  @override
  Widget build(BuildContext context) {
    final cats = type == 'Income' ? incomeCats : expenseCats;
    return Scaffold(appBar: AppBar(title: const Text('Add Transaction'), leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), actions: [IconButton(onPressed: save, icon: const Icon(Icons.check))]), body: ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<String>(segments: const [ButtonSegment(value: 'Expense', label: Text('Expense')), ButtonSegment(value: 'Income', label: Text('Income')), ButtonSegment(value: 'Transfer', label: Text('Transfer'))], selected: {type}, onSelectionChanged: (v) => setState(() { type = v.first; })),
      const SizedBox(height: 18),
              if (type != 'Transfer') ...[
                fieldLabel('Category'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: cats.map((c) => ChoiceChip(
                    label: Text(c),
                    selected: category == c,
                    onSelected: (_) => setState(() => category = c),
                  )).toList(),
                ),
              ] else ...[
                accountDropdown('From account', from, (v) => setState(() => from = v)),
                accountDropdown('To account', to, (v) => setState(() => to = v)),
              ],
      fieldLabel('Amount'), TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: '0.00')),
      if (type != 'Transfer') accountDropdown('Account', account, (v) => setState(() => account = v)),
      fieldLabel('Description'), TextField(controller: title, decoration: const InputDecoration(hintText: 'Merchant or transaction name')),
      fieldLabel('Date'), ListTile(contentPadding: EdgeInsets.zero, title: Text(DateFormat('yyyy-MM-dd').format(date)), trailing: const Icon(Icons.calendar_month), onTap: () async { final d = await showDatePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: date); if (d != null) setState(() => date = d); }),
      fieldLabel('Note'), TextField(controller: note, maxLines: 2, decoration: const InputDecoration(hintText: 'Optional')),
      const SizedBox(height: 22), FilledButton(onPressed: saving ? null : save, child: const Text('Save Transaction')),
    ]);
  }
  Widget accountDropdown(String label, int? selected, ValueChanged<int?> onChanged) => Padding(padding: const EdgeInsets.only(top: 16), child: DropdownButtonFormField<int>(value: selected, decoration: InputDecoration(labelText: label), items: widget.accounts.map((a) => DropdownMenuItem(value: a['id'] as int, child: Text('${a['name']} (${a['currency']})'))).toList(), onChanged: onChanged));
}

class TransactionList extends StatelessWidget {
  final List<Map<String, Object?>> transactions;
  final VoidCallback onRefresh;
  const TransactionList({super.key, required this.transactions, required this.onRefresh});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Transactions'), actions: [IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh))]), body: transactions.isEmpty ? const Center(child: Text('No transactions yet. Tap + to add one.')) : ListView(children: transactions.map((tx) {
    final type = '${tx['type']}'; final amt = (tx['amount'] as num?) ?? 0;
    return Card(color: panel, child: ListTile(leading: Icon(type == 'Income' ? Icons.south_west : type == 'Expense' ? Icons.north_east : Icons.swap_horiz, color: type == 'Income' ? green : type == 'Expense' ? orange : yellow), title: Text('${tx['title'] ?? tx['category']}'), subtitle: Text('${tx['date']} • ${tx['category']}'), trailing: Text('${type == 'Income' ? '+' : type == 'Expense' ? '−' : ''}${money(amt, '${tx['currency']}')}')));
  }).toList());
}

class InsightsPage extends StatelessWidget {
  final List<Map<String, Object?>> transactions;
  final List<Map<String, Object?>> accounts;
  const InsightsPage({super.key, required this.transactions, required this.accounts});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final month = transactions.where((tx) { final d = DateTime.tryParse('${tx['date']}'); return d != null && d.year == now.year && d.month == now.month; }).toList();
    final income = month.where((t) => t['type'] == 'Income').fold<double>(0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));
    final expense = month.where((t) => t['type'] == 'Expense').fold<double>(0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));
    return Scaffold(appBar: AppBar(title: const Text('Insights')), body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('This month', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      metricCard('Income', income, green), metricCard('Expenses', expense, orange), metricCard('Net cash flow', income - expense, yellow),
      const SizedBox(height: 18), const Text('Transaction data is used to calculate these totals. Transfers are excluded.', style: TextStyle(color: Colors.white54)),
      const SizedBox(height: 18), const Text('Recent activity', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ...transactions.take(10).map((tx) => ListTile(title: Text('${tx['title'] ?? tx['category']}'), subtitle: Text('${tx['date']}'), trailing: Text(money((tx['amount'] as num?) ?? 0, '${tx['currency']}')))),
    ]));
  }
  Widget metricCard(String label, double value, Color color) => Card(color: panel, child: ListTile(title: Text(label), trailing: Text(money(value, 'ETB'), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 17))));
}

class SettingsPage extends StatelessWidget {
  final bool amharic;
  final ValueChanged<bool> onLanguage;
  final String status;
  final VoidCallback onSms;
  const SettingsPage({super.key, required this.amharic, required this.onLanguage, required this.status, required this.onSms});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Settings')), body: ListView(children: [
    const ListTile(title: Text('Money Tracker'), subtitle: Text('Your money, organized.')),
    SwitchListTile(value: amharic, onChanged: onLanguage, title: const Text('አማርኛ'), subtitle: const Text('Switch interface language')),
    ListTile(leading: const Icon(Icons.sms_outlined, color: yellow), title: const Text('SMS tracking'), subtitle: Text(status), trailing: const Icon(Icons.chevron_right), onTap: onSms),
    const ListTile(leading: Icon(Icons.lock_outline), title: Text('Privacy'), subtitle: Text('SMS processing is designed to stay on device.')),
    const ListTile(leading: Icon(Icons.info_outline), title: Text('About'), subtitle: Text('Money Tracker')),
  ]));
}
