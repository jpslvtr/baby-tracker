import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

/// A city, state, country or US zip code. A country can have several zones.
typedef Place = ({String label, List<String> zones});

/// Every place the time zone search finds. They come with the app, so a search
/// needs no connection. tools/places.mjs describes the file.
class Places {
  Places._(
    this._text,
    this._lower,
    this._zones,
    this._endings,
    this._wordsByStart,
  );

  factory Places.parse(String file) {
    final headerEnd = file.indexOf('\n');
    final header = jsonDecode(file.substring(0, headerEnd)) as Map;
    final text = file.substring(headerEnd);
    final lower = text.toLowerCase();
    return Places._(
      text,
      lower,
      [...header['zones'] as List],
      [
        for (final [label as String, words as String]
            in (header['endings'] as List).cast<List>())
          (label: label, words: ' $words'),
      ],
      _indexWords(lower),
    );
  }

  static final Future<Places> onThisPhone = rootBundle
      .loadString('assets/places.txt', cache: false)
      .then((file) => Isolate.run(() => Places.parse(file)));

  static const _most = 20;

  /// One place on each line, the biggest first.
  final String _text;
  final String _lower;
  final List<String> _zones;
  final List<({String label, String words})> _endings;

  /// Where the names' words are, by their first letter and first two letters.
  final Map<String, List<int>> _wordsByStart;

  static Map<String, List<int>> _indexWords(String lower) {
    final words = <String, List<int>>{};
    final names = RegExp(r'\n[^\t\n]*\t[^\t]*');
    for (final match in names.allMatches(lower)) {
      for (var at = match.start; at < match.end - 1; at++) {
        if (!_beforeWord.contains(lower[at])) continue;
        final start = at + 1;
        words.putIfAbsent(lower[start], () => []).add(start);
        if (start + 2 <= match.end) {
          words
              .putIfAbsent(lower.substring(start, start + 2), () => [])
              .add(start);
        }
      }
    }
    return words;
  }

  /// What comes before a name, a name as people type it, another spelling, and
  /// a later word.
  static const _beforeWord = ['\n', '\t', '|', ' '];
  static const _beforeName = ['\n', '\t', '|'];

  List<Place> find(String typed) {
    final words = typed
        .toLowerCase()
        .replaceAll('\u2019', "'")
        .replaceAll('.', '')
        .split(RegExp(r'[\s,-]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];
    final query = words.join(' ');
    final found = <int>{};

    // Whole names first, or "LA" and "Korea" would get lost among longer ones.
    _collect(query, found, after: _beforeName, isWhole: true);
    _collect(query, found, after: const ['\n', '\t']);
    _collect(query, found, after: const ['|']);
    // Such as "paris france" or "portland, or".
    for (var end = words.length - 1; end > 0; end--) {
      _collect(
        words.take(end).join(' '),
        found,
        after: _beforeName,
        isWhole: true,
        ending: words.skip(end),
      );
    }
    _collect(query, found, after: const [' ']);
    return [for (final line in found) _placeAt(line)];
  }

  /// Adds the start of each line that has [part] straight [after] one of these.
  void _collect(
    String part,
    Set<int> found, {
    required List<String> after,
    bool isWhole = false,
    Iterable<String> ending = const [],
  }) {
    final key = part.length > 2 ? part.substring(0, 2) : part;
    for (final at in _wordsByStart[key] ?? const <int>[]) {
      if (found.length == _most) return;
      if (!after.contains(_lower[at - 1]) || !_lower.startsWith(part, at)) {
        continue;
      }
      if (isWhole && !const ['\t', '|'].contains(_lower[at + part.length])) {
        continue;
      }
      final line = _lower.lastIndexOf('\n', at);
      final words = ending.isEmpty ? '' : _endings[_endingAt(line)].words;
      if (ending.every((word) => words.contains(' $word'))) found.add(line);
    }
  }

  List<String> _columns(int line) =>
      _text.substring(line + 1, _text.indexOf('\n', line + 1)).split('\t');

  int _endingAt(int line) => int.parse(_columns(line).last);

  Place _placeAt(int line) {
    final [name, _, zones, ending] = _columns(line);
    return (
      label: '$name${_endings[int.parse(ending)].label}',
      zones: [for (final zone in zones.split(',')) _zones[int.parse(zone)]],
    );
  }
}
