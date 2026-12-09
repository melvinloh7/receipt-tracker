import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';
import '../services/background.dart';
import '../services/gemini.dart';
import '../services/google_api.dart';
import '../services/google_auth.dart';
import '../services/image_pipeline.dart';
import '../services/ledger_sync.dart';
import '../services/settings_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _Status { waiting, running, passed, failed }

/// One line of the connection test, updated live as it runs.
class _Check {
  _Check(this.name, this.run);
  final String name;
  final Future<String> Function(void Function(String note) note) run;
  _Status status = _Status.waiting;
  String detail = 'Waiting';
  DateTime? started;
  Duration? took;
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsStore();
  final _keyCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _longSideCtrl = TextEditingController();
  final _longReceiptCtrl = TextEditingController();
  final _qualityCtrl = TextEditingController();
  bool _greyscale = true;
  final _peopleCtrl = TextEditingController();
  final _backupCtrl = TextEditingController();
  Map<String, int> _requests = const {};
  int _readDelay = 0;
  bool _busy = false;
  String? _authError;
  List<_Check> _checks = const [];
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _keyCtrl.text = await _settings.geminiKey();
    _modelCtrl.text = await _settings.geminiModel();
    _readDelay = await _settings.readDelay();
    final c = await _settings.compression();
    _longSideCtrl.text = '${c.longSide}';
    _longReceiptCtrl.text = '${c.longReceiptSide}';
    _qualityCtrl.text = '${c.quality}';
    _greyscale = c.greyscale;
    _backupCtrl.text = await _settings.backupGeminiModel();
    _requests = await _settings.requestCounts();
    _peopleCtrl.text = (await _settings.people()).where((p) => p != 'Self').join(', ');
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _longSideCtrl.dispose();
    _longReceiptCtrl.dispose();
    _qualityCtrl.dispose();
    _peopleCtrl.dispose();
    _backupCtrl.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _authError = null;
    });
    try {
      await GoogleAuth.instance.signIn();
    } catch (e) {
      _authError = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signOut() async {
    await GoogleAuth.instance.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    await _settings.save(geminiKey: _keyCtrl.text, geminiModel: _modelCtrl.text);
    await _settings.savePeople(_peopleCtrl.text.split(','));
    await _settings.saveBackupModel(_backupCtrl.text);
    const d = CompressionSettings();
    await _settings.saveCompression(CompressionSettings(
      longSide: int.tryParse(_longSideCtrl.text) ?? d.longSide,
      longReceiptSide: int.tryParse(_longReceiptCtrl.text) ?? d.longReceiptSide,
      quality: (int.tryParse(_qualityCtrl.text) ?? d.quality).clamp(10, 100),
      greyscale: _greyscale,
    ));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
  }

  // Every setState is guarded: checks keep running if you leave this screen.
  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _runOne(_Check c) async {
    c.status = _Status.running;
    c.detail = 'Running';
    c.started = DateTime.now();
    _refresh();
    try {
      final result = await c.run((note) {
        if (mounted) setState(() => c.detail = note);
      });
      c.status = _Status.passed;
      c.detail = result;
    } catch (e) {
      c.status = _Status.failed;
      c.detail = e.toString();
    }
    c.took = DateTime.now().difference(c.started!);
    if (mounted) setState(() {});
  }

  Future<void> _runChecks() async {
    await _save();
    final api = GoogleApi();
    final gemini = GeminiClient(_settings);
    final checks = [
      _Check('Drive: open Receipts folder', (_) async {
        return 'Found "${await api.receiptsFolderName()}"';
      }),
      _Check('Drive: write a test file', (_) async {
        await api.driveWriteCheck();
        return 'Created and removed a test file';
      }),
      _Check('Expenses sheet: read categories', (_) async {
        final cats = await api.readCategories();
        return '${cats.length} categories: ${cats.take(4).join(', ')}…';
      }),
      _Check('AI: reach Gemini', (_) => gemini.describeModel()),
      _Check('AI: Gemini reply', (note) async {
        final reply = await gemini.generateText(
          'Reply with the single word OK.',
          thinkingLevel: 'low',
          onRetry: (attempt, of) => note('Connection dropped, retry $attempt of $of'),
        );
        return 'Replied "$reply"';
      }),
    ];
    _busy = true;
    _checks = checks;
    _refresh();
    // Redraw once a second so running checks show their elapsed time.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    // All checks run at the same time; each line updates as it finishes.
    // Runs as background work, so you can switch apps; a notification tells
    // you the result if you've left the app.
    await Background.ensurePermission();
    try {
      await Background.run<List<_Check>>(
        title: 'Connection test',
        job: (report) async {
          var finished = 0;
          report('0 of ${checks.length} done', done: 0, total: checks.length);
          await Future.wait(checks.map((c) async {
            await _runOne(c);
            finished++;
            report('$finished of ${checks.length} done', done: finished, total: checks.length);
          }));
          return checks;
        },
        summary: (results) {
          final failed = results.where((c) => c.status == _Status.failed).toList();
          if (failed.isEmpty) {
            return ('Connection test passed', 'All ${results.length} checks passed');
          }
          return (
            'Connection test: ${failed.length} failed',
            failed.map((c) => c.name).join(', '),
          );
        },
      );
    } catch (_) {
      // Each check records its own error on screen.
    }
    _ticker?.cancel();
    _requests = await _settings.requestCounts();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _syncNow() async {
    await LedgerSync.run();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ledger is up to date.')),
    );
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final n = await LedgerSync.restore();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0
            ? 'Nothing to restore: everything in the expenses sheet is already on this phone.'
            : 'Restored $n transaction${n == 1 ? '' : 's'} from the expenses sheet.'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not restore: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _numberField(TextEditingController ctrl, String label) => TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      );

  Widget _statusIcon(_Check c) {
    switch (c.status) {
      case _Status.waiting:
        return const Icon(Icons.schedule, color: Colors.grey);
      case _Status.running:
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        );
      case _Status.passed:
        return const Icon(Icons.check_circle, color: Colors.green);
      case _Status.failed:
        return Icon(Icons.error, color: Theme.of(context).colorScheme.error);
    }
  }

  String _timing(_Check c) {
    if (c.took != null) return ' · ${(c.took!.inMilliseconds / 1000).toStringAsFixed(1)}s';
    if (c.started != null) {
      return ' · ${DateTime.now().difference(c.started!).inSeconds}s';
    }
    return '';
  }

  Widget _summary() {
    final done = _checks.where((c) => c.status == _Status.passed || c.status == _Status.failed).length;
    final failed = _checks.where((c) => c.status == _Status.failed).length;
    final total = _checks.length;
    final String text;
    if (_busy) {
      text = '$done of $total done';
    } else if (failed == 0) {
      text = 'All $total checks passed';
    } else {
      text = '$failed of $total checks failed';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        // Extra bottom space so nothing sits under Android's navigation buttons.
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewPadding.bottom + 24,
        ),
        children: [
          Text('Google account', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          StreamBuilder<GoogleSignInAccount?>(
            stream: GoogleAuth.instance.userChanges,
            initialData: GoogleAuth.instance.user,
            builder: (context, snap) {
              final user = snap.data;
              if (user == null) {
                return FilledButton.icon(
                  onPressed: _busy ? null : _signIn,
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in with Google'),
                );
              }
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(user.email),
                trailing: TextButton(onPressed: _signOut, child: const Text('Sign out')),
              );
            },
          ),
          if (_authError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_authError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const Divider(height: 40),
          Text('AI', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _keyCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Gemini API key',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _modelCtrl,
            decoration: const InputDecoration(
              labelText: 'Model',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _requests.isEmpty
                  ? 'Gemini requests since the 4pm reset: none yet'
                  : 'Gemini requests since the 4pm reset: '
                      '${_requests.entries.map((e) => '${e.key} ${e.value}').join(' · ')} '
                      '(free limit about 20 per model per day)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextField(
            controller: _backupCtrl,
            decoration: const InputDecoration(
              labelText: 'Backup models, in order (comma-separated)',
              helperText: 'Tried once each if the main model is busy. Leave empty to turn off.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _readDelay,
            decoration: const InputDecoration(
              labelText: 'Wait before reading a new photo',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final s in const [0, 5, 10, 15, 30])
                DropdownMenuItem(value: s, child: Text(s == 0 ? 'Don\'t wait (read straight away)' : '$s seconds')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              setState(() => _readDelay = v);
              await _settings.saveReadDelay(v);
            },
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'The time you have after snapping to add a message (e.g. "shared with Des") before the photo '
              'is sent to the AI. Anything you type in that time goes in the same request, so it costs nothing '
              'extra; the timer pauses while you type. With no wait, a detail added after the read has '
              'started is applied as a second request. Saved as soon as you pick it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 40),
          Text('Expenses sheet', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Every transaction is copied to the "Receipt Expenses" Google Sheet '
            '(Life Dashboard / Receipts folder) a few seconds after it changes. '
            'Categories are edited there too. That sheet is your backup.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _syncNow,
                icon: const Icon(Icons.sync),
                label: const Text('Sync now'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _restore,
                icon: const Icon(Icons.restore),
                label: const Text('Restore'),
              ),
            ),
          ]),
          const Divider(height: 40),
          Text('People', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Names you share bills with, so the AI spells them the same way every time.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(
            controller: _peopleCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'People (comma-separated)',
              hintText: 'Des, Wife',
              border: OutlineInputBorder(),
            ),
          ),
          const Divider(height: 40),
          Text('Receipt compression', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Applies to receipts scanned from now on.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _numberField(_longSideCtrl, 'Long side (px)')),
            const SizedBox(width: 12),
            Expanded(child: _numberField(_longReceiptCtrl, 'Long receipts (px)')),
          ]),
          const SizedBox(height: 12),
          _numberField(_qualityCtrl, 'JPEG quality (10–100)'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Greyscale'),
            value: _greyscale,
            onChanged: (v) => setState(() => _greyscale = v),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _save, child: const Text('Save settings')),
          const Divider(height: 40),
          FilledButton.icon(
            onPressed: _busy ? null : _runChecks,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Run connection test'),
          ),
          if (_checks.isNotEmpty) _summary(),
          for (final c in _checks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _statusIcon(c),
              title: Text('${c.name}${_timing(c)}'),
              // Selectable, so an error can be copied and pasted to Claude.
              subtitle: SelectableText(c.detail),
            ),
          const SizedBox(height: 32),
          Center(
            child: Text(
              'Receipts · Build ${AppConfig.buildNumber}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
