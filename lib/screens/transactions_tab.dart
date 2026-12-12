import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/database_helper.dart';
import '../models/transaction.dart';
import '../theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/transaction_tile.dart';
import 'open_transaction.dart';

/// The main feature screen: a scrolling list of every transaction. The list
/// is loaded straight from the database with a FutureBuilder, which covers
/// all four required states:
///   loading - CircularProgressIndicator while the SELECT runs
///   error   - an error card if the query throws
///   empty   - the EmptyState widget if the account has no rows yet
///   data    - the real ListView.builder of transaction tiles
/// Add/edit/delete go through AppState (so the Dashboard and Statistics
/// tabs update too), and each one re-runs the query by replacing _future.
class TransactionsTab extends StatefulWidget {
  const TransactionsTab({super.key});

  @override
  State<TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends State<TransactionsTab> {
  int _filter = 0; // 0 = all, 1 = income, 2 = expense
  static const _labels = ['All', 'Income', 'Expense'];
  late Future<List<Transaction>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  /// Queries the database directly (not just AppState's in-memory cache),
  /// so this screen genuinely demonstrates loading the list with a
  /// FutureBuilder rather than reading a value already sitting in memory.
  Future<List<Transaction>> _load() {
    return DatabaseHelper.instance.getTransactions(AppState.instance.accountId);
  }

  void _refresh() => setState(() => _future = _load());

  Future<void> _delete(Transaction t) async {
    await AppState.instance.delete(t.id!);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: List.generate(
              _labels.length,
              (i) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(_labels[i]),
                  selected: _filter == i,
                  selectedColor: AppColors.primarySoft,
                  onSelected: (_) => setState(() => _filter = i),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Transaction>>(
            future: _future,
            builder: (context, snapshot) {
              // ---- loading state ----
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: AppColors.primary));
              }
              // ---- error state ----
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: AppColors.expense),
                        const SizedBox(height: 12),
                        const Text('Could not load your transactions.'),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _refresh, child: const Text('Retry')),
                      ],
                    ),
                  ),
                );
              }
              final all = snapshot.data ?? [];
              final items = all
                  .where((t) =>
                      _filter == 0 ||
                      (_filter == 1 && !t.isExpense) ||
                      (_filter == 2 && t.isExpense))
                  .toList();
              // ---- empty state ----
              if (items.isEmpty) {
                return const Center(
                  child: EmptyState(
                      icon: Icons.inbox,
                      message: 'Nothing here yet.\nTap Add to record a transaction.'),
                );
              }
              // ---- data state ----
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final t = items[i];
                  // Automatic commitment entries cannot be swiped away;
                  // they are changed from the commitment itself.
                  return Dismissible(
                    key: ValueKey(t.id),
                    direction: t.commitmentId == null
                        ? DismissDirection.endToStart
                        : DismissDirection.none,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: AppColors.expense,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    onDismissed: (_) {
                      _delete(t);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text('Deleted "${t.title}"')));
                    },
                    child: TransactionTile(
                      transaction: t,
                      onTap: () async {
                        await openTransaction(context, t);
                        _refresh();
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
