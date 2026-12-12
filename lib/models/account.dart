/// A registered user. Stored in the `accounts` table.
/// A brand-new account has no transactions or commitments yet;
/// those live in their own tables and are looked up by accountId.
class Account {
  final int? id;
  final String name;
  final String email;
  final String password;
  final double dailyLimit;
  final bool alertEnabled;

  const Account({
    this.id,
    required this.name,
    required this.email,
    required this.password,
    this.dailyLimit = 50,
    this.alertEnabled = true,
  });

  Account copyWith({
    int? id,
    String? name,
    double? dailyLimit,
    bool? alertEnabled,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email,
      password: password,
      dailyLimit: dailyLimit ?? this.dailyLimit,
      alertEnabled: alertEnabled ?? this.alertEnabled,
    );
  }

  /// Converts this object into a row the database can store.
  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'password': password,
      'daily_limit': dailyLimit,
      'alert_enabled': alertEnabled ? 1 : 0,
    };
  }

  /// Rebuilds an Account from a row read back from the database.
  factory Account.fromMap(Map<String, Object?> map) {
    return Account(
      id: map['id'] as int?,
      name: map['name'] as String,
      email: map['email'] as String,
      password: map['password'] as String,
      dailyLimit: (map['daily_limit'] as num).toDouble(),
      alertEnabled: (map['alert_enabled'] as int) == 1,
    );
  }
}
