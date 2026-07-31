import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

/// Abstract interface for any Speech-To-Text engine.
abstract class SpeechEngine {
  bool get isListening;
  bool get isAvailable;
  double get soundLevel;

  Function(String transcript)? onSpeechResult;
  Function(double soundLevel)? onSoundLevelChange;

  Future<bool> initialize({String language = 'en-us', String? biasString});
  Future<void> startListening({String language = 'en-us', String? biasString});
  Future<void> stopListening();
}

/// Offline Vosk implementation of the SpeechEngine.
class VoskSpeechEngine implements SpeechEngine {
  late final VoskFlutterPlugin _vosk;
  bool _isUnsupported = false;

  Model? _model;
  Recognizer? _recognizer;
  dynamic _voskSpeechService;

  bool _isAvailable = false;
  bool _isListening = false;

  VoskSpeechEngine() {
    if (Platform.isIOS) {
      _isUnsupported = true;
    } else {
      try {
        _vosk = VoskFlutterPlugin.instance();
      } catch (e) {
        _isUnsupported = true;
      }
    }
  }

  @override
  bool get isListening => _isListening;

  @override
  bool get isAvailable => _isAvailable;

  @override
  double get soundLevel => 0.0; // Vosk doesn't provide sound level directly

  @override
  Function(String transcript)? onSpeechResult;

  @override
  Function(double soundLevel)? onSoundLevelChange;

  @override
  Future<bool> initialize({
    String language = 'en-us',
    String? biasString,
  }) async {
    if (_isUnsupported) {
      print('Vosk is not supported on this platform.');
      _isAvailable = false;
      return false;
    }
    if (_isAvailable) return true;

    try {
      try {
        final status = await Permission.microphone.status;
        if (!status.isGranted) {
          await Permission.microphone.request();
        }
      } catch (e) {
        if (kDebugMode) print('Vosk mic permission notice: $e');
      }

      // Load offline model from assets
      String modelPath = await ModelLoader().loadFromAssets(
        'assets/models/vosk-model-small-$language.zip',
      );

      // Find the exact directory containing am/final.mdl by searching the parent extraction directory
      final expectedPath = modelPath;
      final parentDir = Directory(expectedPath).parent;

      if (parentDir.existsSync()) {
        for (final entity in parentDir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('final.mdl')) {
            final actualModelRoot = Directory(entity.parent.parent.path);

            if (actualModelRoot.path != expectedPath) {
              // Rename the unzipped folder to match expectedPath.
              try {
                if (Directory(expectedPath).existsSync()) {
                  Directory(expectedPath).deleteSync(recursive: true);
                }
                actualModelRoot.renameSync(expectedPath);
              } catch (e) {
                if (kDebugMode) print('Vosk rename error: $e');
                modelPath = actualModelRoot.path;
              }
            }
            break;
          }
        }
      }

      if (kDebugMode) print('Vosk model path resolved: $modelPath');
      _model = await _vosk.createModel(modelPath);

      List<String>? grammar;
      if (biasString != null && biasString.isNotEmpty) {
        grammar = biasString
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toSet()
            .toList();
        grammar.add('[unk]');
      }

      _recognizer = await _vosk.createRecognizer(
        model: _model!,
        sampleRate: 16000,
        grammar: grammar,
      );

      try {
        _voskSpeechService = await _vosk.initSpeechService(_recognizer!);
      } catch (e) {
        if (e.toString().contains('SpeechService instance already exist')) {
          if (kDebugMode) {
            print('Vosk: Cleaning up old SpeechService from previous run.');
          }
          try {
            await const MethodChannel(
              'vosk_flutter',
            ).invokeMethod('speechService.destroy');
            _voskSpeechService = await _vosk.initSpeechService(_recognizer!);
          } catch (retryError) {
            if (kDebugMode) print('Vosk init retry error: $retryError');
            _isAvailable = false;
            return false;
          }
        } else {
          rethrow;
        }
      }

      _voskSpeechService.onPartial().listen((partialJson) {
        try {
          final Map<String, dynamic> data = jsonDecode(partialJson as String);
          final String partial = data['partial'] ?? '';
          if (partial.trim().isNotEmpty) {
            _emitRecognizedWords(partial);
          }
        } catch (_) {}
      });

      _voskSpeechService.onResult().listen((resultJson) {
        try {
          final Map<String, dynamic> data = jsonDecode(resultJson as String);
          final String text = data['text'] ?? '';
          if (text.trim().isNotEmpty) {
            _emitRecognizedWords(text);
          }
        } catch (_) {}
      });

      _isAvailable = true;
    } catch (e) {
      if (kDebugMode) print('Vosk init error: $e');
      _isAvailable = false;
    }

    return _isAvailable;
  }

  @override
  Future<void> startListening({
    String language = 'en-us',
    String? biasString,
  }) async {
    if (!_isAvailable) {
      bool ok = await initialize(language: language, biasString: biasString);
      if (!ok) return;
    }

    if (_isListening) return;

    try {
      await _voskSpeechService?.start();
      _isListening = true;
    } catch (e) {
      if (kDebugMode) print('Vosk start listening error: $e');
      _isListening = false;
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

    final last5 = spokenWords.length > 5
        ? spokenWords.sublist(spokenWords.length - 5)
        : spokenWords;

    onSpeechResult?.call(last5.join(' '));
  }

  @override
  Future<void> stopListening() async {
    _isListening = false;
    try {
      await _voskSpeechService?.stop();
    } catch (_) {}
  }
}
