/// An income or expense entry. Stored in the `transactions` table,
/// with accountId pointing back at the account it belongs to.
class Transaction {
  final int? id;
  final int accountId;
  final String title;
  final String category;
  final double amount;
  final DateTime date;
  final bool isExpense;
  final String note;

  /// Set when this entry was generated automatically from a monthly
  /// commitment. These rows ARE still stored (so history never changes
  /// after a commitment is edited or deleted), unlike in-memory-only
  /// projections.
  final int? commitmentId;

  const Transaction({
    this.id,
    required this.accountId,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
    required this.isExpense,
    this.note = '',
    this.commitmentId,
  });

  Transaction copyWith({int? id}) => Transaction(
        id: id ?? this.id,
        accountId: accountId,
        title: title,
        category: category,
        amount: amount,
        date: date,
        isExpense: isExpense,
        note: note,
        commitmentId: commitmentId,
      );

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'account_id': accountId,
      'title': title,
      'category': category,
      'amount': amount,
      'date': date.toIso8601String(),
      'is_expense': isExpense ? 1 : 0,
      'note': note,
      'commitment_id': commitmentId,
    };
  }

  factory Transaction.fromMap(Map<String, Object?> map) {
    return Transaction(
      id: map['id'] as int?,
      accountId: map['account_id'] as int,
      title: map['title'] as String,
      category: map['category'] as String,
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.parse(map['date'] as String),
      isExpense: (map['is_expense'] as int) == 1,
      note: map['note'] as String? ?? '',
      commitmentId: map['commitment_id'] as int?,
    );
  }
}
