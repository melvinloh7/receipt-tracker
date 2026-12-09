import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';
import 'image_pipeline.dart';

/// Settings kept in Android's encrypted storage (never in the .apk).
class SettingsStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kGeminiKey = 'gemini_api_key';
  static const _kGeminiModel = 'gemini_model';
  static const _kBackupModel = 'gemini_backup_model';
  static const _kRequestCounts = 'gemini_request_counts';
  static const _kLongSide = 'compress_long_side';
  static const _kLongReceiptSide = 'compress_long_receipt_side';
  static const _kQuality = 'compress_quality';
  static const _kGreyscale = 'compress_greyscale';
  static const _kCategories = 'categories_cache';
  static const _kPeople = 'people';
  static const _kReadDelay = 'read_delay_seconds';

  /// Used until the ledger's Categories tab has been read once.
  static const defaultCategories = [
    'Dining', 'Groceries', 'Transport', 'Family', 'Sophie', 'Household', 'Helper',
    'Health', 'Shopping', 'Travel', 'Bills & Utilities', 'Entertainment', 'Gifts', 'Others',
  ];

  Future<String> geminiKey() async => await _storage.read(key: _kGeminiKey) ?? '';

  /// Google's free allowance resets at midnight Pacific time (4pm Singapore
  /// in winter, 3pm in summer). Requests are counted per Pacific day.
  static String _quotaDay() {
    final pacific = DateTime.now().toUtc().subtract(const Duration(hours: 8));
    return '${pacific.year}-${pacific.month}-${pacific.day}';
  }

  /// Gemini requests sent from this phone since the last reset, per model.
  Future<Map<String, int>> requestCounts() async {
    try {
      final raw = jsonDecode(await _storage.read(key: _kRequestCounts) ?? '{}') as Map;
      if (raw['day'] != _quotaDay()) return {};
      return (raw['counts'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> countRequest(String model) async {
    final counts = await requestCounts();
    counts[model] = (counts[model] ?? 0) + 1;
    await _storage.write(
      key: _kRequestCounts,
      value: jsonEncode({'day': _quotaDay(), 'counts': counts}),
    );
  }

  /// Backup models as typed in Settings (comma-separated, in order).
  Future<String> backupGeminiModel() async =>
      (await _storage.read(key: _kBackupModel) ?? AppConfig.backupGeminiModels).trim();

  Future<List<String>> backupGeminiModels() async => (await backupGeminiModel())
      .split(',')
      .map((m) => m.trim())
      .where((m) => m.isNotEmpty)
      .toList();

  Future<void> saveBackupModel(String model) =>
      _storage.write(key: _kBackupModel, value: model.trim());

  Future<String> geminiModel() async =>
      await _storage.read(key: _kGeminiModel) ?? AppConfig.defaultGeminiModel;

  Future<void> save({required String geminiKey, required String geminiModel}) async {
    await _storage.write(key: _kGeminiKey, value: geminiKey.trim());
    await _storage.write(
      key: _kGeminiModel,
      value: geminiModel.trim().isEmpty ? AppConfig.defaultGeminiModel : geminiModel.trim(),
    );
  }

  /// Seconds a new photo waits before going to the AI, so a note typed in
  /// that time goes with it in the same request. 0 = read straight away.
  Future<int> readDelay() async => int.tryParse(await _storage.read(key: _kReadDelay) ?? '') ?? 0;

  Future<void> saveReadDelay(int seconds) => _storage.write(key: _kReadDelay, value: '$seconds');

  Future<CompressionSettings> compression() async {
    const d = CompressionSettings();
    int readInt(String? v, int fallback) => int.tryParse(v ?? '') ?? fallback;
    return CompressionSettings(
      longSide: readInt(await _storage.read(key: _kLongSide), d.longSide),
      longReceiptSide: readInt(await _storage.read(key: _kLongReceiptSide), d.longReceiptSide),
      quality: readInt(await _storage.read(key: _kQuality), d.quality),
      greyscale: (await _storage.read(key: _kGreyscale) ?? '${d.greyscale}') == 'true',
    );
  }

  Future<void> saveCompression(CompressionSettings s) async {
    await _storage.write(key: _kLongSide, value: '${s.longSide}');
    await _storage.write(key: _kLongReceiptSide, value: '${s.longReceiptSide}');
    await _storage.write(key: _kQuality, value: '${s.quality}');
    await _storage.write(key: _kGreyscale, value: '${s.greyscale}');
  }

  static List<String> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Your categories (a copy of the ledger's Categories tab, refreshed on start).
  Future<List<String>> categories() async {
    final cached = _decodeList(await _storage.read(key: _kCategories));
    return cached.isEmpty ? defaultCategories : cached;
  }

  Future<void> saveCategories(List<String> list) async {
    if (list.isEmpty) return;
    await _storage.write(key: _kCategories, value: jsonEncode(list));
  }

  /// People you share bills with, "Self" first.
  Future<List<String>> people() async {
    final list = _decodeList(await _storage.read(key: _kPeople));
    final out = ['Self', ...list.where((p) => p.toLowerCase() != 'self')];
    return out;
  }

  Future<void> savePeople(List<String> list) async {
    final clean = <String>[];
    for (final p in list) {
      final name = p.trim();
      if (name.isEmpty || name.toLowerCase() == 'self') continue;
      if (!clean.any((c) => c.toLowerCase() == name.toLowerCase())) clean.add(name);
    }
    await _storage.write(key: _kPeople, value: jsonEncode(clean));
  }
}
