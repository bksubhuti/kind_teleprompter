import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:vosk_flutter/vosk_flutter.dart';
import 'speech_engine.dart';

/// Offline implementation of the SpeechEngine using Vosk.
class VoskSpeechEngine implements SpeechEngine {
  final VoskFlutterPlugin _vosk = VoskFlutterPlugin.instance();

  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _speechService;

  bool _isAvailable = false;
  bool _isListening = false;
  String _currentLanguage = 'en-us';

  @override
  bool get isListening => _isListening;

  @override
  bool get isAvailable => _isAvailable;

  @override
  double get soundLevel => 0.0; // Vosk doesn't provide sound levels directly

  @override
  Function(String transcript)? onSpeechResult;

  @override
  Function(double soundLevel)? onSoundLevelChange;

  @override
  Future<bool> initialize({String language = 'en-us'}) async {
    if (_isAvailable && _currentLanguage == language) return true;
    _currentLanguage = language;

    try {
      // Ensure model exists in assets
      final modelPath = await ModelLoader().loadFromAssets(
        'assets/models/vosk-model-small-$language.zip',
      );

      _model = await _vosk.createModel(modelPath);
      _recognizer = await _vosk.createRecognizer(
        model: _model!,
        sampleRate: 16000,
      );

      _speechService = await _vosk.initSpeechService(_recognizer!);

      _speechService!.onPartial().listen((event) {
        if (onSpeechResult != null) {
          try {
            final json = jsonDecode(event);
            if (json['partial'] != null) {
              onSpeechResult!(json['partial']);
            }
          } catch (e) {
            // Ignore parse errors
          }
        }
      });

      _speechService!.onResult().listen((event) {
        if (onSpeechResult != null) {
          try {
            final json = jsonDecode(event);
            if (json['text'] != null) {
              onSpeechResult!(json['text']);
            }
          } catch (e) {
            // Ignore parse errors
          }
        }
      });

      _isAvailable = true;
    } catch (e) {
      if (kDebugMode) print('Vosk initialization error: $e');
      _isAvailable = false;
    }

    return _isAvailable;
  }

  @override
  Future<void> startListening({
    String language = 'en-us',
    List<String> biasingStrings = const [],
  }) async {
    if (!_isAvailable || _speechService == null) {
      await initialize(language: language);
    }

    if (_isAvailable && _speechService != null && !_isListening) {
      try {
        await _speechService!.start();
        _isListening = true;
      } catch (e) {
        if (kDebugMode) print('Vosk start listening error: $e');
      }
    }
  }

  @override
  Future<void> stopListening() async {
    if (_isListening && _speechService != null) {
      try {
        await _speechService!.stop();
      } catch (e) {
        if (kDebugMode) print('Vosk stop listening error: $e');
      } finally {
        _isListening = false;
      }
    }
  }
}
