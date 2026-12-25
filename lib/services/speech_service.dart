import 'dart:io';
import 'package:flutter/foundation.dart';
import 'speech_engine.dart';
import 'system_speech_engine.dart';

class SpeechService {
  late final SpeechEngine _engine;

  /// Receives the whole transcript of the current utterance, for tracking.
  void Function(String transcript, bool isFinal)? onTranscript;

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

    _engine.onSpeechResult = (transcript, isFinal) {
      onTranscript?.call(transcript, isFinal);

      // The last few words, for display and voice commands
      final words = transcript
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty && w != '[unk]')
          .toList();
      if (words.isEmpty) return;
      final keep = Platform.isAndroid ? 5 : 15;
      recognizedTextNotifier.value = words
          .skip(words.length > keep ? words.length - keep : 0)
          .join(' ');
    };
    _engine.onSoundLevelChange = (level) {
      soundLevelNotifier.value = level;
    };
  }

  Future<bool> initialize({
    String language = 'en-us',
    List<String> phrases = const [],
  }) async {
    return await _engine.initialize(language: language, phrases: phrases);
  }

  Future<void> startListening({
    String language = 'en-us',
    List<String> phrases = const [],
  }) async {
    await _engine.startListening(language: language, phrases: phrases);
  }

  Future<void> stopListening() async {
    await _engine.stopListening();
  }
}
