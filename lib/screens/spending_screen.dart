import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/expense.dart';
import '../services/receipts.dart';
import '../ui/theme.dart';
import 'receipt_screen.dart';

enum _Range { w1, m1, m3, m6, y1, all }

enum _Sort { newest, oldest, amount }

/// Spending (was Logged): total and chart for a range, category breakdown,
/// then everything you've logged. Receipts to review are always on top.
class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key});

  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  List<Expense>? _all;
  Object? _error;
  _Range _range = _Range.m1;
  _Sort _sort = _Sort.newest;
  final _search = TextEditingController();
  String? _category; // '' = missing category
  String? _person;
  bool _paidByOthers = false;
  int? _selectedBar;

  @override
  void initState() {
    super.initState();
    Db.instance.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.instance.changes.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final all = await Db.instance.all();
      if (mounted) setState(() => _all = all);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  DateTime _when(Expense e) => e.dateValue ?? e.createdAt;

  bool get _filtersOn =>
      _search.text.trim().isNotEmpty || _category != null || _person != null || _paidByOthers;
  bool _isReading(Expense e) => e.aiState == AiState.reading;
  bool _toReview(Expense e) =>
      !_isReading(e) && (e.aiState == AiState.failed || e.status == 'Needs review');

  /// Your share in SGD, or null for other currencies.
  double? _sgd(Expense e) {
    final v = e.myShare ?? e.amount;
    if (v == null || e.currency != 'SGD') return null;
    return v;
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime? get _rangeStart => switch (_range) {
        _Range.w1 => _today.subtract(const Duration(days: 6)),
        _Range.m1 => _today.subtract(const Duration(days: 29)),
        _Range.m3 => _today.subtract(const Duration(days: 7 * 13 - 1)),
        _Range.m6 => DateTime(_today.year, _today.month - 5, 1),
        _Range.y1 => DateTime(_today.year, _today.month - 11, 1),
        _Range.all => null,
      };

  String get _rangeLabel => switch (_range) {
        _Range.w1 => 'Last 7 days',
        _Range.m1 => 'Last 30 days',
        _Range.m3 => 'Last 3 months',
        _Range.m6 => 'Last 6 months',
        _Range.y1 => 'Last 12 months',
        _Range.all => 'All time',
      };

  bool _inRange(Expense e) {
    final s = _rangeStart;
    if (s == null) return true;
    final d = _when(e);
    return !DateTime(d.year, d.month, d.day).isBefore(s);
  }

  bool _matches(Expense e) {
    if (_category != null) {
      if (_category == '' ? e.category != null : e.category != _category) return false;
    }
    if (_person != null && !e.who.contains(_person) && e.paidBy != _person) return false;
    if (_paidByOthers && e.paidBy == null) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = [e.description, e.merchant ?? '', e.category ?? '', e.notes ?? '', e.aiNote ?? '', e.who.join(' '), e.paidWith ?? '', e.paidBy ?? '']
          .join(' ')
          .toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }

  /// Chart buckets: (label, start, end exclusive).
  List<(String, DateTime, DateTime)> _buckets(List<Expense> logged) {
    final t = _today;
    final out = <(String, DateTime, DateTime)>[];
    switch (_range) {
      case _Range.w1:
      case _Range.m1:
        final days = _range == _Range.w1 ? 7 : 30;
        for (var i = days - 1; i >= 0; i--) {
          final d = t.subtract(Duration(days: i));
          out.add(('${d.day} ${monthName(d.month)}', d, d.add(const Duration(days: 1))));
        }
      case _Range.m3:
        for (var i = 12; i >= 0; i--) {
          final end = t.add(const Duration(days: 1)).subtract(Duration(days: 7 * i));
          final start = end.subtract(const Duration(days: 7));
          out.add(('${start.day} ${monthName(start.month)}', start, end));
        }
      case _Range.m6:
      case _Range.y1:
      case _Range.all:
        var months = _range == _Range.m6 ? 6 : 12;
        if (_range == _Range.all && logged.isNotEmpty) {
          final first = logged.map(_when).reduce((a, b) => a.isBefore(b) ? a : b);
          months = math.max(1, (t.year - first.year) * 12 + t.month - first.month + 1);
        }
        if (months > 24) {
          // Many years: one bar per year, so the chart stays readable.
          final firstYear = logged.map(_when).reduce((a, b) => a.isBefore(b) ? a : b).year;
          for (var y = firstYear; y <= t.year; y++) {
            out.add(('$y', DateTime(y), DateTime(y + 1)));
          }
          break;
        }
        for (var i = months - 1; i >= 0; i--) {
          final start = DateTime(t.year, t.month - i, 1);
          final end = DateTime(t.year, t.month - i + 1, 1);
          out.add(('${monthName(start.month)}${start.month == 1 || i == months - 1 ? ' ${start.year % 100}' : ''}', start, end));
        }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final all = _all;
    if (_error != null) return Center(child: SelectableText('$_error'));
    if (all == null) return const Center(child: CircularProgressIndicator());

    final review = all.where((e) => _toReview(e) && _matches(e)).toList();
    final logged = all.where((e) => !_toReview(e)).toList();
    final inRange = logged.where((e) => _inRange(e) && !_isReading(e)).toList();
    final list = logged.where((e) => _inRange(e) && _matches(e)).toList();
    switch (_sort) {
      case _Sort.newest:
        list.sort((a, b) {
          final r = (_isReading(b) ? 1 : 0) - (_isReading(a) ? 1 : 0);
          if (r != 0) return r;
          final d = _when(b).compareTo(_when(a));
          return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
        });
      case _Sort.oldest:
        list.sort((a, b) => _when(a).compareTo(_when(b)));
      case _Sort.amount:
        list.sort((a, b) => (b.myShare ?? b.amount ?? 0).compareTo(a.myShare ?? a.amount ?? 0));
    }

    var total = 0.0;
    var otherCurrency = 0;
    final byCategory = <String, double>{};
    for (final e in inRange) {
      final v = _sgd(e);
      if (v == null) {
        if (e.amount != null) otherCurrency++;
        continue;
      }
      total += v;
      final cat = e.category ?? 'No category';
      byCategory[cat] = (byCategory[cat] ?? 0) + v;
    }
    final buckets = _buckets(inRange);
    final values = [
      for (final b in buckets)
        inRange.where((e) {
          final d = _when(e);
          return !d.isBefore(b.$2) && d.isBefore(b.$3);
        }).fold<double>(0, (s, e) => s + (_sgd(e) ?? 0)),
    ];
    final selected = _selectedBar != null && _selectedBar! < values.length ? _selectedBar : null;

    final categories = {for (final e in all) if (e.category != null) e.category!}.toList()..sort();
    final people = {for (final e in all) ...e.who, for (final e in all) ?e.paidBy}.where((p) => p != 'Self').toList()..sort();

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          await Receipts.uploadPending();
          await _load();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            // Header.
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    selected == null ? _rangeLabel : buckets[selected].$1,
                    style: TextStyle(fontSize: 13, color: c.muted, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'S\$${money(selected == null ? total : values[selected])}',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: c.ink, fontFeatures: moneyFeatures),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  otherCurrency > 0 ? 'my share, SGD\n+$otherCurrency in other currencies' : 'my share, SGD',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            _rangePicker(c),
            const SizedBox(height: 14),
            _chartCard(c, buckets, values, selected, byCategory, total),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search merchant, note, person',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_search.clear)),
                isDense: true,
                fillColor: c.card,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                _chip(c, _category == null ? 'Category' : (_category == '' ? 'No category' : _category!), _category != null, () async {
                  final v = await _pick<String>('Category', [(null, 'All categories'), ('', 'No category'), for (final x in categories) (x, x)], _category);
                  if (mounted) setState(() => _category = v);
                }),
                if (people.isNotEmpty)
                  _chip(c, _person ?? 'Who', _person != null, () async {
                    final v = await _pick<String>('Shared with', [(null, 'Anyone'), for (final p in people) (p, p)], _person);
                    if (mounted) setState(() => _person = v);
                  }),
                _chip(c, 'Paid by others', _paidByOthers, () => setState(() => _paidByOthers = !_paidByOthers), dropdown: false),
                _chip(c, switch (_sort) { _Sort.newest => 'Newest first', _Sort.oldest => 'Oldest first', _Sort.amount => 'Largest first' }, false, () async {
                  final v = await _pick<_Sort>('Sort', const [(_Sort.newest, 'Newest first'), (_Sort.oldest, 'Oldest first'), (_Sort.amount, 'Largest first')], _sort);
                  if (mounted && v != null) setState(() => _sort = v);
                }),
              ]),
            ),
            if (_filtersOn) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Icon(Icons.filter_alt_outlined, size: 16, color: c.chipInk),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Filters on: some receipts are hidden',
                        style: TextStyle(fontSize: 13, color: c.chipInk, fontWeight: FontWeight.w500)),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _category = null;
                      _person = null;
                      _paidByOthers = false;
                    }),
                    child: const Text('Clear'),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            if (review.isNotEmpty) ...[
              _reviewCard(c, review),
              const SizedBox(height: 12),
            ],
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(all.isEmpty ? 'Nothing logged yet. Snap a receipt to start.' : 'Nothing here for this range or filter.',
                      style: TextStyle(color: c.muted)),
                ),
              )
            else
              _listCard(c, list),
          ],
        ),
      ),
    );
  }

  Widget _rangePicker(AppColors c) {
    const labels = {_Range.w1: '1W', _Range.m1: '1M', _Range.m3: '3M', _Range.m6: '6M', _Range.y1: '1Y', _Range.all: 'All'};
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.line.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final r in _Range.values)
          Expanded(
            child: Semantics(
              selected: r == _range,
              button: true,
              child: GestureDetector(
                onTap: () => setState(() {
                  _range = r;
                  _selectedBar = null;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: r == _range ? c.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: r == _range ? const [BoxShadow(color: Color(0x1A0E1116), blurRadius: 2, offset: Offset(0, 1))] : null,
                  ),
                  child: Text(labels[r]!,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: r == _range ? FontWeight.w700 : FontWeight.w500,
                        color: r == _range ? c.ink : c.muted,
                      )),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _chartCard(AppColors c, List<(String, DateTime, DateTime)> buckets, List<double> values, int? selected,
      Map<String, double> byCategory, double total) {
    final maxV = values.fold<double>(0, math.max);
    final gap = values.length > 20 ? 2.0 : (values.length > 10 ? 4.0 : 8.0);
    final ticks = <int>{0, values.length ~/ 2, values.length - 1}.toList()..sort();
    final cats = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = cats.take(4).toList();
    final rest = cats.skip(4).fold<double>(0, (s, e) => s + e.value);
    final parts = [...top.map((e) => (e.key, e.value)), if (rest > 0) ('Other', rest)];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 96,
          child: LayoutBuilder(builder: (context, box) {
            final barW = values.isEmpty ? 0.0 : (box.maxWidth - gap * (values.length - 1)) / values.length;
            return GestureDetector(
              onTapDown: (d) {
                if (values.isEmpty) return;
                final i = (d.localPosition.dx / (barW + gap)).floor().clamp(0, values.length - 1);
                setState(() => _selectedBar = _selectedBar == i ? null : i);
              },
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < values.length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  Expanded(
                    child: Container(
                      height: maxV == 0 ? 2 : math.max(2, 96 * values[i] / maxV),
                      decoration: BoxDecoration(
                        color: selected == i || (selected == null && i == values.length - 1) ? AppColors.accent : c.barSoft,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(2)),
                      ),
                    ),
                  ),
                ],
              ]),
            );
          }),
        ),
        const SizedBox(height: 6),
        Row(children: [
          for (var k = 0; k < ticks.length; k++) ...[
            if (k > 0) const Spacer(),
            Text(buckets.isEmpty ? '' : buckets[ticks[k]].$1, style: TextStyle(fontSize: 11, color: c.muted)),
          ],
        ]),
        if (parts.isNotEmpty && total > 0) ...[
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1, color: c.line)),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(children: [
                for (var i = 0; i < parts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: math.max(1, (parts[i].$2 / total * 1000).round()),
                    child: ColoredBox(color: AppColors.categoryColors[i % AppColors.categoryColors.length]),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 4, children: [
            for (var i = 0; i < parts.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.categoryColors[i % AppColors.categoryColors.length],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 5),
                Text('${parts[i].$1} ${(parts[i].$2 / total * 100).round()}%', style: TextStyle(fontSize: 12, color: c.ink)),
              ]),
          ]),
        ],
      ]),
    );
  }

  Widget _reviewCard(AppColors c, List<Expense> review) {
    return Container(
      decoration: BoxDecoration(
        color: c.reviewBg,
        border: Border.all(color: c.reviewLine),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
          child: Row(children: [
            Text('TO REVIEW · ${review.length}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: c.reviewInk)),
            const Spacer(),
            Text('Always on top', style: TextStyle(fontSize: 12, color: c.reviewInk)),
          ]),
        ),
        for (final e in review) _Row(expense: e, review: true),
      ]),
    );
  }

  Widget _listCard(AppColors c, List<Expense> list) {
    final children = <Widget>[];
    String? lastDay;
    for (final e in list) {
      final day = _sort == _Sort.amount ? null : formatDay(_when(e));
      if (day != lastDay && day != null) {
        children.add(Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          decoration: BoxDecoration(border: children.isEmpty ? null : Border(top: BorderSide(color: c.line.withValues(alpha: 0.6)))),
          child: Text(day.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.3, color: c.muted)),
        ));
        lastDay = day;
      }
      children.add(_Row(expense: e));
    }
    return Container(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  Widget _chip(AppColors c, String label, bool active, VoidCallback onTap, {bool dropdown = true}) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: active ? c.chip : c.card,
          shape: StadiumBorder(side: BorderSide(color: active ? c.chip : c.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: TextStyle(fontSize: 13, color: active ? c.chipInk : c.ink, fontWeight: FontWeight.w500)),
                if (dropdown) Icon(Icons.arrow_drop_down, size: 18, color: active ? c.chipInk : c.muted),
              ]),
            ),
          ),
        ),
      );

  Future<T?> _pick<T>(String title, List<(T?, String)> options, T? current) {
    final c = AppColors.of(context);
    return showModalBottomSheet<T?>(
      context: context,
      backgroundColor: c.card,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600))),
            for (final (value, label) in options)
              ListTile(
                title: Text(label),
                trailing: value == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, value),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.expense, this.review = false});
  final Expense expense;
  final bool review;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final e = expense;
    final reading = e.aiState == AiState.reading;
    final thumb = e.thumbPath;
    final title = reading ? 'Reading receipt…' : (e.description.isEmpty ? 'Receipt' : e.description);

    final problems = <String>[
      if (e.aiState == AiState.failed) 'AI couldn\'t read it',
      if (!reading && e.aiState != AiState.failed && e.date == null) 'Missing date',
      if (!reading && e.aiState != AiState.failed && e.category == null) 'Missing category',
      if (!reading && e.aiState != AiState.failed && e.amount == null) 'Missing amount',
      if (!reading && e.inferred.isNotEmpty && e.status == 'Needs review') 'AI guessed ${e.inferred.length == 1 ? 'a field' : 'some fields'}',
    ];
    final split = e.who.length > 1 ? 'split ${e.who.length}' : null;
    final paidBy = e.paidBy == null ? null : 'paid by ${e.paidBy}';
    String subtitle;
    var warn = false;
    if (reading) {
      subtitle = (e.aiNote ?? '').isEmpty ? 'Saved; the AI is reading it' : 'Note: ${e.aiNote}';
    } else if (review && problems.isNotEmpty) {
      subtitle = [problems.first, ?split, ?paidBy].join(' · ');
      warn = true;
    } else {
      subtitle = [e.category ?? 'No category', ?split, ?paidBy, if (review && e.date != null) formatShortDate(e.dateValue!)].join(' · ');
    }

    final share = e.myShare ?? e.amount;
    final cur = e.currency == 'SGD' ? '' : '${e.currency} ';

    Widget leading;
    if (reading) {
      leading = Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    } else if (thumb != null && File(thumb).existsSync()) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(File(thumb), width: 40, height: 40, fit: BoxFit.cover),
      );
    } else {
      final initials = title.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
      leading = Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: review ? c.card : c.line.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: Text(initials.isEmpty ? 'R' : initials,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: review ? c.reviewInk : c.muted)),
      );
    }

    final upload = switch (e.uploadState) {
      UploadState.failed => Icon(Icons.cloud_off_outlined, size: 16, color: c.reviewInk),
      UploadState.pending => Icon(Icons.cloud_upload_outlined, size: 16, color: c.muted),
      _ => null,
    };

    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(expenseId: e.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.ink)),
              const SizedBox(height: 1),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: warn ? c.reviewInk : c.muted, fontWeight: warn ? FontWeight.w500 : FontWeight.w400)),
            ]),
          ),
          if (!reading) ...[
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(share == null ? '—' : '$cur${money(share)}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: c.ink, fontFeatures: moneyFeatures)),
              if (e.who.length > 1 && e.amount != null)
                Text('of ${money(e.amount!)}', style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
          ],
          if (upload != null) ...[const SizedBox(width: 6), upload],
        ]),
      ),
    );
  }
}
