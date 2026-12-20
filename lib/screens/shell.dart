import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../services/camera_service.dart';
import '../services/chat_session.dart';
import '../services/google_api.dart';
import '../services/ledger_sync.dart';
import '../services/receipts.dart';
import '../services/settings_store.dart';
import '../ui/theme.dart';
import 'capture_screen.dart';
import 'chat_screen.dart';
import 'spending_screen.dart';

/// Two tabs: Capture (the camera, home) and Spending.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _foreground = true;
  StreamSubscription<List<SharedMediaFile>>? _shares;
  final _handled = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // "Share with Receipts" from another app (e.g. a screenshot): while open,
    // and when the share is what started the app.
    _shares = ReceiveSharingIntent.instance.getMediaStream().listen(_onShared, onError: (_) {});
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      _onShared(files);
      ReceiveSharingIntent.instance.reset();
    }).catchError((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _catchUp();
      _refreshCategories();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shares?.cancel();
    super.dispose();
  }

  /// Finishes anything left over: AI reads cut off or failed for lack of
  /// signal, uploads, and the sheet copy. Runs on start and on coming back.
  void _catchUp() {
    Receipts.resumeReading();
    Receipts.retryFailedReads();
    Receipts.uploadPending();
    LedgerSync.run();
  }

  /// Keeps the app's copy of your categories in step with the expenses sheet.
  Future<void> _refreshCategories() async {
    try {
      final cats = await GoogleApi().readCategories();
      await SettingsStore().saveCategories(cats);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _catchUp();
      ChatSession.instance.tidyIfStale();
      setState(() => _foreground = true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_foreground) {
        setState(() => _foreground = false);
        CameraService.instance.stop();
      }
    }
  }

  /// Shared images go into the chat like gallery picks (no frame crop) and
  /// start reading.
  void _onShared(List<SharedMediaFile> files) {
    // The same share can arrive twice on a cold start (stream and initial).
    final images = files
        .where((f) => f.type == SharedMediaType.image && f.path.isNotEmpty && _handled.add(f.path))
        .toList();
    if (images.isEmpty || !mounted) return;
    for (final f in images) {
      ChatSession.instance.addPhoto(f.path, fromGallery: true);
    }
    _go(0);
    if (!ChatScreen.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !ChatScreen.isOpen) Navigator.of(context).push(ChatScreen.route());
      });
    }
  }

  void _go(int tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (tab != 0) CameraService.instance.stop();
  }

  @override
  Widget build(BuildContext context) {
    final onCamera = _tab == 0;
    final darkTheme = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: onCamera || darkTheme ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: onCamera ? AppColors.cameraBg : AppColors.of(context).bg,
      body: IndexedStack(
        index: _tab,
        children: [
          CaptureScreen(active: onCamera && _foreground, onOpenSpending: () => _go(1)),
          const SpendingScreen(),
        ],
      ),
      bottomNavigationBar: _TabBar(tab: _tab, onTap: _go, dark: onCamera),
    ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.onTap, required this.dark});
  final int tab;
  final ValueChanged<int> onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bg = dark ? AppColors.cameraPanel : c.card;
    final on = dark ? AppColors.cameraInk : AppColors.accent;
    final off = dark ? AppColors.cameraMuted : c.muted;
    final line = dark ? AppColors.cameraButton : c.line;
    Widget item(int i, IconData icon, String label) {
      final selected = tab == i;
      return Expanded(
        child: InkWell(
          onTap: () => onTap(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: selected ? on : off, size: 24),
              const SizedBox(height: 3),
              Text(label,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? on : off,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  )),
            ]),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(color: bg, border: Border(top: BorderSide(color: line))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Row(children: [
            item(0, Icons.document_scanner_outlined, 'Capture'),
            item(1, Icons.bar_chart_rounded, 'Spending'),
          ]),
        ),
      ),
    );
  }
}
