/// Represents a single word in the teleprompter script.
/// Mirrors the VoicePrompter open-source ScriptWord structure.
///
/// Each word carries:
/// - [word]  — the original display text (with punctuation)
/// - [clean] — lowercase, punctuation-stripped, for speech matching
/// - [skip]  — true for line-break tokens, bracket content, emojis
/// - [paragraphIndex] — which paragraph (0-based) this word belongs to
class ScriptWord {
  final String word;
  final String clean;
  final bool skip;
  final bool isBreak;
  final int paragraphIndex;

  const ScriptWord({
    required this.word,
    required this.clean,
    this.skip = false,
    this.isBreak = false,
    this.paragraphIndex = 0,
  });

  /// Parse raw script text into a list of [ScriptWord].
  ///
  /// Paragraph breaks (blank lines or newlines) become skip tokens so the
  /// word-pointer can jump past them without matching.
  static List<ScriptWord> parseScript(String text) {
    final List<ScriptWord> words = [];
    // Split into paragraphs by one or more newlines
    final paragraphs = text.split(RegExp(r'\n'));
    int paragraphIndex = 0;
    bool inBracket = false;

    for (int p = 0; p < paragraphs.length; p++) {
      final line = paragraphs[p].trim();

      if (line.isEmpty) {
        // Blank line → paragraph separator (skip token)
        words.add(
          ScriptWord(
            word: '',
            clean: '',
            skip: true,
            isBreak: true,
            paragraphIndex: paragraphIndex,
          ),
        );
        paragraphIndex++;
        continue;
      }

      final rawWords = line.split(RegExp(r'\s+'));

      for (final w in rawWords) {
        if (w.isEmpty) continue;

        // Track bracket state [stage directions]
        if (w.contains('[')) inBracket = true;
        final shouldSkip =
            inBracket ||
            RegExp(r'[\u{1F300}-\u{1F9FF}]', unicode: true).hasMatch(w);
        if (w.contains(']')) inBracket = false;

        // Clean for matching: strip all non-letter/non-mark/non-digit, lowercase
        final cleanWord = w
            .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '')
            .toLowerCase();

        words.add(
          ScriptWord(
            word: w,
            clean: cleanWord,
            skip: shouldSkip || cleanWord.isEmpty,
            paragraphIndex: paragraphIndex,
          ),
        );
      }

      // Add a line break after every non-empty line (except the last one)
      if (p < paragraphs.length - 1) {
        words.add(
          ScriptWord(
            word: '',
            clean: '',
            skip: true,
            isBreak: true,
            paragraphIndex: paragraphIndex,
          ),
        );
        paragraphIndex++;
      }
    }

    return words;
  }
}
