import 'package:flutter/material.dart';

import 'screens/shell.dart';
import 'services/background.dart';
import 'services/google_auth.dart';
import 'services/ledger_sync.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await GoogleAuth.instance.init();
  } catch (_) {
    // Sign-in setup problems are shown in Settings; the app still opens.
  }
  try {
    await Background.init();
  } catch (_) {
    // Notifications are optional; work still runs while the app is open.
  }
  LedgerSync.start(); // copies changes to the Receipt Expenses sheet
  runApp(const ReceiptTrackerApp());
}

class ReceiptTrackerApp extends StatelessWidget {
  const ReceiptTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Receipts',
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const AppShell(),
    );
  }
}
