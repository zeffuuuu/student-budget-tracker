import 'package:flutter/foundation.dart';
import '../models/account.dart';
import '../models/commitment.dart';
import '../models/transaction.dart';
import 'database_helper.dart';

/// Returned when an expense would push the day's spending over the limit.
class ImpulseWarning {
  final double amount;
  final double dayTotal;
  final double limit;
  const ImpulseWarning(
      {required this.amount, required this.dayTotal, required this.limit});

  bool get singleOver => amount > limit;
}

/// Thrown by register()/login() with a message meant for the user.
class AuthException implements Exception {
  final String message;
  AuthException(this.message);
}

/// App-wide state. Every write goes through DatabaseHelper, so data
/// survives closing and reopening the app. Reads are cached in memory
/// after the initial load (in AppLoadingGate) so the rest of the app can
/// keep using simple synchronous getters with ListenableBuilder, exactly
/// like Practical 1 - only now backed by a real SQLite database instead
/// of a value that lived only in RAM.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  final _db = DatabaseHelper.instance;

  Account? _account;
  List<Transaction> _transactions = [];
  List<Commitment> _commitments = [];

  bool get isLoggedIn => _account != null;
  String get userName => _account?.name ?? '';
  String get userEmail => _account?.email ?? '';
  int get accountId => _account!.id!;

  // ---- accounts (async: these hit the database) ----

  /// Creates the account row. Throws AuthException if the email is taken.
  Future<void> register(
      {required String name,
      required String email,
      required String password}) async {
    final existing = await _db.getAccountByEmail(email);
    if (existing != null) {
      throw AuthException('An account with this email already exists');
    }
    final account = Account(name: name.trim(), email: email.trim(), password: password);
    final id = await _db.insertAccount(account);
    _account = account.copyWith(id: id);
    _transactions = [];
    _commitments = [];
  }

  /// Looks the account up and loads its transactions and commitments.
  /// Throws AuthException on a bad email/password.
  Future<void> login(String email, String password) async {
    final account = await _db.getAccountByEmail(email);
    if (account == null) {
      throw AuthException('No account found for this email. Please register first.');
    }
    if (account.password != password) {
      throw AuthException('Incorrect password');
    }
    _account = account;
  }

  /// Reads this account's transactions and commitments back from the
  /// database. Called from AppLoadingGate via a FutureBuilder, right after
  /// login/register, so the loading/error/empty/data states are all driven
  /// by a real query against the database rather than memory that was
  /// never written to disk.
  Future<void> loadAccountData() async {
    await _syncCommitmentTransactions();
    await _reload();
  }

  void logout() {
    _account = null;
    _transactions = [];
    _commitments = [];
    notifyListeners();
  }

  /// Re-reads this account's transactions and commitments from the
  /// database into memory, then notifies listeners.
  Future<void> _reload() async {
    final id = _account!.id!;
    _transactions = await _db.getTransactions(id);
    _commitments = await _db.getCommitments(id);
    notifyListeners();
  }

  /// For every active commitment, makes sure this month (and any earlier
  /// month back to its start that was missed) has a real transaction row.
  /// Called once at login so rent/bills "just appear" without the user
  /// keying them in, while still being ordinary stored rows.
  Future<void> _syncCommitmentTransactions() async {
    final accountId = _account!.id!;
    final commitments = await _db.getCommitments(accountId);
    final now = DateTime.now();
    for (final c in commitments) {
      var y = c.start.year;
      var m = c.start.month;
      while (y < now.year || (y == now.year && m <= now.month)) {
        if (c.isActiveIn(y, m)) {
          final already = await _db.hasCommitmentEntry(c.id!, y, m);
          if (!already) {
            await _db.insertTransaction(Transaction(
              accountId: accountId,
              title: c.name,
              category: c.type,
              amount: c.amount,
              date: DateTime(y, m, 1),
              isExpense: true,
              note: 'Monthly commitment',
              commitmentId: c.id,
            ));
          }
        }
        m++;
        if (m > 12) {
          m = 1;
          y++;
        }
      }
    }
  }

  // ---- impulse alert settings ----
  double get dailyLimit => _account?.dailyLimit ?? 50;
  bool get alertEnabled => _account?.alertEnabled ?? true;

  Future<void> setDailyLimit(double v) async {
    _account = _account!.copyWith(dailyLimit: v);
    notifyListeners();
    await _db.updateAccountSettings(_account!);
  }

  Future<void> setAlertEnabled(bool v) async {
    _account = _account!.copyWith(alertEnabled: v);
    notifyListeners();
    await _db.updateAccountSettings(_account!);
  }

  // ---- transactions ----
  List<Transaction> get transactions => List<Transaction>.of(_transactions);

  double get totalIncome =>
      _transactions.where((t) => !t.isExpense).fold(0.0, (s, t) => s + t.amount);

  double get totalExpense =>
      _transactions.where((t) => t.isExpense).fold(0.0, (s, t) => s + t.amount);

  double get balance => totalIncome - totalExpense;

  bool _isThisMonth(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  double get monthExpense => _transactions
      .where((t) => t.isExpense && _isThisMonth(t.date))
      .fold(0.0, (s, t) => s + t.amount);

  Map<String, double> get monthExpenseByCategory {
    final map = <String, double>{};
    for (final t in _transactions) {
      if (t.isExpense && _isThisMonth(t.date)) {
        map[t.category] = (map[t.category] ?? 0) + t.amount;
      }
    }
    return map;
  }

  Future<void> add(Transaction t) async {
    final id = await _db.insertTransaction(t);
    _transactions = [t.copyWith(id: id), ..._transactions];
    notifyListeners();
  }

  Future<void> update(Transaction t) async {
    await _db.updateTransaction(t);
    final i = _transactions.indexWhere((x) => x.id == t.id);
    if (i != -1) {
      _transactions = List.of(_transactions)..[i] = t;
      notifyListeners();
    }
  }

  Future<void> delete(int id) async {
    await _db.deleteTransaction(id);
    _transactions = _transactions.where((t) => t.id != id).toList();
    notifyListeners();
  }

  // ---- impulsive purchase alert (only counts what the user keyed in) ----
  double expenseOnDay(DateTime day, {int? excludeId}) => _transactions
      .where((t) =>
          t.isExpense &&
          t.commitmentId == null &&
          t.id != excludeId &&
          _sameDay(t.date, day))
      .fold(0.0, (s, t) => s + t.amount);

  double get todayExpense => expenseOnDay(DateTime.now());

  bool get overDailyLimitToday =>
      alertEnabled && dailyLimit > 0 && todayExpense > dailyLimit;

  ImpulseWarning? checkImpulse(
      {required double amount, required DateTime date, int? excludeId}) {
    if (!alertEnabled || dailyLimit <= 0) return null;
    final total = expenseOnDay(date, excludeId: excludeId) + amount;
    if (total > dailyLimit) {
      return ImpulseWarning(amount: amount, dayTotal: total, limit: dailyLimit);
    }
    return null;
  }

  // ---- monthly commitments ----
  List<Commitment> get commitments => List<Commitment>.of(_commitments);

  List<Commitment> get activeCommitments {
    final n = DateTime.now();
    return _commitments.where((c) => c.isActiveIn(n.year, n.month)).toList();
  }

  double get monthCommitments =>
      activeCommitments.fold(0.0, (s, c) => s + c.amount);

  Future<void> addCommitment(Commitment c) async {
    final id = await _db.insertCommitment(c);
    _commitments = [c.copyWith(id: id), ..._commitments];
    // A commitment active this month should show up as spending straight
    // away, so run the sync and reload transactions.
    await _syncCommitmentTransactions();
    _transactions = await _db.getTransactions(_account!.id!);
    notifyListeners();
  }

  Future<void> updateCommitment(Commitment c) async {
    await _db.updateCommitment(c);
    final i = _commitments.indexWhere((x) => x.id == c.id);
    if (i != -1) {
      _commitments = List.of(_commitments)..[i] = c;
    }
    await _syncCommitmentTransactions();
    _transactions = await _db.getTransactions(_account!.id!);
    notifyListeners();
  }

  Future<void> deleteCommitment(int id) async {
    await _db.deleteCommitment(id);
    _commitments = _commitments.where((c) => c.id != id).toList();
    _transactions = _transactions.where((t) => t.commitmentId != id).toList();
    notifyListeners();
  }
}
