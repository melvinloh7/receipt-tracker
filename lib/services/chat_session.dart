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
  ChatMsg(this.entry, this.text, {this.fromUser = false, this.isError = false, this.replyTo})
      : time = DateTime.now();
  final ChatEntry entry;
  final String text;
  final bool fromUser;
  final bool isError;

  /// Label of the transaction this message replies to, shown as a quote.
  final String? replyTo;
  final DateTime time;
}

/// One transaction in the chat: a photo or a typed expense, its messages and card.
class ChatEntry {
  ChatEntry({this.photoPath, this.fromGallery = false}) : created = DateTime.now();

  final DateTime created;
  final String? photoPath;
  final bool fromGallery;
  Future<CompressedReceipt?>? photoFuture;
  CompressedReceipt? photo;
  Object? photoError;

  /// The saved receipt, once it's been saved.
  String? id;
  ExpenseDraft? draft;

  /// When the card first appeared (its place in the chat).
  DateTime? cardTime;
  final msgs = <ChatMsg>[];
  bool thinking = false;

  /// When the current read started; places the "Reading" row in the chat.
  DateTime? thinkingSince;

  /// When the AI request was sent; a finished read saved after this ends
  /// [thinking] even if the reply never reaches the chat.
  DateTime? awaitingSince;

  /// Replies sent while the AI was already reading; applied once it's done.
  final pendingReplies = <String>[];

  /// Logged and finished with: plain messages start a new expense.
  /// Bumped for each AI request, so a late reply to an older one is ignored.
  int gen = 0;

  bool closed = false;
  bool deleted = false;
  bool dirty = false;

  bool get quickAdd => photoPath == null;

  /// A short name for quotes: "Jumbo Seafood", "Receipt".
  String get label {
    final d = draft?.description ?? '';
    if (d.isNotEmpty) return d;
    if (!quickAdd) return thinking ? 'Receipt (reading)' : 'Receipt';
    var first = 'Expense';
    for (final m in msgs) {
      if (m.fromUser) {
        first = m.text;
        break;
      }
    }
    return first.length > 30 ? '${first.substring(0, 30)}…' : first;
  }
}

/// The chat on the Capture screen. Kept while the app runs, so going back to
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

  /// The latest card still waiting for a fix: plain messages go to it.
  ChatEntry? get openCard {
    for (final e in entries.reversed) {
      if (e.deleted) continue;
      return !e.closed && !e.thinking && e.id != null ? e : null;
    }
    return null;
  }

  /// The latest photo still being read, if any.
  ChatEntry? get readingPhoto {
    for (final e in entries.reversed) {
      if (e.deleted) continue;
      return !e.quickAdd && e.thinking && e.draft == null ? e : null;
    }
    return null;
  }

  /// A fresh chat after a few hours away.
  void tidyIfStale() {
    final busy = entries.any((e) => e.thinking);
    if (!busy && DateTime.now().difference(_lastActivity) > const Duration(hours: 3)) {
      entries.clear();
      notifyListeners();
    }
  }

  void _changed() {
    _lastActivity = DateTime.now();
    notifyListeners();
  }

  /// A new photo from the camera (cropped to the frame) or the gallery.
  /// Reading starts straight away; reply to it to add details.
  ChatEntry addPhoto(String path, {CropFraction? crop, bool fromGallery = false}) {
    final entry = ChatEntry(photoPath: path, fromGallery: fromGallery);
    entry.photoFuture = _compress(entry, path, crop);
    entry.photoFuture!.ignore(); // errors are shown on the entry
    entries.add(entry);
    _changed();
    _start(entry, '');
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
      notifyListeners();
      rethrow;
    }
  }

  /// Text with no amount in it, sent while a photo is still reading, is
  /// taken as a detail for that photo ("shared with Des").
  static bool _looksLikeDetail(String text) => !RegExp(r'\d').hasMatch(text);

  /// Sends a message. [replyTo] attaches it to that transaction; otherwise it
  /// fixes the open card, adds a detail to a reading photo, or starts a new
  /// expense.
  Future<void> send(String raw, {ChatEntry? replyTo}) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    var target = replyTo;
    if (target == null) {
      final reading = readingPhoto;
      if (reading != null && _looksLikeDetail(text)) {
        target = reading;
      } else {
        target = openCard;
      }
    }
    if (target == null || target.deleted) {
      final entry = ChatEntry();
      entry.msgs.add(ChatMsg(entry, text, fromUser: true));
      entries.add(entry);
      _changed();
      await _start(entry, text);
      return;
    }
    target.msgs.add(ChatMsg(target, text, fromUser: true, replyTo: replyTo != null || target.closed || target.thinking ? target.label : null));
    _changed();
    await _reply(target, text);
  }

  Future<void> _reply(ChatEntry entry, String text) async {
    final id = entry.id;
    // Still waiting its turn for the AI: the detail joins its note, free.
    if (id != null && entry.thinking && await Receipts.addToPendingNote(id, text)) {
      await Receipts.addToNotes(id, text);
      entry.msgs.add(ChatMsg(entry, 'Added to the note; I\'ll read it with the receipt.'));
      _changed();
      return;
    }
    if (entry.thinking || id == null) {
      entry.pendingReplies.add(text);
      entry.msgs.add(ChatMsg(entry, 'Got it. I\'ll add that to this receipt.'));
      _changed();
      return;
    }
    await Receipts.addToNotes(id, text);
    await _correct(entry, text);
  }

  Future<void> _start(ChatEntry entry, String note) async {
    if (entry.id != null || entry.thinking) return;
    final g = ++entry.gen;
    entry.thinking = true;
    entry.thinkingSince = DateTime.now();
    _changed();
    await Background.ensurePermission();
    try {
      final photo = entry.quickAdd ? null : await entry.photoFuture;
      final id = await Receipts.start(photo: photo, note: note);
      entry.id = id;
      entry.awaitingSince = DateTime.now().subtract(const Duration(seconds: 2));
      // Details replied while the photo was being prepared.
      if (entry.pendingReplies.isNotEmpty && await Receipts.addToPendingNote(id, entry.pendingReplies.join('. '))) {
        await Receipts.addToNotes(id, entry.pendingReplies.join('\n'));
        entry.pendingReplies.clear();
      }
      notifyListeners();
      final result = await Receipts.read(id);
      if (entry.gen == g) await _handleResult(entry, result, correction: false);
    } catch (e) {
      if (entry.gen == g) entry.msgs.add(ChatMsg(entry, 'Something went wrong: $e', isError: true));
    } finally {
      if (entry.gen == g) _done(entry);
    }
    if (entry.gen == g) await _applyPending(entry);
  }

  Future<void> _correct(ChatEntry entry, String text) async {
    final g = ++entry.gen;
    entry.thinking = true;
    entry.thinkingSince = DateTime.now();
    _changed();
    try {
      await saveEdits(entry);
      entry.awaitingSince = DateTime.now();
      final result = await Receipts.read(entry.id!, correction: text);
      if (entry.gen == g) await _handleResult(entry, result, correction: true);
    } catch (e) {
      if (entry.gen == g) entry.msgs.add(ChatMsg(entry, 'Something went wrong: $e', isError: true));
    } finally {
      if (entry.gen == g) _done(entry);
    }
    if (entry.gen == g) await _applyPending(entry);
  }

  void _done(ChatEntry entry) {
    entry.thinking = false;
    entry.thinkingSince = null;
    entry.awaitingSince = null;
    _changed();
  }

  /// Replies that arrived while the AI was busy, applied together as one fix.
  Future<void> _applyPending(ChatEntry entry) async {
    if (entry.pendingReplies.isEmpty || entry.id == null || entry.deleted) return;
    final text = entry.pendingReplies.join('. ');
    entry.pendingReplies.clear();
    await Receipts.addToNotes(entry.id!, text);
    await _correct(entry, text);
  }

  Future<void> _handleResult(ChatEntry entry, ExpenseDraft? result, {required bool correction}) async {
    if (result == null) {
      final e = await Db.instance.get(entry.id!);
      entry.msgs.add(ChatMsg(
        entry,
        'I couldn\'t read it: ${e?.aiError ?? 'unknown error'}\n'
        'It\'s saved under To review in Spending. Tap Edit to fill it in, or reply to retry.',
        isError: true,
      ));
      _setDraft(entry, e == null ? ExpenseDraft() : ExpenseDraft.fromExpense(e));
      return;
    }
    _setDraft(entry, result);
    final note = result.notesForUser;
    if (correction) {
      entry.msgs.add(ChatMsg(entry, 'Updated ${entry.label} and saved.'));
    } else if (note != null && note.trim().isNotEmpty) {
      entry.msgs.add(ChatMsg(entry, note.trim()));
    }
    // Complete cards are logged; ones with gaps stay open for a fix.
    entry.closed = !result.needsReview;
  }

  void _setDraft(ChatEntry entry, ExpenseDraft draft) {
    entry.draft = draft;
    entry.dirty = false;
    entry.cardTime ??= DateTime.now();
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

  /// Stop fixing the open card; the next message is a new expense.
  void startNew() {
    final a = openCard;
    if (a == null) return;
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

  /// Picks up edits made elsewhere (the Edit screen), deletions, and reads
  /// whose reply never reached the chat.
  Future<void> _refreshFromDb() async {
    var changed = false;
    for (final entry in entries) {
      final id = entry.id;
      if (id == null || entry.deleted) continue;
      final e = await Db.instance.get(id);
      if (e == null) {
        entry.deleted = true;
        changed = true;
        continue;
      }
      if (entry.thinking) {
        // Safety net: the read finished and was saved, but its reply hasn't
        // reached the chat. Show what was saved instead of spinning.
        final since = entry.awaitingSince;
        if (since == null || e.aiState == AiState.reading || !e.updatedAt.isAfter(since)) continue;
        if (e.aiState == AiState.failed) {
          entry.msgs.add(ChatMsg(entry,
              'I couldn\'t read it: ${e.aiError ?? 'unknown error'}\n'
              'It\'s saved under To review in Spending. Tap Edit to fill it in, or reply to retry.',
              isError: true));
        }
        entry.gen++; // the request's own reply, if it ever comes, is stale
        _setDraft(entry, ExpenseDraft.fromExpense(e));
        entry.closed = !entry.draft!.needsReview;
        _done(entry);
        _applyPending(entry);
        changed = true;
        continue;
      }
      if (e.aiState != AiState.reading && !entry.dirty) {
        _setDraft(entry, ExpenseDraft.fromExpense(e));
        if (e.status == 'Reviewed') entry.closed = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }
}
