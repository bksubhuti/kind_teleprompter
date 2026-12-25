enum VoiceCommand { start, stop, pause, resume }

/// Finds "loving kindness start / stop / pause / resume" in live transcripts.
///
/// Engines re-send an utterance while revising it, so each spoken command is
/// reported once, but the same command can be given again later.
class VoiceCommandDetector {
  static const Map<String, VoiceCommand> _words = {
    'start': VoiceCommand.start,
    'started': VoiceCommand.start,
    'stop': VoiceCommand.stop,
    'stopped': VoiceCommand.stop,
    'pause': VoiceCommand.pause,
    'resume': VoiceCommand.resume,
    // Common mishearings of "pause"
    'paused': VoiceCommand.pause,
    'pose': VoiceCommand.pause,
    'paws': VoiceCommand.pause,
    'posts': VoiceCommand.pause,
    'force': VoiceCommand.pause,
  };

  int _from = 0; // Words before this have already been acted on.
  int _length = 0;
  VoiceCommand? _last; // The command that ended at [_from].
  String? _lastFinal;

  /// Feeds the full transcript of the current utterance. Returns a command the
  /// first time it is heard.
  VoiceCommand? update(String transcript, {bool isFinal = false}) {
    final text = transcript
        .toLowerCase()
        .replaceAll(RegExp(r'loving\s*-?\s*kindness'), 'loving kindness')
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), '')
        .trim();
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final heard = words.toList();

    // Some engines deliver the final result twice.
    final repeated = _lastFinal != null && _lastFinal == text;
    _lastFinal = null;
    if (repeated && heard.length >= 3) return null;

    // Some engines start over after a pause without a final result.
    if (heard.isNotEmpty && heard.length <= _length ~/ 2) reset();
    if (heard.isNotEmpty) _length = heard.length;

    VoiceCommand? found;
    for (int i = heard.length - 1; i >= 2 && i >= _from - 1; i--) {
      final command = _words[heard[i]];
      if (command == null ||
          heard[i - 1] != 'kindness' ||
          heard[i - 2] != 'loving') {
        continue;
      }
      // Already done, unless the engine changed its mind about the word.
      if (i == _from - 1 && (_last == null || command == _last)) break;
      found = command;
      _last = command;
      _from = i + 1;
      break;
    }

    if (isFinal) {
      reset();
      _lastFinal = text;
    }
    return found;
  }

  void reset() {
    _from = 0;
    _length = 0;
    _last = null;
    _lastFinal = null;
  }
}
