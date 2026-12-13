import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'sms_bridge.dart';

class Ledger {
  Ledger._();
  static final Ledger instance = Ledger._();
  Database? _db;
  Future<void> open() async {
    if (_db != null) return;
    final root = await getDatabasesPath();
    _db = await openDatabase(join(root, 'money_tracker.db'), version: 1,
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE accounts(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL,
          currency TEXT NOT NULL, balance REAL NOT NULL DEFAULT 0, icon TEXT NOT NULL DEFAULT 'wallet',
          exclude INTEGER NOT NULL DEFAULT 0, note TEXT, created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE transactions(
          id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, amount REAL NOT NULL,
          category TEXT NOT NULL, title TEXT, note TEXT, date TEXT NOT NULL, currency TEXT NOT NULL,
          account_id INTEGER, from_account_id INTEGER, to_account_id INTEGER,
          sms_hash TEXT UNIQUE, needs_review INTEGER NOT NULL DEFAULT 0, source TEXT NOT NULL DEFAULT 'manual')''');
      });
  }
  Database get db => _db!;
  Future<List<Map<String, Object?>>> accounts() => db.query('accounts', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String, Object?>>> transactions() => db.query('transactions', orderBy: 'date DESC, id DESC');
  Future<int> addAccount({required String name, required String kind, required String currency, required double balance, required String icon, required bool exclude, required String note}) async {
    return db.insert('accounts', {'name': name, 'kind': kind, 'currency': currency, 'balance': balance, 'icon': icon, 'exclude': exclude ? 1 : 0, 'note': note, 'created_at': DateTime.now().toIso8601String()});
  }
  Future<void> addTransaction({required String type, required double amount, required String category, required String title, required String note, required DateTime date, required String currency, int? accountId, int? fromAccountId, int? toAccountId, String? smsHash, String source = 'manual', bool needsReview = false}) async {
    await db.transaction((txn) async {
      if (smsHash != null) {
        final existing = await txn.query('transactions', columns: ['id'], where: 'sms_hash = ?', whereArgs: [smsHash], limit: 1);
        if (existing.isNotEmpty) return; // Do not apply a duplicate SMS to balances.
      }
      await txn.insert('transactions', {'type': type, 'amount': amount, 'category': category, 'title': title.isEmpty ? category : title, 'note': note, 'date': date.toIso8601String(), 'currency': currency, 'account_id': accountId, 'from_account_id': fromAccountId, 'to_account_id': toAccountId, 'sms_hash': smsHash, 'needs_review': needsReview ? 1 : 0, 'source': source}, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (type == 'Expense' && accountId != null) await txn.rawUpdate('UPDATE accounts SET balance = balance - ? WHERE id = ?', [amount, accountId]);
      if (type == 'Income' && accountId != null) await txn.rawUpdate('UPDATE accounts SET balance = balance + ? WHERE id = ?', [amount, accountId]);
      if (type == 'Transfer' && fromAccountId != null && toAccountId != null) {
        await txn.rawUpdate('UPDATE accounts SET balance = balance - ? WHERE id = ?', [amount, fromAccountId]);
        await txn.rawUpdate('UPDATE accounts SET balance = balance + ? WHERE id = ?', [amount, toAccountId]);
      }
    });
  }
  Future<void> importSms(Map<String, Object?> sms) async {
    final body = '${sms['body'] ?? ''}';
    final sender = '${sms['sender'] ?? 'SMS'}';
    final date = DateTime.tryParse('${sms['date']}') ?? DateTime.now();
    final hash = '${sms['hash'] ?? '$sender|$date|$body'.hashCode}';
    final parsed = _parse(body);
    if (parsed == null) return;
    final all = await accounts();
    final lowerSender = sender.toLowerCase();
    Map<String, Object?>? account;
    for (final a in all) {
      final name = '${a['name']}'.toLowerCase();
      if (lowerSender.contains(name) || name.contains(lowerSender)) { account = a; break; }
    }
    if (account == null) {
      // Do not invent an account or balance; keep this supported transaction reviewable.
      return;
    }
    final type = parsed['type'] as String;
    await addTransaction(type: type, amount: parsed['amount'] as double, category: parsed['category'] as String, title: sender, note: body, date: date, currency: '${account['currency']}', accountId: account['id'] as int, smsHash: hash, source: 'sms', needsReview: true);
  }
  Map<String, Object?>? _parse(String body) {
    final lower = body.toLowerCase();
    if (!RegExp(r'(birr|etb|amount|paid|received|credited|debited|transfer|withdraw|deposit|balance|ብር|ከፍለ|ተቀበለ)').hasMatch(lower)) return null;
    final matches = RegExp(r'(?<!\d)(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)(?!\d)').allMatches(body).toList();
    if (matches.isEmpty) return null;
    // Prefer an amount explicitly near "ETB"/"Birr"; otherwise first numeric candidate is uncertain.
    double? amount;
    for (final m in matches) {
      final end = m.end;
      final context = body.substring((m.start - 10).clamp(0, body.length).toInt(), (end + 10).clamp(0, body.length).toInt()).toLowerCase();
      if (context.contains('etb') || context.contains('birr') || context.contains('ብር')) {
        amount = double.tryParse(m.group(1)!.replaceAll(',', ''));
        break;
      }
    }
    amount ??= double.tryParse(matches.first.group(1)!.replaceAll(',', ''));
    if (amount == null || amount <= 0) return null;
    final isTransfer = lower.contains('transfer') || lower.contains('transferred');
    final isIncome = RegExp(r'(received|credited|deposit|deposited|ተቀበለ)').hasMatch(lower);
    return {'type': isTransfer ? 'Transfer' : isIncome ? 'Income' : 'Expense', 'amount': amount, 'category': isTransfer ? 'Transfer' : isIncome ? 'Other Income' : 'Needs review'};
  }
}
