import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/account.dart';
import '../models/commitment.dart';
import '../models/transaction.dart' as model;

/// The ONE class in the whole app that knows SQL. Every screen that needs
/// data calls a method here instead of writing its own query, as required
/// by the brief ("No SQL anywhere else in your application").
///
/// Schema (2 tables, one referencing the other):
///   accounts        (id, name, email, password, daily_limit, alert_enabled)
///   transactions    (id, account_id -> accounts.id, title, category,
///                     amount, date, is_expense, note, commitment_id)
///   commitments     (id, account_id -> accounts.id, name, type, amount,
///                     start, months)
/// transactions.account_id and commitments.account_id are foreign keys to
/// accounts.id, and transactions.commitment_id is a foreign key to
/// commitments.id for entries generated from a monthly commitment.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'student_budget_tracker.db');
    return openDatabase(
      path,
      version: 1,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE accounts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            email TEXT NOT NULL UNIQUE,
            password TEXT NOT NULL,
            daily_limit REAL NOT NULL DEFAULT 50,
            alert_enabled INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE commitments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            account_id INTEGER NOT NULL,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            amount REAL NOT NULL,
            start TEXT NOT NULL,
            months INTEGER,
            FOREIGN KEY (account_id) REFERENCES accounts (id)
              ON DELETE CASCADE
          )
        ''');
        await db.execute('''
          CREATE TABLE transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            account_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            category TEXT NOT NULL,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            is_expense INTEGER NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            commitment_id INTEGER,
            FOREIGN KEY (account_id) REFERENCES accounts (id)
              ON DELETE CASCADE,
            FOREIGN KEY (commitment_id) REFERENCES commitments (id)
              ON DELETE CASCADE
          )
        ''');
      },
    );
  }

  // ===================== Accounts =====================

  Future<Account?> getAccountByEmail(String email) async {
    final db = await database;
    final rows = await db.query(
      'accounts',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Account.fromMap(rows.first);
  }

  /// Returns the new account's id.
  Future<int> insertAccount(Account account) async {
    final db = await database;
    final map = account.toMap()
      ..['id'] = null
      ..['email'] = account.email.trim().toLowerCase();
    return db.insert('accounts', map);
  }

  Future<void> updateAccountSettings(Account account) async {
    final db = await database;
    await db.update(
      'accounts',
      {
        'daily_limit': account.dailyLimit,
        'alert_enabled': account.alertEnabled ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [account.id],
    );
  }

  // ===================== Transactions =====================

  Future<List<model.Transaction>> getTransactions(int accountId) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(model.Transaction.fromMap).toList();
  }

  /// Returns the new transaction's id.
  Future<int> insertTransaction(model.Transaction t) async {
    final db = await database;
    return db.insert('transactions', t.toMap()..['id'] = null);
  }

  Future<void> updateTransaction(model.Transaction t) async {
    final db = await database;
    await db.update(
      'transactions',
      t.toMap(),
      where: 'id = ?',
      whereArgs: [t.id],
    );
  }

  Future<void> deleteTransaction(int id) async {
    final db = await database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  /// Whether this commitment already has a generated transaction for the
  /// given year/month (so the monthly sync never inserts a duplicate).
  Future<bool> hasCommitmentEntry(
      int commitmentId, int year, int month) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: 'commitment_id = ? AND date LIKE ?',
      whereArgs: [commitmentId, '${_pad(year, 4)}-${_pad(month, 2)}-%'],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // ===================== Commitments =====================

  Future<List<Commitment>> getCommitments(int accountId) async {
    final db = await database;
    final rows = await db.query(
      'commitments',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'id DESC',
    );
    return rows.map(Commitment.fromMap).toList();
  }

  Future<int> insertCommitment(Commitment c) async {
    final db = await database;
    return db.insert('commitments', c.toMap()..['id'] = null);
  }

  Future<void> updateCommitment(Commitment c) async {
    final db = await database;
    await db.update(
      'commitments',
      c.toMap(),
      where: 'id = ?',
      whereArgs: [c.id],
    );
  }

  /// Deleting a commitment also removes the transaction rows that were
  /// generated from it (ON DELETE CASCADE handles this at the database
  /// level too; the explicit delete here keeps it correct even if a
  /// platform's SQLite build has foreign keys off by default).
  Future<void> deleteCommitment(int id) async {
    final db = await database;
    await db.delete('transactions', where: 'commitment_id = ?', whereArgs: [id]);
    await db.delete('commitments', where: 'id = ?', whereArgs: [id]);
  }

  String _pad(int n, int width) => n.toString().padLeft(width, '0');
}
