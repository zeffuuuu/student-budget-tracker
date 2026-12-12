import '../utils/format.dart';

/// A fixed monthly payment (rent, utilities, bills, PayLater...).
/// Stored in the `commitments` table, with accountId pointing back at the
/// account it belongs to. [months] = how many months it lasts (the user
/// types months or years; years are converted to months before saving).
/// null = forever.
class Commitment {
  final int? id;
  final int accountId;
  final String name;
  final String type;
  final double amount;
  final DateTime start; // first month it applies (day is ignored)
  final int? months;

  const Commitment({
    this.id,
    required this.accountId,
    required this.name,
    required this.type,
    required this.amount,
    required this.start,
    required this.months,
  });

  Commitment copyWith({int? id}) => Commitment(
        id: id ?? this.id,
        accountId: accountId,
        name: name,
        type: type,
        amount: amount,
        start: start,
        months: months,
      );

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'account_id': accountId,
      'name': name,
      'type': type,
      'amount': amount,
      'start': start.toIso8601String(),
      'months': months,
    };
  }

  factory Commitment.fromMap(Map<String, Object?> map) {
    return Commitment(
      id: map['id'] as int?,
      accountId: map['account_id'] as int,
      name: map['name'] as String,
      type: map['type'] as String,
      amount: (map['amount'] as num).toDouble(),
      start: DateTime.parse(map['start'] as String),
      months: map['months'] as int?,
    );
  }

  int _index(int year, int month) =>
      (year - start.year) * 12 + (month - start.month);

  bool isActiveIn(int year, int month) {
    final i = _index(year, month);
    if (i < 0) return false;
    return months == null || i < months!;
  }

  DateTime? get endMonth =>
      months == null ? null : DateTime(start.year, start.month + months! - 1);

  String get durationLabel {
    if (months == null) return 'Forever';
    final m = months!;
    if (m % 12 == 0) {
      final y = m ~/ 12;
      return y == 1 ? '1 year' : '$y years';
    }
    return m == 1 ? '1 month' : '$m months';
  }

  String statusLabel(int year, int month) {
    final i = _index(year, month);
    if (i < 0) return 'Starts ${formatMonthYear(start)}';
    if (months == null) return 'Ongoing';
    if (i >= months!) return 'Ended ${formatMonthYear(endMonth!)}';
    return 'Ends ${formatMonthYear(endMonth!)}';
  }
}
