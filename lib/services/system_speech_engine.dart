import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'speech_engine.dart';

/// Online/System implementation of the SpeechEngine using Apple/Google native STT.
class SystemSpeechEngine implements SpeechEngine {
  final SpeechToText _speechToText = SpeechToText();

  bool _isAvailable = false;
  bool _isListeningRequested = false;

  String _currentLanguage = 'en-US';

  @override
  bool get isListening => _speechToText.isListening;

  @override
  bool get isAvailable => _isAvailable;

  @override
  double get soundLevel => 0.0; // Can be added via onSoundLevelChange if supported

  @override
  Function(String transcript)? onSpeechResult;

  @override
  Function(double soundLevel)? onSoundLevelChange;

  @override
  Future<bool> initialize({String language = 'en-US'}) async {
    if (_isAvailable) return true;
    _currentLanguage = _mapLanguageToSystem(language);

    try {
      _isAvailable = await _speechToText.initialize(
        onStatus: _onStatusChange,
        onError: _onError,
      );
    } catch (e) {
      if (kDebugMode) print('System STT init error: $e');
      _isAvailable = false;
    }

    return _isAvailable;
  }

  /// Maps internal lang codes (like 'en-us') to standard BCP-47 codes if needed.
  String _mapLanguageToSystem(String lang) {
    // Basic mapping if needed, e.g., 'en-us' to 'en_US'
    final parts = lang.split('-');
    if (parts.length == 2) {
      return '${parts[0].toLowerCase()}_${parts[1].toUpperCase()}';
    }
    return lang;
  }

  @override
  Future<void> startListening({String language = 'en-us'}) async {
    _currentLanguage = _mapLanguageToSystem(language);
    _isListeningRequested = true;

    if (!_isAvailable) {
      bool ok = await initialize(language: _currentLanguage);
      if (!ok) return;
    }

    _startListenInternal();
  }

  String _sessionAccumulatedWords = "";

  void _startListenInternal() {
    if (!_isAvailable || !_isListeningRequested) return;

    if (!_speechToText.isListening) {
      _speechToText.listen(
        onResult: (result) {
          if (result.recognizedWords.isNotEmpty) {
            String fullTranscript = _sessionAccumulatedWords.isEmpty
                ? result.recognizedWords
                : '$_sessionAccumulatedWords ${result.recognizedWords}';

            _emitRecognizedWords(fullTranscript);

            // If the recognizer considers this utterance finalized, save it to the accumulator
            if (result.finalResult) {
              _sessionAccumulatedWords = fullTranscript;
            }
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: _currentLanguage,
          cancelOnError: false,
          partialResults: true,
          listenMode: ListenMode.dictation,
          onDevice:
              Platform.isIOS, // iOS needs this for >60s. Android can use cloud.
        ),
      );
    }
  }

  void _onStatusChange(String status) {
    if (kDebugMode) print('System STT Status: $status');

    // Apple/Google will automatically stop listening after a pause or time limit.
    // We must forcefully restart it if the user still wants to listen.
    if ((status == 'done' || status == 'notListening') &&
        _isListeningRequested) {
      // If we restart, we need to ensure the LAST partial result is saved into the accumulator
      // in case result.finalResult was never true. We don't have access to the last partial here easily,
      // but if finalResult triggered, it's already saved.

      Future.delayed(const Duration(milliseconds: 200), () {
        if (_isListeningRequested) {
          _startListenInternal();
        }
      });
    }
  }

  void _onError(dynamic error) {
    if (kDebugMode) print('System STT Error: $error');

    if (_isListeningRequested) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (_isListeningRequested) {
          _startListenInternal();
        }
      });
    }
  }

  void _emitRecognizedWords(String text) {
    final spokenWords = text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    if (spokenWords.isEmpty) return;

    // We only need the last few words for matching lookahead and UI display
    final last15 = spokenWords.length > 15
        ? spokenWords.sublist(spokenWords.length - 15)
        : spokenWords;

    // Update the accumulator to only keep the last 15 words so it doesn't grow infinitely
    if (_sessionAccumulatedWords.isNotEmpty) {
      final accWords = _sessionAccumulatedWords.trim().split(RegExp(r'\s+'));
      if (accWords.length > 20) {
        _sessionAccumulatedWords = accWords
            .sublist(accWords.length - 20)
            .join(' ');
      }
    }

    onSpeechResult?.call(last15.join(' '));
  }

  @override
  Future<void> stopListening() async {
    _isListeningRequested = false;
    _sessionAccumulatedWords = "";
    await _speechToText.stop();
  }
}
