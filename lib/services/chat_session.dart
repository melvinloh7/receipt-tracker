import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/db.dart';
import '../data/draft.dart';
import '../data/expense.dart';
import 'background.dart';
import 'image_pipeline.dart';
import 'receipts.dart';
import 'settings_store.dart';

class ChatMsg {
  ChatMsg(this.text, {this.fromUser = false, this.isError = false}) : time = DateTime.now();
  final String text;
  final bool fromUser;
  final bool isError;
  final DateTime time;
}

/// One receipt in the chat: a photo or a typed expense, its messages and card.
class ChatEntry {
  ChatEntry({this.photoPath, this.fromGallery = false}) : created = DateTime.now();

  final DateTime created;
  final String? photoPath;
  final bool fromGallery;
  Future<CompressedReceipt?>? photoFuture;
  CompressedReceipt? photo;
  Object? photoError;

  /// The saved receipt, once reading has started.
  String? id;
  ExpenseDraft? draft;
  final msgs = <ChatMsg>[];
  bool thinking = false;

  /// When the AI request for this entry was sent; a finished read saved
  /// after this ends [thinking] even if the reply never reaches the chat.
  DateTime? awaitingSince;

  /// Logged and finished with: the next message starts a new expense.
  bool closed = false;
  bool deleted = false;
  bool dirty = false;

  /// Seconds until a new photo starts reading by itself (time to add a note).
  int? countdown;
  Timer? _timer;

  bool get quickAdd => photoPath == null;
  bool get waitingToStart => id == null && !quickAdd;
  DateTime get time => created;
}

/// The chat on the Capture screen. Kept while the app runs, so swiping back to
/// the camera and returning doesn't lose it. Every receipt is already saved in
/// the database; this only holds the conversation around it.
class ChatSession extends ChangeNotifier {
  ChatSession._() {
    Db.instance.changes.addListener(_refreshFromDb);
  }
  static final instance = ChatSession._();

  final _settings = SettingsStore();
  final entries = <ChatEntry>[];
  DateTime _lastActivity = DateTime.now();

  /// How long a new photo waits for a note before it reads by itself.
  static const noteWindow = 6;

  /// The entry your next message goes to, if any.
  ChatEntry? get active {
    for (final e in entries.reversed) {
      if (e.deleted) continue;
      return e.closed ? null : e;
    }
    return null;
  }

  /// A fresh chat after a few hours away.
  void tidyIfStale() {
    final busy = entries.any((e) => e.thinking || e.waitingToStart);
    if (!busy && DateTime.now().difference(_lastActivity) > const Duration(hours: 3)) {
      entries.clear();
      notifyListeners();
    }
  }

  void _touch() => _lastActivity = DateTime.now();

  void _changed() {
    _touch();
    notifyListeners();
  }

  /// A new photo from the camera (cropped to the frame) or the gallery.
  ChatEntry addPhoto(String path, {CropFraction? crop, bool fromGallery = false}) {
    // A card still waiting for a fix stays as it is; the photo is a new receipt.
    final entry = ChatEntry(photoPath: path, fromGallery: fromGallery);
    entry.photoFuture = _compress(entry, path, crop);
    entry.photoFuture!.ignore(); // errors are shown on the entry
    entries.add(entry);
    _startCountdown(entry);
    _changed();
    return entry;
  }

  Future<CompressedReceipt?> _compress(ChatEntry entry, String path, CropFraction? crop) async {
    try {
      final photo = await compressReceipt(path, await _settings.compression(), crop: crop);
      entry.photo = photo;
      notifyListeners();
      return photo;
    } catch (e) {
      entry.photoError = e;
      entry.countdown = null;
      entry._timer?.cancel();
      notifyListeners();
      rethrow;
    }
  }

  void _startCountdown(ChatEntry entry) {
    entry.countdown = noteWindow;
    entry._timer?.cancel();
    entry._timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = (entry.countdown ?? 0) - 1;
      if (left <= 0) {
        t.cancel();
        entry.countdown = null;
        _start(entry, '');
      } else {
        entry.countdown = left;
      }
      notifyListeners();
    });
  }

  /// You started typing: the new photo waits for your note.
  void holdForNote() {
    final a = active;
    if (a == null || a._timer == null) return;
    a._timer?.cancel();
    a._timer = null;
    a.countdown = null;
    notifyListeners();
  }

  /// Read now, without a note.
  void readNow(ChatEntry entry) {
    if (!entry.waitingToStart || entry.thinking) return;
    entry._timer?.cancel();
    entry.countdown = null;
    _start(entry, '');
  }

  /// Leaving the chat: photos still waiting for a note start reading now.
  void flushWaiting() {
    for (final e in entries) {
      if (e.waitingToStart && !e.thinking && e.photoError == null) readNow(e);
    }
  }

  bool get canSend => !(active?.thinking ?? false);

  Future<void> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    final a = active;
    if (a != null && a.thinking) return;
    if (a != null && a.waitingToStart) {
      a._timer?.cancel();
      a.countdown = null;
      a.msgs.add(ChatMsg(text, fromUser: true));
      _changed();
      await _start(a, text);
    } else if (a != null && a.id != null) {
      a.msgs.add(ChatMsg(text, fromUser: true));
      _changed();
      await _correct(a, text);
    } else {
      final entry = ChatEntry();
      entry.msgs.add(ChatMsg(text, fromUser: true));
      entries.add(entry);
      _changed();
      await _start(entry, text);
    }
  }

  Future<void> _start(ChatEntry entry, String note) async {
    if (entry.id != null || entry.thinking) return;
    entry.thinking = true;
    _changed();
    await Background.ensurePermission();
    try {
      final photo = entry.quickAdd ? null : await entry.photoFuture;
      final id = await Receipts.start(photo: photo, note: note);
      entry.id = id;
      entry.awaitingSince = DateTime.now().subtract(const Duration(seconds: 2));
      notifyListeners();
      final result = await Receipts.read(id);
      if (!entry.thinking) return; // already picked up from the saved receipt
      await _handleResult(entry, result, correction: false);
    } catch (e) {
      entry.msgs.add(ChatMsg('Something went wrong: $e', isError: true));
    } finally {
      entry.thinking = false;
      entry.awaitingSince = null;
      _changed();
    }
  }

  Future<void> _correct(ChatEntry entry, String text) async {
    entry.thinking = true;
    _changed();
    try {
      await saveEdits(entry);
      entry.awaitingSince = DateTime.now();
      final result = await Receipts.read(entry.id!, correction: text);
      if (!entry.thinking) return;
      await _handleResult(entry, result, correction: true);
    } catch (e) {
      entry.msgs.add(ChatMsg('Something went wrong: $e', isError: true));
    } finally {
      entry.thinking = false;
      entry.awaitingSince = null;
      _changed();
    }
  }

  Future<void> _handleResult(ChatEntry entry, ExpenseDraft? result, {required bool correction}) async {
    if (result == null) {
      final e = await Db.instance.get(entry.id!);
      entry.msgs.add(ChatMsg(
        'I couldn\'t read it: ${e?.aiError ?? 'unknown error'}\n'
        'It\'s saved under To review in Spending. Tap Edit to fill it in, or send a message to retry.',
        isError: true,
      ));
      entry.draft ??= e == null ? ExpenseDraft() : ExpenseDraft.fromExpense(e);
      return;
    }
    entry.draft = result;
    entry.dirty = false;
    final note = result.notesForUser;
    if (correction) {
      entry.msgs.add(ChatMsg('Updated and saved.'));
    } else if (note != null && note.trim().isNotEmpty) {
      entry.msgs.add(ChatMsg(note.trim()));
    }
    // Complete cards are logged; ones with gaps stay open for a fix.
    if (!result.needsReview) entry.closed = true;
  }

  /// Writes card changes to the saved receipt.
  Future<void> saveEdits(ChatEntry entry) async {
    final id = entry.id, draft = entry.draft;
    if (id == null || draft == null || !entry.dirty) return;
    final e = await Db.instance.get(id);
    if (e == null) return;
    await Receipts.saveEdits(e, draft);
    entry.dirty = false;
  }

  /// "Log it": keep it as it is (still under To review if something's missing).
  Future<void> logIt(ChatEntry entry) async {
    await saveEdits(entry);
    entry.closed = true;
    _changed();
  }

  /// Start a new expense instead of correcting the open card.
  void startNew() {
    final a = active;
    if (a == null || a.thinking) return;
    if (a.waitingToStart) {
      readNow(a);
    }
    a.closed = true;
    _changed();
  }

  Future<void> setDate(ChatEntry entry, DateTime date) async {
    final d = entry.draft;
    if (d == null) return;
    d.date = DateTime(date.year, date.month, date.day);
    d.inferred.remove(ExpenseDraft.fieldDate);
    entry.dirty = true;
    await saveEdits(entry);
    if (!d.needsReview) entry.closed = true;
    _changed();
  }

  Future<void> setCategory(ChatEntry entry, String category) async {
    final d = entry.draft;
    if (d == null) return;
    d.category = category;
    d.inferred.remove(ExpenseDraft.fieldCategory);
    entry.dirty = true;
    await saveEdits(entry);
    if (!d.needsReview) entry.closed = true;
    _changed();
  }

  /// Picks up edits made elsewhere (the Edit screen) and deletions.
  Future<void> _refreshFromDb() async {
    var changed = false;
    for (final entry in entries) {
      final id = entry.id;
      if (id == null || entry.deleted) continue;
      if (entry.thinking) {
        // Safety net: the read finished and was saved, but its reply hasn't
        // reached the chat. Show what was saved instead of spinning.
        final since = entry.awaitingSince;
        if (since == null) continue;
        final e = await Db.instance.get(id);
        if (e == null || e.aiState == AiState.reading || !e.updatedAt.isAfter(since)) continue;
        entry.thinking = false;
        entry.awaitingSince = null;
        if (e.aiState == AiState.failed) {
          entry.msgs.add(ChatMsg(
            'I couldn\'t read it: ${e.aiError ?? 'unknown error'}\n'
            'It\'s saved under To review in Spending. Tap Edit to fill it in, or send a message to retry.',
            isError: true,
          ));
        }
        entry.draft = ExpenseDraft.fromExpense(e);
        entry.dirty = false;
        if (!entry.draft!.needsReview) entry.closed = true;
        changed = true;
        continue;
      }
      final e = await Db.instance.get(id);
      if (e == null) {
        entry.deleted = true;
        changed = true;
      } else if (e.aiState != AiState.reading && !entry.dirty) {
        entry.draft = ExpenseDraft.fromExpense(e);
        if (e.status == 'Reviewed') entry.closed = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }
}
