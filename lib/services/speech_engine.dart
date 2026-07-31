import 'dart:async';

/// Abstract interface for any Speech-To-Text engine.
abstract class SpeechEngine {
  bool get isListening;
  bool get isAvailable;
  double get soundLevel;

  Function(String transcript)? onSpeechResult;
  Function(double soundLevel)? onSoundLevelChange;

  Future<bool> initialize({String language = 'en-us'});
  Future<void> startListening({String language = 'en-us'});
  Future<void> stopListening();
}
