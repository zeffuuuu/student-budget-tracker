import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../theme.dart';
import 'main_shell.dart';

/// Shown right after login/register. Loads this account's transactions and
/// commitments from the SQLite database with a FutureBuilder, and handles
/// all four states the brief asks for:
///   loading - a spinner while the query runs
///   error   - a message with a Retry button if the database read fails
///   empty   - a brand-new account has nothing yet, so MainShell's own
///             Dashboard shows its "Get started" checklist instead of a
///             transaction list
///   data    - the normal Dashboard, once rows come back from the database
class AppLoadingGate extends StatefulWidget {
  const AppLoadingGate({super.key});

  @override
  State<AppLoadingGate> createState() => _AppLoadingGateState();
}

class _AppLoadingGateState extends State<AppLoadingGate> {
  late Future<void> _future;

  @override
  void initState() {
    super.initState();
    _future = AppState.instance.loadAccountData();
  }

  void _retry() {
    setState(() => _future = AppState.instance.loadAccountData());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        // ---- loading state ----
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  SizedBox(height: 16),
                  Text('Loading your data...', style: TextStyle(color: AppColors.textMuted)),
                ],
              ),
            ),
          );
        }
        // ---- error state ----
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: AppColors.expense),
                    const SizedBox(height: 12),
                    const Text('Could not load your data from the database.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text('${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: _retry, child: const Text('Retry')),
                  ],
                ),
              ),
            ),
          );
        }
        // ---- empty and data states are both valid outcomes of the same
        // successful read; MainShell's Dashboard distinguishes them itself
        // (an empty account sees a "Get started" checklist instead of a
        // transaction list and charts). ----
        return const MainShell();
      },
    );
  }
}
