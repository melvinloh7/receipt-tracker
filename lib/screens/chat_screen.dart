import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/draft.dart';
import '../services/camera_service.dart';
import '../services/chat_session.dart';
import '../services/settings_store.dart';
import '../ui/theme.dart';
import '../widgets/date_picker.dart';
import '../widgets/duplicate_banner.dart';
import 'receipt_screen.dart';

/// The chat: typed expenses and snapped receipts, each with its card.
/// The camera stays as a strip at the top; pull down to go back to it.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.autofocus = false});
  final bool autofocus;

  /// True while the chat is on screen, so shared photos don't open it twice.
  static bool isOpen = false;

  /// Slides up from the camera.
  static Route<void> route({bool autofocus = false}) => PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => ChatScreen(autofocus: autofocus),
        transitionsBuilder: (_, anim, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .chain(CurveTween(curve: Curves.easeOutCubic))
              .animate(anim),
          child: child,
        ),
      );

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _session = ChatSession.instance;
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  List<String> _categories = SettingsStore.defaultCategories;

  /// The transaction your next message replies to (swipe right or Reply).
  ChatEntry? _replyTo;

  @override
  void initState() {
    super.initState();
    ChatScreen.isOpen = true;
    _session.addListener(_onSession);
    _input.addListener(() => _session.setTyping(_input.text.trim().isNotEmpty));
    SettingsStore().categories().then((c) {
      if (mounted) setState(() => _categories = c);
    });
    _scrollToEnd(jump: true);
  }

  @override
  void dispose() {
    ChatScreen.isOpen = false;
    _session.removeListener(_onSession);
    _session.setTyping(false);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  int _lastCount = 0;
  void _onSession() {
    if (!mounted) return;
    setState(() {});
    final count = _session.entries.fold<int>(0, (n, e) => n + e.msgs.length + (e.draft == null ? 0 : 1) + (e.thinking ? 1 : 0) + 1);
    if (count != _lastCount) {
      _lastCount = count;
      _scrollToEnd();
    }
  }

  void _scrollToEnd({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(end, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    final target = _replyTo;
    _input.clear();
    setState(() => _replyTo = null);
    _session.send(text, replyTo: target);
  }

  void _reply(ChatEntry e) {
    HapticFeedback.selectionClick();
    setState(() => _replyTo = e);
    _focus.requestFocus();
  }

  void _close() {
    _session.setTyping(false);
    _session.flushWaiting();
    final a = _session.openCard;
    if (a != null) _session.saveEdits(a);
    Navigator.of(context).maybePop();
  }

  Future<void> _fromGallery() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    _session.addPhoto(picked.path, fromGallery: true);
  }

  void _openEdit(ChatEntry e) {
    final id = e.id;
    if (id == null) return;
    _session.saveEdits(e).then((_) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(expenseId: id)));
    });
  }

  Future<void> _pickDate(ChatEntry e) async {
    final d = await pickDate(context, e.draft?.date);
    if (d != null) _session.setDate(e, d);
  }

  Future<void> _pickCategory(ChatEntry e) async {
    final c = AppColors.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: c.card,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('Category', style: TextStyle(fontWeight: FontWeight.w600))),
            for (final cat in _categories)
              ListTile(title: Text(cat), onTap: () => Navigator.pop(context, cat)),
          ]),
        ),
      ),
    );
    if (picked != null) _session.setCategory(e, picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _session.setTyping(false);
          _session.flushWaiting();
          final a = _session.openCard;
          if (a != null) _session.saveEdits(a);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light, // over the camera strip
        child: Scaffold(
        backgroundColor: c.bg,
        resizeToAvoidBottomInset: true,
        body: Column(children: [
          _CameraStrip(onClose: _close, onGallery: _fromGallery),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -16),
              child: Container(
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: c.line.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(999)),
                        child: Text('Type what you spent, or snap a receipt. I\'ll fill in the rest.',
                            style: TextStyle(fontSize: 12, color: c.muted)),
                      ),
                    ),
                    ..._timeline(),
                  ],
                ),
              ),
            ),
          ),
          _composer(),
        ]),
      ),
      ),
    );
  }

  /// Everything in the chat in the order it happened: photos, messages,
  /// "Reading" rows and cards. A reply to an older transaction shows at the
  /// bottom with a quote; its card updates where it is.
  List<Widget> _timeline() {
    final items = <(DateTime, int, Widget)>[];
    var seq = 0;
    void add(DateTime t, Widget w) => items.add((t, seq++, w));
    for (final e in _session.entries) {
      if (e.deleted) continue;
      if (!e.quickAdd) {
        add(e.created, _Swipe(onReply: () => _reply(e), child: _PhotoBubble(entry: e, typing: _session.typing, onReadNow: () => _session.readNow(e), onLongPress: (w) =>
            _showMenu(w, text: e.label, time: e.created, alignEnd: true, onReply: () => _reply(e)))));
      }
      for (final m in e.msgs) {
        add(m.time, _Swipe(
          onReply: () => _reply(e),
          child: _MessageBubble(
            msg: m,
            onLongPress: (w) => _showMenu(w, text: m.text, time: m.time, alignEnd: m.fromUser, onReply: () => _reply(e)),
          ),
        ));
      }
      final d = e.draft;
      if (d != null) {
        add(e.cardTime ?? e.created, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Swipe(
            onReply: () => _reply(e),
            child: Opacity(
              opacity: e.thinking ? 0.55 : 1,
              child: _ReceiptCard(
                entry: e,
                draft: d,
                onEdit: () => _openEdit(e),
                onReviewed: () => _session.markReviewed(e),
                onAccept: (f) => _session.acceptGuess(e, f),
                onToday: () => _session.setDate(e, DateTime.now()),
                onPickDate: () => _pickDate(e),
                onPickCategory: () => _pickCategory(e),
                onLongPress: (w) => _showMenu(w,
                    text: _cardText(d),
                    time: e.created,
                    alignEnd: false,
                    onReply: () => _reply(e),
                    onEdit: e.id == null ? null : () => _openEdit(e)),
              ),
            ),
          ),
          if (e.id != null && !e.thinking)
            DuplicateBanner(key: ValueKey('dup-${e.id}-${d.amount}-${d.date}'), expenseId: e.id!),
        ]));
      }
      if (e.thinking) {
        add(DateTime.now(), _StatusRow(
          title: e.draft == null ? 'Reading ${e.quickAdd ? 'your expense' : 'the receipt'}' : 'Updating ${e.label}',
          body: e.draft == null
              ? 'It\'s saved. Keep typing or snapping; swipe right on it to add details.'
              : 'Applying your reply.',
        ));
      }
    }
    items.sort((x, y) {
      final t = x.$1.compareTo(y.$1);
      return t != 0 ? t : x.$2.compareTo(y.$2);
    });
    return [
      for (final i in items) ...[const SizedBox(height: 10), i.$3],
    ];
  }

  String _cardText(ExpenseDraft d) {
    final parts = <String>[
      d.description.isEmpty ? 'Receipt' : d.description,
      if (d.category != null) d.category!,
      if (d.amount != null) '${d.currency == 'SGD' ? 'S\$' : '${d.currency} '}${money(d.amount!)}',
      if (d.who.length > 1 && d.myShare != null) 'my share ${money(d.myShare!)}',
      if (d.date != null) formatShortDate(d.date!),
      if (d.paidBy != null) 'paid by ${d.paidBy}',
    ];
    return parts.join(' · ');
  }

  /// Long-press: the time it was logged, Copy, Select text, and Edit on cards.
  Future<void> _showMenu(Widget preview,
      {required String text, required DateTime time, required bool alignEnd, VoidCallback? onEdit, VoidCallback? onReply}) async {
    HapticFeedback.mediumImpact();
    final c = AppColors.of(context);
    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (context, _, _) {
        Widget item(String label, IconData icon, String value, {bool first = false}) => InkWell(
              onTap: () => Navigator.pop(context, value),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.line))),
                child: Row(children: [
                  Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: c.ink, fontWeight: FontWeight.w500))),
                  Icon(icon, size: 18, color: c.muted),
                ]),
              ),
            );
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: SafeArea(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    IgnorePointer(child: Transform.scale(scale: 1.03, child: preview)),
                    const SizedBox(height: 10),
                    Material(
                      color: c.card,
                      elevation: 8,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        width: 240,
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            color: c.field,
                            child: Text(formatStamp(time), style: TextStyle(fontSize: 12, color: c.muted)),
                          ),
                          if (onReply != null) item('Reply', Icons.reply_rounded, 'reply', first: true),
                          item('Copy message', Icons.copy_rounded, 'copy', first: onReply == null),
                          item('Select text', Icons.text_fields_rounded, 'select'),
                          if (onEdit != null) item('Edit', Icons.edit_outlined, 'edit'),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    );
    if (!mounted) return;
    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
      case 'select':
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            content: SelectableText(text, style: const TextStyle(fontSize: 16)),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
          ),
        );
      case 'edit':
        onEdit?.call();
      case 'reply':
        onReply?.call();
    }
  }

  Widget _composer() {
    final c = AppColors.of(context);
    final bottom = MediaQuery.of(context).viewPadding.bottom;
    String hint = 'e.g. Kopi 2.40, or Grab to airport 32.50 yesterday';
    Widget? context_;
    final reply = _replyTo;
    final open = _session.openCard;
    final reading = _session.readingPhoto;
    if (reply != null && !reply.deleted) {
      hint = 'Add a detail, e.g. "shared with Des"';
      context_ = _contextRow('Replying to ${reply.label}',
          icon: Icons.reply_rounded, action: 'Cancel', onAction: () => setState(() => _replyTo = null));
    } else if (open != null) {
      hint = 'Fix something, e.g. "category is Family"';
      context_ = _contextRow('Fixing ${open.label}', action: 'New expense', onAction: _session.startNew);
    } else if (reading != null && reading.waiting) {
      hint = 'Add a detail, e.g. "shared with Des"';
      context_ = _contextRow('Details without an amount go with this receipt', action: 'Read now',
          onAction: () => _session.readNow(reading));
    } else if (reading != null) {
      hint = 'New expense, or a detail for the receipt';
      context_ = _contextRow('Words without an amount go to the receipt being read', action: null, onAction: null);
    }
    return Container(
      decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
      padding: EdgeInsets.fromLTRB(12, 8, 12, 10 + bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ?context_,
        Row(children: [
          IconButton(
            onPressed: _close,
            tooltip: 'Back to camera',
            style: IconButton.styleFrom(backgroundColor: c.field, fixedSize: const Size(44, 44)),
            icon: Icon(Icons.photo_camera_outlined, color: c.ink),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _focus,
              autofocus: widget.autofocus,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 4,
              style: TextStyle(fontSize: 15, color: c.ink),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: c.muted),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: c.line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: c.line)),
              ),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _send,
            tooltip: 'Send',
            style: IconButton.styleFrom(backgroundColor: AppColors.accent, fixedSize: const Size(44, 44)),
            icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
          ),
        ]),
      ]),
    );
  }

  Widget _contextRow(String label, {required String? action, required VoidCallback? onAction, IconData? icon}) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: SizedBox(
        height: 36,
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: AppColors.accent), const SizedBox(width: 6)],
          Expanded(
            child: Text(label,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: AppColors.accent),
              child: Text(action, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
        ]),
      ),
    );
  }
}

/// The live camera, dimmed, as a strip: pull down (or tap) to go back to it.
class _CameraStrip extends StatelessWidget {
  const _CameraStrip({required this.onClose, required this.onGallery});
  final VoidCallback onClose;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final camera = CameraService.instance;
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) > 150) onClose();
      },
      child: Container(
        height: 128 + top,
        color: const Color(0xFF1A1D22),
        child: Stack(fit: StackFit.expand, children: [
          ValueListenableBuilder<CameraState>(
            valueListenable: camera.state,
            builder: (context, _, _) {
              final c = camera.controller;
              final size = c?.value.previewSize;
              if (c == null || size == null) return const SizedBox.shrink();
              return ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: math.min(size.width, size.height),
                    height: math.max(size.width, size.height),
                    child: CameraPreview(c),
                  ),
                ),
              );
            },
          ),
          const ColoredBox(color: Color(0x730B0D10)),
          Positioned(
            left: 16,
            right: 16,
            top: top + 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _btn(Icons.photo_library_outlined, 'Choose from gallery', onGallery, square: true),
                Semantics(
                  button: true,
                  label: 'Back to camera to snap',
                  child: GestureDetector(
                    onTap: onClose,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.cameraInk, width: 3),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.cameraInk),
                      ),
                    ),
                  ),
                ),
                _btn(Icons.keyboard_arrow_down_rounded, 'Back to camera', onClose),
              ],
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 22,
            child: Text('Pull down for camera',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFC9CDD4), fontSize: 11, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
    );
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap, {bool square = false}) => Material(
        color: const Color(0x800B0D10),
        shape: square
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xCCF4F5F7), width: 1.5))
            : const CircleBorder(),
        child: IconButton(onPressed: onTap, tooltip: label, icon: Icon(icon, color: AppColors.cameraInk, size: 20)),
      );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.msg, required this.onLongPress});
  final ChatMsg msg;
  final void Function(Widget preview) onLongPress;

  Widget _body(BuildContext context) {
    final c = AppColors.of(context);
    if (msg.fromUser) {
      return Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: const BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(4),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (msg.replyTo != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: const Border(left: BorderSide(color: Colors.white, width: 2)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.reply_rounded, size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(msg.replyTo!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          Text(msg.text, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35)),
        ]),
      );
    }
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: msg.isError ? c.reviewBg : c.card,
        border: msg.isError ? Border.all(color: c.reviewLine) : null,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
      ),
      child: Text(msg.text,
          style: TextStyle(color: msg.isError ? c.reviewInk : c.ink, fontSize: 14, height: 1.35)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    return Align(
      alignment: msg.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(onLongPress: () => onLongPress(body), child: body),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.title, required this.body});
  final String title, body;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.86,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
        ),
        child: Row(children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.ink)),
              const SizedBox(height: 2),
              Text(body, style: TextStyle(fontSize: 13, color: c.muted, height: 1.35)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PhotoBubble extends StatelessWidget {
  const _PhotoBubble({required this.entry, required this.onLongPress, required this.onReadNow, required this.typing});
  final ChatEntry entry;
  final VoidCallback onReadNow;
  final bool typing;
  final void Function(Widget preview) onLongPress;

  void _showFull(BuildContext context) {
    final photo = entry.photo;
    if (photo == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(children: [
          Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Image.memory(photo.full))),
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final photo = entry.photo;
    Widget thumb;
    if (entry.photoError != null) {
      thumb = Padding(
        padding: const EdgeInsets.all(8),
        child: Text('Couldn\'t process the photo: ${entry.photoError}',
            style: TextStyle(fontSize: 11, color: c.reviewInk)),
      );
    } else if (photo == null) {
      thumb = const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
    } else {
      thumb = Image.memory(photo.thumb, fit: BoxFit.cover, width: 92, height: 120);
    }
    return Align(
      alignment: Alignment.centerRight,
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        GestureDetector(
          onTap: () => _showFull(context),
          onLongPress: photo == null
              ? null
              : () => onLongPress(Image.memory(photo.thumb, width: 92, height: 120, fit: BoxFit.cover)),
          child: Container(
            width: 92,
            height: 120,
            decoration: BoxDecoration(
              color: c.line,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.card, width: 3),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              thumb,
              if (entry.thinking)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: const Color(0xB80B0D10),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: const Text('Reading…',
                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
        ),
        if (entry.waiting) ...[
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(
              typing
                  ? 'Waiting while you type'
                  : 'Reading in ${entry.countdown ?? 0}s · type a detail to add it',
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
            TextButton(
              onPressed: onReadNow,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: AppColors.accent),
              child: const Text('Read now', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        ],
        if (entry.fromGallery)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('From gallery', style: TextStyle(fontSize: 11, color: c.muted)),
          ),
      ]),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({
    required this.entry,
    required this.draft,
    required this.onEdit,
    required this.onReviewed,
    required this.onAccept,
    required this.onToday,
    required this.onPickDate,
    required this.onPickCategory,
    required this.onLongPress,
  });

  final ChatEntry entry;
  final ExpenseDraft draft;
  final VoidCallback onEdit, onReviewed, onToday, onPickDate, onPickCategory;
  final void Function(String field) onAccept;
  final void Function(Widget preview) onLongPress;

  String _cur(String currency) => currency == 'SGD' ? 'S\$' : '$currency ';

  /// Each person's share, for the chips. The leftover cent goes to Self.
  Map<String, double> _shares() {
    final a = draft.amount;
    if (a == null || draft.who.length < 2) return const {};
    final custom = draft.customSplit;
    if (custom != null) return custom;
    final n = draft.who.length;
    final each = (a / n * 100).floor() / 100;
    final leftover = ((a - each * n) * 100).round() / 100;
    return {for (final p in draft.who) p: p == 'Self' ? each + leftover : each};
  }

  Widget _card(BuildContext context, {required bool forPreview}) {
    final c = AppColors.of(context);
    final d = draft;
    final split = d.who.length > 1;
    final shares = _shares();
    final title = d.description.isEmpty ? 'Receipt' : d.description;
    final subtitle = [
      d.category ?? 'No category',
      split ? 'split ${d.who.length} ways' : (d.who.isEmpty ? 'Self' : d.who.first),
    ].join(' · ');
    final shown = split ? d.myShare : d.amount;
    final guessed = d.inferred.where((f) => f != ExpenseDraft.fieldDate || d.date != null).toList();

    String guessLabel(String f) => switch (f) {
          ExpenseDraft.fieldCategory => '${d.category ?? 'Category'} · AI guessed',
          ExpenseDraft.fieldDate => '${d.date == null ? 'Date' : formatShortDate(d.date!)} · AI guessed',
          ExpenseDraft.fieldAmount => 'Amount · AI guessed',
          ExpenseDraft.fieldDescription => 'Description · AI guessed',
          ExpenseDraft.fieldWho => 'Who · AI guessed',
          _ => '$f · AI guessed',
        };

    Widget warn(IconData icon, String label, String action, VoidCallback onTap, {VoidCallback? onLong}) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            color: c.reviewBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.reviewLine)),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: forPreview ? null : onTap,
              onLongPress: forPreview ? null : onLong,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icon(icon, size: 16, color: c.reviewInk),
                  const SizedBox(width: 8),
                  Expanded(child: Text(label, style: TextStyle(color: c.reviewInk, fontSize: 14, fontWeight: FontWeight.w600))),
                  Text(action, style: TextStyle(color: c.reviewInk, fontSize: 14)),
                ]),
              ),
            ),
          ),
        );

    return Container(
      width: MediaQuery.of(context).size.width * 0.88,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        boxShadow: const [BoxShadow(color: Color(0x0F0E1116), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d.needsReview)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.reviewBg,
                  border: Border.all(color: c.reviewLine),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.flag_outlined, size: 13, color: c.reviewInk),
                  const SizedBox(width: 4),
                  Text('Needs review', style: TextStyle(fontSize: 12, color: c.reviewInk, fontWeight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Read · check the highlighted parts',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
              ),
            ]),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.ink)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 13, color: c.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              shown == null ? '—' : '${_cur(d.currency)}${money(shown)}',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: c.ink, fontFeatures: moneyFeatures),
            ),
            if (split && d.amount != null)
              Text('your share of ${money(d.amount!)}', style: TextStyle(fontSize: 12, color: c.muted)),
          ]),
        ]),
        if (shares.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in shares.entries)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(999)),
                child: Text('${s.key} ${money(s.value)}',
                    style: TextStyle(fontSize: 12, color: c.chipInk, fontWeight: FontWeight.w500)),
              ),
          ]),
        ],
        if (d.paidBy != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.handshake_outlined, size: 16, color: c.chipInk),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Paid by ${d.paidBy} · you owe ${(split ? d.myShare : d.amount) == null ? 'your share' : '${_cur(d.currency)}${money((split ? d.myShare : d.amount)!)}'}',
                style: TextStyle(fontSize: 13, color: c.chipInk, fontWeight: FontWeight.w600),
              ),
            ),
          ]),
        ],
        if (guessed.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in guessed)
              GestureDetector(
                onTap: forPreview ? null : () => onAccept(f),
                child: DottedChip(label: guessLabel(f), color: c.reviewInk, icon: Icons.check_rounded),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Tap a guess if it\'s right, or Edit details to change it.',
                style: TextStyle(fontSize: 12, color: c.muted)),
          ),
        ],
        if (d.missingDate) warn(Icons.calendar_today_outlined, 'Missing date', 'Today?', onToday, onLong: onPickDate),
        if (d.missingDate)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: forPreview ? null : onPickDate,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: c.muted),
              child: const Text('Pick another date'),
            ),
          ),
        if (d.missingCategory) warn(Icons.sell_outlined, 'Missing category', 'Choose', onPickCategory),
        if (d.missingAmount) warn(Icons.attach_money, 'Missing amount', 'Edit', onEdit),
        if (d.missingDate || d.missingCategory || d.missingAmount)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Fill in what\'s missing, then tap Reviewed.', style: TextStyle(fontSize: 12, color: c.muted)),
          ),
        const SizedBox(height: 10),
        if (!d.needsReview)
          Row(children: [
            Icon(Icons.check_rounded, size: 16, color: c.good),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Reviewed · ${d.date == null ? 'no date' : formatDay(d.date!)}',
                style: TextStyle(fontSize: 13, color: c.good, fontWeight: FontWeight.w500),
              ),
            ),
            OutlinedButton.icon(
              onPressed: forPreview ? null : onEdit,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: c.ink,
                side: BorderSide(color: c.line),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ])
        else
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: forPreview || d.missingDate || d.missingCategory || d.missingAmount ? null : onReviewed,
                icon: const Icon(Icons.check_rounded, size: 18),
                style: FilledButton.styleFrom(
                  backgroundColor: c.primaryBtn,
                  foregroundColor: c.primaryBtnInk,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                label: const Text('Reviewed', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: forPreview ? null : onEdit,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.ink,
                  side: BorderSide(color: c.line),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Edit details', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => onLongPress(_card(context, forPreview: true)),
        child: _card(context, forPreview: false),
      ),
    );
  }
}

/// A chip with a dashed outline: a field the AI guessed.
class DottedChip extends StatelessWidget {
  const DottedChip({super.key, required this.label, required this.color, this.icon});
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorder(color),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w500)),
          if (icon != null) ...[const SizedBox(width: 4), Icon(icon, size: 14, color: color)],
        ]),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// Swipe right on anything in the chat to reply to its transaction.
class _Swipe extends StatefulWidget {
  const _Swipe({required this.child, required this.onReply});
  final Widget child;
  final VoidCallback onReply;

  @override
  State<_Swipe> createState() => _SwipeState();
}

class _SwipeState extends State<_Swipe> {
  static const _trigger = 64.0;
  double _dx = 0;
  bool _armed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        final next = (_dx + d.delta.dx).clamp(0.0, 90.0);
        final armed = next >= _trigger;
        if (armed && !_armed) HapticFeedback.selectionClick();
        setState(() {
          _dx = next;
          _armed = armed;
        });
      },
      onHorizontalDragEnd: (_) {
        if (_armed) widget.onReply();
        setState(() {
          _dx = 0;
          _armed = false;
        });
      },
      onHorizontalDragCancel: () => setState(() {
        _dx = 0;
        _armed = false;
      }),
      child: Stack(clipBehavior: Clip.none, children: [
        if (_dx > 8)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: Opacity(
                opacity: (_dx / _trigger).clamp(0.0, 1.0),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: _armed ? AppColors.accent : AppColors.of(context).line,
                  child: Icon(Icons.reply_rounded, size: 18, color: _armed ? Colors.white : AppColors.of(context).muted),
                ),
              ),
            ),
          ),
        Transform.translate(offset: Offset(_dx, 0), child: widget.child),
      ]),
    );
  }
}
