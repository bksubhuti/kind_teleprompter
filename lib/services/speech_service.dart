import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/script_word.dart';
import 'speech_engine.dart';
import 'system_speech_engine.dart';

class SpeechService {
  late final SpeechEngine _engine;
  String _lastMatchedWord = '';
  int? lastMatchedWordIndex;

  bool get isListening => _engine.isListening;
  bool get isAvailable => _engine.isAvailable;
  double get soundLevel => _engine.soundLevel;

  final ValueNotifier<String> recognizedTextNotifier = ValueNotifier('');
  final ValueNotifier<double> soundLevelNotifier = ValueNotifier(0.0);

  SpeechService() {
    if (!Platform.isAndroid) {
      _engine = SystemSpeechEngine();
    } else {
      _engine = VoskSpeechEngine();
    }

    _engine.onSpeechResult = (transcript) {
      recognizedTextNotifier.value = transcript;
    };
    _engine.onSoundLevelChange = (level) {
      soundLevelNotifier.value = level;
    };
  }

  Future<bool> initialize({String language = 'en-us'}) async {
    return await _engine.initialize(language: language);
  }

  Future<void> startListening({
    String language = 'en-us',
    String? biasString,
  }) async {
    await _engine.startListening(language: language, biasString: biasString);
  }

  Future<void> stopListening() async {
    _lastMatchedWord = '';
    lastMatchedWordIndex = null;
    await _engine.stopListening();
  }

  // ─── Word-Level Matching (VoicePrompter Algorithm) ─────────────────
  // Acknowledgment: The core logic of this voice-tracking lookahead
  // algorithm is heavily inspired by kosuvorov's VoicePrompter:
  // https://github.com/kosuvorov/VoicePrompter
  // Enhancements added by Bhante Subhuti

  /// Match spoken words against script words, with strict accuracy requirements.
  int matchWords(
    List<String> spokenWords,
    List<ScriptWord> scriptWords,
    int currentIndex,
    int lookahead,
    int matchStrictness,
  ) {
    if (currentIndex >= scriptWords.length) return currentIndex;
    if (spokenWords.isEmpty) return currentIndex;

    final spokenClean = <String>[];
    for (final w in spokenWords) {
      final clean = w
          .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '')
          .toLowerCase();
      if (clean.isNotEmpty) {
        spokenClean.add(clean);
      }
    }

    if (spokenClean.isEmpty) return currentIndex;

    // Priority 0: Exact Next Word Match
    // Only match against the LAST spoken word (not the full Vosk buffer which accumulates old words)
    int nextValidIdx = currentIndex;
    while (nextValidIdx < scriptWords.length &&
        scriptWords[nextValidIdx].skip) {
      nextValidIdx++;
    }

    if (nextValidIdx < scriptWords.length && spokenClean.isNotEmpty) {
      final expectedNextWord = scriptWords[nextValidIdx].clean;
      final lastSpoken = spokenClean.last;
      // Only advance if the user JUST said this word (it's the last word in the partial)
      // AND it's not a trivial stop word (to prevent false positives)
      final trivialWords = {
        'the',
        'a',
        'an',
        'and',
        'or',
        'but',
        'in',
        'on',
        'at',
        'to',
        'for',
        'of',
        'with',
        'by',
        'is',
        'are',
        'was',
        'were',
        'am',
        'i',
        'you',
        'he',
        'she',
        'it',
        'we',
        'they',
        'this',
        'that',
      };
      if (lastSpoken == expectedNextWord &&
          !trivialWords.contains(expectedNextWord)) {
        _lastMatchedWord = expectedNextWord;
        lastMatchedWordIndex = nextValidIdx;
        int advanced = nextValidIdx + 1;
        while (advanced < scriptWords.length && scriptWords[advanced].skip) {
          advanced++;
        }
        return advanced < scriptWords.length ? advanced : nextValidIdx + 1;
      }
    }

    final stopWords = {
      'the',
      'a',
      'an',
      'and',
      'or',
      'but',
      'in',
      'on',
      'at',
      'to',
      'for',
      'of',
      'with',
      'by',
      'is',
      'are',
      'was',
      'were',
      'am',
      'i',
      'you',
      'he',
      'she',
      'it',
      'we',
      'they',
      'this',
      'that',
      'these',
      'those',
    };

    int? isMatch(int scriptIdx, {int strictnessOverride = 0}) {
      final candidateWord = scriptWords[scriptIdx].clean;
      if (!spokenClean.contains(candidateWord)) return null;

      if (spokenClean.length == 1) {
        return !stopWords.contains(candidateWord) ? scriptIdx : null;
      }

      // For multi-word matching, only count NON-stop-words toward the match.
      // Stop words like "you", "to", "the" appear everywhere and cause
      // false-positive jumps (e.g., Vosk hears "you to" for "YouTube",
      // which falsely matches "allows you to" further ahead).
      int substantiveMatchCount = 0;
      int totalMatchCount = 0;
      int sIdx = scriptIdx;
      int validWordsChecked = 0;
      int maxCheck = spokenClean.length + 2;
      Set<String> spokenRemaining = Set.from(spokenClean);
      int lastMatchedIdx = scriptIdx;

      int gap = 0;

      while (sIdx < scriptWords.length && validWordsChecked < maxCheck) {
        if (scriptWords[sIdx].skip) {
          sIdx++;
          continue;
        }

        final w = scriptWords[sIdx].clean;
        if (spokenRemaining.contains(w)) {
          totalMatchCount++;
          lastMatchedIdx = sIdx;
          if (!stopWords.contains(w)) {
            substantiveMatchCount++;
          }
          spokenRemaining.remove(w);
          gap = 0; // reset gap on match
        } else {
          gap++;
          if (gap > 2)
            break; // if 3 consecutive words don't match, stop looking forward
        }

        sIdx++;
        validWordsChecked++;
      }

      final required = strictnessOverride > 0
          ? strictnessOverride
          : matchStrictness;

      // Must have at least 1 non-stop-word match, AND meet the strictness threshold
      // (using substantive count so pure stop-word matches like "you to" are rejected)
      if (substantiveMatchCount >= 1 && totalMatchCount >= required) {
        return lastMatchedIdx;
      }
      return null;
    }

    int? searchRange(
      int start,
      int end,
      bool isBackward, {
      int strictnessOverride = 0,
    }) {
      int actualStart = start.clamp(0, scriptWords.length - 1);
      int actualEnd = end.clamp(0, scriptWords.length - 1);

      if (isBackward) {
        for (int i = actualStart; i >= actualEnd; i--) {
          if (scriptWords[i].skip) continue;
          final matchEndIdx = isMatch(
            i,
            strictnessOverride: strictnessOverride,
          );
          if (matchEndIdx != null) return matchEndIdx;
        }
      } else {
        for (int i = actualStart; i <= actualEnd; i++) {
          if (scriptWords[i].skip) continue;
          final matchEndIdx = isMatch(
            i,
            strictnessOverride: strictnessOverride,
          );
          if (matchEndIdx != null) {
            if (scriptWords[i].clean == _lastMatchedWord && i == currentIndex) {
              continue; // Prevent getting stuck
            }
            return matchEndIdx;
          }
        }
      }
      return null;
    }

    // Priority 1: Near Future (Forward 'lookahead' words)
    int? matchedIdx = searchRange(
      currentIndex,
      currentIndex + lookahead,
      false,
    );

    // Priority 2: Far Future (Extended forward up to double 'lookahead')
    // Use stricter matching for far-future — require more context words
    // to prevent jumping far ahead on flimsy evidence.
    matchedIdx ??= searchRange(
      currentIndex + lookahead + 1,
      currentIndex + (lookahead * 2),
      false,
      strictnessOverride: matchStrictness + 1,
    );

    if (matchedIdx != null) {
      _lastMatchedWord = scriptWords[matchedIdx].clean;
      lastMatchedWordIndex = matchedIdx;
      final newIndex = matchedIdx + 1;

      int advanced = newIndex;
      while (advanced < scriptWords.length && scriptWords[advanced].skip) {
        advanced++;
      }
      return advanced < scriptWords.length ? advanced : newIndex;
    }

    return currentIndex;
  }

  void resetMatchState() {
    _lastMatchedWord = '';
    lastMatchedWordIndex = null;
  }
}
