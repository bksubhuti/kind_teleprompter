/// Prepares the script as hints for the speech engines.
class SpeechVocabulary {
  static const List<String> commands = [
    'loving kindness start',
    'loving kindness stop',
    'loving kindness pause',
    'loving kindness resume',
  ];

  /// Sentences from [script] plus each separate word and the voice commands.
  /// Whole sentences teach the engine which words follow each other.
  static List<String> phrases(String script) {
    final spoken = script
        .replaceAll(RegExp(r'\[[^\]]*\]'), '\n')
        .replaceAll('’', "'")
        .toLowerCase();
    final result = <String>{};
    final words = <String>{};
    for (final sentence in spoken.split(RegExp(r'[\n.!?;:]+'))) {
      final list = sentence
          .split(RegExp(r"[^\p{L}\p{M}\p{N}']+", unicode: true))
          .map((w) => w.replaceAll(RegExp(r"^'+|'+$"), ''))
          .where((w) => w.isNotEmpty)
          .toList();
      if (list.isEmpty) continue;
      result.add(list.join(' '));
      words.addAll(list);
    }
    return [...commands, ...result, ...words.difference(result)];
  }

  /// Apple recommends at most 100 hints, so keep the longest words, which are
  /// usually the unusual ones.
  static List<String> appleHints(List<String> phrases) {
    final words =
        phrases
            .expand((p) => p.split(' '))
            .where((w) => w.length >= 5)
            .toSet()
            .toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    return [...commands, ...words.take(100 - commands.length)];
  }
}
