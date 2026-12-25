import 'dart:math' as math;
import '../models/script_word.dart';

/// Follows a reader through the script from live speech transcripts.
///
/// A recognizer keeps re-sending the current utterance while it revises it
/// ("may all being" -> "may all beings be"). Instead of searching for the last
/// few words on every update, the tracker re-aligns the whole utterance from
/// the place where it began. Each heard word is therefore used only once, so
/// repeated phrases cannot be matched again further down the script.
///
/// The original word-lookahead idea came from kosuvorov's VoicePrompter:
/// https://github.com/kosuvorov/VoicePrompter
class ScriptTracker {
  ScriptTracker(this._scriptWords) {
    for (int i = 0; i < _scriptWords.length; i++) {
      if (_scriptWords[i].skip) continue;
      _indices.add(i);
      _words.add(normalize(_scriptWords[i].clean));
    }
  }

  // Alignment scores.
  static const double _contentMatch = 3.0;
  static const double _stopWordMatch = 1.5;
  static const double _fuzzyMatch = 2.0;
  static const double _unmatched = -0.6;
  static const double _gapOpen = -1.0;
  static const double _gapExtend = -0.4;

  // An utterance longer than this has its oldest words settled for good.
  static const int _maxPending = 40;
  static const int _settleCount = 20;

  // Finding the reader again after they re-read a line or skip ahead.
  static const int _relocateWords = 4;
  static const int _relocateBack = 60;
  static const int _relocateForward = 200;

  static const Set<String> _stopWords = {
    'the', 'a', 'an', 'and', 'or', 'but', 'in', 'on', 'at', 'to', 'for', //
    'of', 'with', 'by', 'is', 'are', 'was', 'were', 'am', 'be', 'i', 'you',
    'he', 'she', 'it', 'we', 'they', 'this', 'that', 'these', 'those', 'as',
  };

  final List<ScriptWord> _scriptWords;

  /// Speakable words only, and where each one sits in [_scriptWords].
  final List<String> _words = [];
  final List<int> _indices = [];

  int _anchor = 0; // Next word when the unsettled speech began.
  int _position = 0; // Next word the reader should say.
  bool _hasMatch = false;

  List<String> _heard = [];
  int _settled = 0; // Leading words of [_heard] already accounted for.
  List<String>? _lastFinal;

  /// Index of the next word to read (script length at the end).
  int get currentIndex =>
      _position < _indices.length ? _indices[_position] : _scriptWords.length;

  /// Index of the last word heard, or null after a manual move.
  int? get lastMatchedIndex =>
      _hasMatch && _position > 0 ? _indices[_position - 1] : null;

  /// Whether the last words read are exactly [phrase] in the script itself.
  bool justRead(String phrase) {
    final words = phrase.split(' ').map(normalize).toList();
    if (!_hasMatch || _position < words.length) return false;
    return _sameWords(
      _words.sublist(_position - words.length, _position),
      words,
    );
  }

  /// Moves to a word chosen by the reader and ignores speech heard so far.
  void jumpTo(int scriptIndex) {
    int target = _indices.indexWhere((i) => i >= scriptIndex);
    if (target < 0) target = _indices.length;
    _position = target;
    _hasMatch = false;
    ignoreHeard();
  }

  /// Stops the speech heard so far from affecting the position again.
  void ignoreHeard() {
    _anchor = _position;
    _settled = _heard.length;
  }

  /// Forgets the current utterance, e.g. when the microphone stops.
  void endUtterance() {
    _anchor = _position;
    _heard = [];
    _settled = 0;
  }

  /// Feeds the full transcript of the current utterance.
  ///
  /// [lookahead] is how far the reader may skip on normal evidence, and
  /// [strictness] how many words in a row must confirm such a skip.
  void update(
    String transcript, {
    bool isFinal = false,
    int lookahead = 5,
    int strictness = 2,
  }) {
    final heard = transcript
        .split(RegExp(r'\s+'))
        .map(normalize)
        .where((w) => w.isNotEmpty)
        .toList();

    // Some engines deliver the final result twice.
    final previousFinal = _lastFinal;
    _lastFinal = null;
    if (previousFinal != null &&
        heard.length >= 3 &&
        _sameWords(heard, previousFinal)) {
      return;
    }

    // Some engines start over after a pause without a final result.
    if (_heard.length >= 4 && heard.length <= _heard.length ~/ 2) {
      if (heard.isNotEmpty) endUtterance();
    }

    if (heard.isNotEmpty) {
      _heard = heard;
      _settled = math.min(_settled, heard.length);
      _track(lookahead, strictness);
    }

    if (isFinal) {
      _lastFinal = heard;
      endUtterance();
    }
  }

  void _track(int lookahead, int strictness) {
    final pending = _heard.sublist(_settled);
    if (pending.isEmpty || _words.isEmpty) return;

    final matches = _confirm(
      _align(pending, lookahead * 4),
      lookahead,
      strictness,
    );

    final lastHeardMatched =
        matches.isNotEmpty && matches.last.heard == pending.length - 1;
    if (!lastHeardMatched) {
      final found = _relocate(pending);
      if (found != null) {
        _position = found;
        _hasMatch = true;
        ignoreHeard();
        return;
      }
    }

    if (matches.isNotEmpty) {
      final next = matches.last.script + 1;
      // Hold still through one- or two-word wobbles as guesses are revised.
      if (next > _position || _position - next > 3) _position = next;
      _hasMatch = true;
    }

    if (pending.length > _maxPending) {
      for (final m in matches) {
        if (m.heard < _settleCount) _anchor = m.script + 1;
      }
      _settled += _settleCount;
    }
  }

  /// Best alignment of [heard] with the script from [_anchor] onwards.
  List<_Match> _align(List<String> heard, int maxJump) {
    final n = heard.length;
    final m = math.min(_words.length - _anchor, n * 2 + maxJump);
    if (m <= 0) return const [];

    const low = -1e9;
    List<List<double>> grid() =>
        List.generate(n + 1, (_) => List.filled(m + 1, low));
    final best = grid();
    final gap = grid();
    final step = List.generate(n + 1, (_) => List.filled(m + 1, _Step.none));
    final gapStart = List.generate(n + 1, (_) => List.filled(m + 1, 0));

    for (int i = 0; i <= n; i++) {
      for (int j = 0; j <= m; j++) {
        double score = i == 0 && j == 0 ? 0 : low;
        var how = _Step.none;
        void consider(double s, _Step h) {
          if (s > score) {
            score = s;
            how = h;
          }
        }

        if (i > 0 && j > 0) {
          final s = _wordScore(heard[i - 1], _words[_anchor + j - 1]);
          consider(
            best[i - 1][j - 1] + (s ?? _unmatched),
            s != null ? _Step.match : _Step.mismatch,
          );
        }
        // "loving kindness" heard for "loving-kindness", and the reverse.
        if (i > 1 &&
            j > 0 &&
            heard[i - 2] + heard[i - 1] == _words[_anchor + j - 1]) {
          consider(best[i - 2][j - 1] + _contentMatch, _Step.joinHeard);
        }
        if (i > 0 &&
            j > 1 &&
            _words[_anchor + j - 2] + _words[_anchor + j - 1] == heard[i - 1]) {
          consider(best[i - 1][j - 2] + _contentMatch, _Step.joinScript);
        }
        if (i > 0) consider(best[i - 1][j] + _unmatched, _Step.extraHeard);
        if (j > 0) {
          final open = best[i][j - 1] + _gapOpen + _gapExtend;
          final extend = gap[i][j - 1] + _gapExtend;
          gap[i][j] = math.max(open, extend);
          gapStart[i][j] = open >= extend ? j - 1 : gapStart[i][j - 1];
          consider(gap[i][j], _Step.gap);
        }
        best[i][j] = score;
        step[i][j] = how;
      }
    }

    // On a tie the nearest place in the script wins.
    int j = 0;
    for (int k = 1; k <= m; k++) {
      if (best[n][k] > best[n][j]) j = k;
    }

    final matches = <_Match>[];
    int i = n;
    while (i > 0 || j > 0) {
      switch (step[i][j]) {
        case _Step.match:
          matches.add(_Match(i - 1, _anchor + j - 1));
          i--;
          j--;
        case _Step.mismatch:
          i--;
          j--;
        case _Step.joinHeard:
          matches.add(_Match(i - 1, _anchor + j - 1));
          i -= 2;
          j--;
        case _Step.joinScript:
          matches.add(_Match(i - 1, _anchor + j - 1, first: _anchor + j - 2));
          i--;
          j -= 2;
        case _Step.extraHeard:
          i--;
        case _Step.gap:
          j = gapStart[i][j];
        case _Step.none:
          return matches.reversed.toList();
      }
    }
    return matches.reversed.toList();
  }

  /// Drops matches that skip ahead without enough words to back them up.
  List<_Match> _confirm(List<_Match> matches, int lookahead, int strictness) {
    final accepted = <_Match>[];
    int next = _anchor;
    for (int k = 0; k < matches.length; k++) {
      final skipped = matches[k].first - next;
      if (skipped > 0) {
        int total = 0;
        int content = 0;
        for (int r = k; r < matches.length; r++) {
          if (r > k && matches[r].first - matches[r - 1].script > 3) break;
          total++;
          if (!_stopWords.contains(_words[matches[r].script])) content++;
        }
        final bool enough;
        if (skipped <= 2) {
          enough = content >= 1 || total >= 2;
        } else {
          final required = skipped <= lookahead ? strictness : strictness + 1;
          enough = content >= 1 && total >= required;
        }
        if (!enough) continue;
      }
      accepted.add(matches[k]);
      next = matches[k].script + 1;
    }
    return accepted;
  }

  /// Looks for the last few heard words, in order, elsewhere in the script.
  /// Returns the position after them, choosing the nearest place.
  int? _relocate(List<String> heard) {
    if (heard.length < _relocateWords) return null;
    final tail = heard.sublist(heard.length - _relocateWords);
    if (_stopWords.contains(tail.last)) return null;
    if (tail.where((w) => !_stopWords.contains(w)).length < 2) return null;

    int? found;
    final from = math.max(0, _position - _relocateBack);
    final to = math.min(
      _words.length - _relocateWords,
      _position + _relocateForward,
    );
    for (int s = from; s <= to; s++) {
      bool all = true;
      for (int k = 0; k < _relocateWords && all; k++) {
        all = _wordScore(tail[k], _words[s + k]) != null;
      }
      if (!all) continue;
      final end = s + _relocateWords;
      if (found == null ||
          (end - _position).abs() < (found - _position).abs()) {
        found = end;
      }
    }
    return found;
  }

  /// Score for two words that count as the same, or null if they do not.
  static double? _wordScore(String heard, String script) {
    if (heard == script) {
      return _stopWords.contains(script) ? _stopWordMatch : _contentMatch;
    }
    final shorter = math.min(heard.length, script.length);
    if (shorter < 4) return null;
    final allowed = shorter >= 8 ? 2 : 1;
    return _withinEdits(heard, script, allowed) ? _fuzzyMatch : null;
  }

  static bool _withinEdits(String a, String b, int allowed) {
    if ((a.length - b.length).abs() > allowed) return false;
    var row = List.generate(b.length + 1, (j) => j);
    for (int i = 1; i <= a.length; i++) {
      final next = List.filled(b.length + 1, i);
      for (int j = 1; j <= b.length; j++) {
        final change = a[i - 1] == b[j - 1] ? 0 : 1;
        next[j] = math.min(
          row[j - 1] + change,
          math.min(row[j], next[j - 1]) + 1,
        );
      }
      row = next;
    }
    return row[b.length] <= allowed;
  }

  static bool _sameWords(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static const Map<String, String> _plainLetters = {
    'ā': 'a', 'ī': 'i', 'ū': 'u', 'ṃ': 'm', 'ṁ': 'm', 'ṅ': 'n', 'ñ': 'n', //
    'ṇ': 'n', 'ṭ': 't', 'ḍ': 'd', 'ḷ': 'l', 'á': 'a', 'é': 'e', 'è': 'e',
    'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ö': 'o', 'ç': 'c',
  };

  /// Lowercase, no punctuation, and Pali diacritics as plain letters.
  static String normalize(String word) => word
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '')
      .split('')
      .map((c) => _plainLetters[c] ?? c)
      .join();
}

enum _Step { none, match, mismatch, joinHeard, joinScript, extraHeard, gap }

class _Match {
  _Match(this.heard, this.script, {int? first}) : first = first ?? script;

  final int heard;
  final int script;

  /// First script word covered (differs only when two were heard as one).
  final int first;
}
