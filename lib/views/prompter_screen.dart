import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:simple_pip_mode/simple_pip.dart';
import 'package:simple_pip_mode/pip_widget.dart';
import 'dart:io';
import '../pip/ios_pip.dart';
import '../models/script.dart';
import '../models/script_word.dart';
import '../models/prompter_settings.dart';
import '../services/storage_service.dart';
import '../services/speech_service.dart';
import '../services/external_mic_service.dart';
import '../widgets/control_bar.dart';
import '../widgets/speech_indicator.dart';

class PrompterScreen extends StatefulWidget {
  final Script script;

  const PrompterScreen({super.key, required this.script});

  @override
  State<PrompterScreen> createState() => _PrompterScreenState();
}

class _PrompterScreenState extends State<PrompterScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _activeWordKey = GlobalKey();
  SpeechService _speechService = SpeechService();
  final ExternalMicService _externalMicService = ExternalMicService();

  late PrompterSettings _settings;
  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isVoiceActivated = true;
  bool _isMirrored = false;
  double _fontSize = 24.0;
  double _scrollSpeed = 30.0;
  double _opacity = 0.9;
  double _scrollAlignment = 0.3; // Defaults to 30% from the top
  double? _lastScreenHeight; // To detect PiP transitions

  Timer? _scrollTimer;

  // Word-level tracking (VoicePrompter approach)
  List<ScriptWord> _scriptWords = [];
  List<String> _paragraphs = []; // For display grouping
  int _currentWordIndex = 0;
  String _recognizedText = '';
  double _soundLevel = 0.0;

  // Camera tracking
  List<CameraDescription> _cameras = [];
  CameraController? _cameraController;
  int _selectedCameraIdx = 1; // Default to front camera
  bool _isRecording = false;
  bool _isRecordingPaused = false;
  bool _hasExternalMic = false;
  String? _externalMicName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettingsAndInit();
    _initExternalMicDetection();

    _scrollController.addListener(() {
      if (Platform.isIOS) {
        if (_scrollController.hasClients &&
            _scrollController.position.maxScrollExtent > 0) {
          double progress =
              _scrollController.offset /
              _scrollController.position.maxScrollExtent;
          IOSPip.updateProgress(progress);
        }
      }
    });
  }

  void _initExternalMicDetection() {
    _externalMicService.onStatusChanged = (hasMic, name) {
      if (mounted) {
        setState(() {
          _hasExternalMic = hasMic;
          _externalMicName = name;
        });
      }
    };
    _externalMicService.startPolling();
  }

  void _parseScript() {
    _scriptWords = ScriptWord.parseScript(widget.script.content);

    // Build paragraph list for display
    final rawLines = widget.script.content.split('\n');
    _paragraphs = rawLines.where((l) => l.trim().isNotEmpty).toList();
    if (_paragraphs.isEmpty) {
      _paragraphs = [widget.script.content];
    }
  }

  Future<void> _loadSettingsAndInit() async {
    _settings = await StorageService.loadSettings();
    setState(() {
      _fontSize = _settings.fontSize;
      _scrollSpeed = _settings.scrollSpeed;
      _opacity = _settings.opacity;
      _isMirrored = _settings.isMirrored;
      _isVoiceActivated = _settings.isVoiceActivated;
      _scrollAlignment = _settings.scrollAlignment / 100.0;
    });

    _speechService = SpeechService(
      useSystemEngine: _settings.useSystemSttOnAndroid,
    );

    _parseScript();
    await _initCamera();
    await _initSpeech();

    setState(() {
      _isLoading = false;
    });

    if (_isVoiceActivated) {
      _startVoiceTracking();
    }
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isNotEmpty) {
        final targetDirection = _settings.cameraLensDirection == 'back'
            ? CameraLensDirection.back
            : CameraLensDirection.front;

        _selectedCameraIdx = _cameras.indexWhere(
          (c) => c.lensDirection == targetDirection,
        );
        if (_selectedCameraIdx == -1) _selectedCameraIdx = 0;

        await _setupCameraController(_cameras[_selectedCameraIdx]);
      }
    } catch (e) {
      debugPrint('Error init camera: $e');
    }
  }

  Future<void> _setupCameraController(CameraDescription camera) async {
    final oldController = _cameraController;
    if (oldController != null) {
      _cameraController = null;
      await oldController.dispose();
    }

    ResolutionPreset res;
    switch (_settings.cameraResolution) {
      case 'low':
        res = ResolutionPreset.low;
        break;
      case 'medium':
        res = ResolutionPreset.medium;
        break;
      case 'max':
        res = ResolutionPreset.max;
        break;
      default:
        res = ResolutionPreset.high;
        break;
    }

    Future<CameraController> initController(ResolutionPreset preset) async {
      final controller = CameraController(
        camera,
        preset,
        enableAudio: _settings.cameraEnableAudio, // Use the setting
      );
      await controller.initialize();
      return controller;
    }

    try {
      _cameraController = await initController(res);
    } catch (e) {
      debugPrint('Error init camera controller at $res: $e');
      // Fallback if the device hardware rejects the surface combination (very common on some Androids when mixing Video+Audio+High Res)
      try {
        debugPrint('Falling back to medium resolution...');
        _cameraController = await initController(ResolutionPreset.medium);
      } catch (e2) {
        debugPrint('Error init camera controller at medium: $e2');
        try {
          debugPrint('Falling back to low resolution...');
          _cameraController = await initController(ResolutionPreset.low);
        } catch (e3) {
          debugPrint('Fatal error initializing camera: $e3');
        }
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.isEmpty || _isRecording) return;
    _selectedCameraIdx = (_selectedCameraIdx + 1) % _cameras.length;
    await _setupCameraController(_cameras[_selectedCameraIdx]);
  }

  Future<void> _toggleRecording() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    if (_isRecording) {
      // Stop recording
      try {
        final XFile file = await controller.stopVideoRecording();
        setState(() {
          _isRecording = false;
          _isRecordingPaused = false;
        });

        if (!mounted) return;

        final bool? shouldSave = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Recording Stopped'),
            content: const Text(
              'Do you want to save or delete this recording?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save'),
              ),
            ],
          ),
        );

        if (shouldSave == true) {
          // Save to gallery with a specific album name
          bool? success = await GallerySaver.saveVideo(
            file.path,
            albumName: 'PrompterApp',
          );

          // Backup: Save directly to the public Downloads folder so it's super easy to find
          String? backupPath;
          try {
            final downloadDir = Directory('/storage/emulated/0/Download');
            if (downloadDir.existsSync()) {
              final fileName =
                  'Prompter_Video_${DateTime.now().millisecondsSinceEpoch}.mp4';
              final newFile = File('${downloadDir.path}/$fileName');
              await File(file.path).copy(newFile.path);
              backupPath = newFile.path;
            }
          } catch (e) {
            debugPrint('Backup save failed: $e');
          }

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success == true
                      ? 'Saved to Gallery & Downloads!\n$backupPath'
                      : 'Saved to Downloads folder!\n$backupPath',
                ),
                duration: const Duration(seconds: 5),
              ),
            );
          }
        } else {
          // Delete
          try {
            await File(file.path).delete();
          } catch (e) {
            debugPrint('Error deleting discarded file: $e');
          }
        }
      } catch (e) {
        debugPrint('Error stopping recording: $e');
      }
    } else {
      // Start recording
      try {
        await controller.startVideoRecording();
        setState(() {
          _isRecording = true;
          _isRecordingPaused = false;
        });
      } catch (e) {
        debugPrint('Error starting recording: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to start recording: $e')),
          );
        }
      }
    }
  }

  Future<void> _togglePauseRecording() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || !_isRecording)
      return;

    try {
      if (_isRecordingPaused) {
        await controller.resumeVideoRecording();
        setState(() => _isRecordingPaused = false);
      } else {
        await controller.pauseVideoRecording();
        setState(() => _isRecordingPaused = true);
      }
    } catch (e) {
      debugPrint('Error pausing/resuming recording: $e');
    }
  }

  Future<void> _initSpeech() async {
    await _speechService.initialize(language: _settings.speechLanguage);

    _speechService.onSpeechResult = (transcript) {
      if (!mounted) return;

      setState(() {
        _recognizedText = transcript;
      });

      // Parse spoken words
      final spokenWords = transcript
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      // We only pass the last N words (based on lookahead setting) to the algorithm
      // to keep it strict, even though the UI displays up to 15 words.
      final lookahead = _settings.lookaheadWords;
      final matchWordsList = spokenWords.length > lookahead
          ? spokenWords.sublist(spokenWords.length - lookahead)
          : spokenWords;

      // Word-level matching (VoicePrompter algorithm)
      final newIndex = _speechService.matchWords(
        matchWordsList,
        _scriptWords,
        _currentWordIndex,
        lookahead,
        _settings.matchStrictness,
      );

      // Only move FORWARD, never backward — prevents flickering
      if (newIndex > _currentWordIndex) {
        setState(() {
          _currentWordIndex = newIndex;
        });
        _scrollToCurrentWord();
      }
    };

    _speechService.onSoundLevelChange = (level) {
      if (mounted) {
        setState(() {
          _soundLevel = level;
        });
      }
    };
  }

  void _startVoiceTracking() {
    _pauseAutoScroll();
    _speechService.startListening(language: _settings.speechLanguage);
  }

  void _stopVoiceTracking() {
    _speechService.stopListening();
  }

  void _scrollToCurrentWord({bool force = false}) {
    if (_scriptWords.isEmpty) return;
    if (_currentWordIndex >= _scriptWords.length) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _activeWordKey.currentContext;
      if (ctx != null) {
        if (!force) {
          try {
            final RenderBox box = ctx.findRenderObject() as RenderBox;
            final Offset position = box.localToGlobal(Offset.zero);
            final double screenY = position.dy;
            final double screenHeight = MediaQuery.of(ctx).size.height;

            final double currentAlignment = screenY / screenHeight;
            // Tighter Deadzone: if word is within 2% of the desired alignment, do not scroll
            if ((currentAlignment - _scrollAlignment).abs() < 0.02) {
              return;
            }
          } catch (_) {
            // Ignore render errors, just fall through to scroll
          }
        }

        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOut,
          alignment: _scrollAlignment, // Anchor the EXACT word dynamically
        );
      }
    });
  }

  void _startAutoScroll() {
    _scrollTimer?.cancel();
    setState(() => _isPlaying = true);

    _scrollTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!_scrollController.hasClients || !_isPlaying) {
        timer.cancel();
        return;
      }
      double step = (_scrollSpeed / 20.0);
      double target = _scrollController.offset + step;
      if (target >= _scrollController.position.maxScrollExtent) {
        timer.cancel();
        setState(() => _isPlaying = false);
      } else {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _pauseAutoScroll() {
    _scrollTimer?.cancel();
    setState(() => _isPlaying = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollTimer?.cancel();
    _speechService.stopListening();
    _externalMicService.dispose();
    _cameraController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Release camera for other apps (like Native Camera / Facebook) when entering PiP/Background
      _cameraController?.dispose();
      _cameraController = null;
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      // Re-initialize camera when coming back to the app
      if (_cameraController == null) {
        _initCamera();
      }
    }
  }

  /// Build a RichText widget for a paragraph with word-level highlighting.
  Widget _buildScriptWrap({bool isPip = false}) {
    List<Widget> children = [];

    final double actualFontSize = _fontSize;

    for (int idx = 0; idx < _scriptWords.length; idx++) {
      final sw = _scriptWords[idx];

      if (sw.isBreak) {
        children.add(const SizedBox(width: double.infinity, height: 24.0));
        continue;
      }

      Color color;
      FontWeight weight = FontWeight.normal;

      if (sw.skip) {
        color = Colors.grey;
      } else if (idx < _currentWordIndex) {
        color = Colors.grey;
      } else if (idx == _currentWordIndex) {
        color = Colors.yellow;
      } else {
        color = Colors.white;
      }

      Widget wordWidget = GestureDetector(
        onTapUp: (details) {
          final screenHeight = MediaQuery.of(context).size.height;
          final tapY = details.globalPosition.dy;
          setState(() {
            _currentWordIndex = idx;
            _speechService.resetMatchState();
          });
          _scrollToCurrentWord(force: true);
        },
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          style: TextStyle(
            fontSize: actualFontSize,
            color: color,
            fontWeight: weight,
            height: 1.5,
          ),
          child: Text('${sw.word} '),
        ),
      );

      if (idx == _currentWordIndex) {
        wordWidget = Container(key: _activeWordKey, child: wordWidget);
      }

      children.add(wordWidget);
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isLandscape = screenWidth > screenHeight;
    final horizontalPadding = isPip
        ? 10.0
        : (isLandscape ? screenWidth * 0.2 : 12.0);

    // If the screen height changes drastically (e.g., entering or exiting PiP), force a scroll
    if (_lastScreenHeight != null &&
        (_lastScreenHeight! - screenHeight).abs() > 100) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToCurrentWord(force: true);
      });
    }
    _lastScreenHeight = screenHeight;

    return SingleChildScrollView(
      controller: _scrollController,
      padding: EdgeInsets.only(
        left: horizontalPadding,
        right: horizontalPadding,
        top:
            screenHeight /
            2, // Dynamic padding so first line can reach the anchor even in PiP
        bottom:
            screenHeight, // Dynamic bottom padding so last line can reach the anchor
      ),
      child: Wrap(children: children),
    );
  }

  void _setPrompterMode(String mode) {
    if (mode == 'play') {
      if (_isVoiceActivated) {
        _stopVoiceTracking();
        setState(() => _isVoiceActivated = false);
      }
      if (!_isPlaying) {
        _startAutoScroll();
      }
    } else if (mode == 'voice') {
      if (_isPlaying) {
        _pauseAutoScroll();
      }
      if (!_isVoiceActivated) {
        setState(() => _isVoiceActivated = true);
        _startVoiceTracking();
      }
    } else {
      if (_isPlaying) {
        _pauseAutoScroll();
      }
      if (_isVoiceActivated) {
        _stopVoiceTracking();
        setState(() => _isVoiceActivated = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (Platform.isIOS) {
      return Builder(builder: (context) => _buildMainUI(context));
    }

    return PipWidget(
      pipChild: Builder(builder: (context) => _buildPipUI(context)),
      child: Builder(builder: (context) => _buildMainUI(context)),
    );
  }

  Widget _buildPipUI(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Container(
        color: Colors.black, // Solid black background for PiP
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..scale(_isMirrored ? -1.0 : 1.0, 1.0, 1.0),
          child: _buildScriptWrap(isPip: true),
        ),
      ),
    );
  }

  Widget _buildMainUI(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 0. Camera Background
          if (_cameraController != null &&
              _cameraController!.value.isInitialized)
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.cover,
                alignment: Alignment.center,
                child: SizedBox(
                  width:
                      MediaQuery.of(context).orientation == Orientation.portrait
                      ? (_cameraController!.value.previewSize?.height ?? 1080)
                      : (_cameraController!.value.previewSize?.width ?? 1920),
                  height:
                      MediaQuery.of(context).orientation == Orientation.portrait
                      ? (_cameraController!.value.previewSize?.width ?? 1920)
                      : (_cameraController!.value.previewSize?.height ?? 1080),
                  child: CameraPreview(_cameraController!),
                ),
              ),
            )
          else
            Positioned.fill(child: Container(color: Colors.black)),

          // 1. Teleprompter Text Canvas
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(1.0 - _opacity),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..scale(_isMirrored ? -1.0 : 1.0, 1.0, 1.0),
                child: _buildScriptWrap(isPip: false),
              ),
            ),
          ),

          // 2. Top Action Bar & Voice Indicator
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.black54,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 8),
                if (Platform.isIOS)
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(
                        Icons.picture_in_picture_alt,
                        color: Colors.white,
                      ),
                      onPressed: () {
                        IOSPip.updateText(widget.script.content);
                        IOSPip.startPiP();
                      },
                      tooltip: 'Enter PiP Mode',
                    ),
                  )
                else
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(
                        Icons.picture_in_picture_alt,
                        color: Colors.white,
                      ),
                      onPressed: () => SimplePip().enterPipMode(),
                      tooltip: 'Enter PiP Mode',
                    ),
                  ),
                if (_hasExternalMic) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: _externalMicName ?? 'External Mic',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mic_external_on,
                            color: Colors.greenAccent,
                            size: 20,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'EXT',
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: SpeechIndicator(
                    isListening: _isVoiceActivated,
                    recognizedText: _recognizedText,
                    soundLevel: _soundLevel,
                    onToggleListen: () {
                      if (_isVoiceActivated) {
                        _stopVoiceTracking();
                        setState(() => _isVoiceActivated = false);
                      } else {
                        _startVoiceTracking();
                        setState(() => _isVoiceActivated = true);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

          // 3. Control Bar Layer (Bottom)
          Positioned(
            left: 0,
            right: 0,
            bottom: 30,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Opacity(
                    opacity: _isPlaying ? 0.3 : 1.0,
                    child: ControlBar(
                      isPlaying: _isPlaying,
                      isVoiceActivated: _isVoiceActivated,
                      isMirrored: _isMirrored,
                      isRecording: _isRecording,
                      isRecordingPaused: _isRecordingPaused,
                      hasCamera: _cameraController != null,
                      fontSize: _fontSize,
                      scrollSpeed: _scrollSpeed,
                      opacity: _opacity,
                      onModeChanged: _setPrompterMode,
                      onToggleRecording: _toggleRecording,
                      onTogglePauseRecording: _togglePauseRecording,
                      onSwitchCamera: _switchCamera,
                      onToggleMirror: () {
                        setState(() => _isMirrored = !_isMirrored);
                      },
                      onFontSizeChanged: (v) {
                        setState(() => _fontSize = v);
                        _settings.fontSize = v;
                        StorageService.saveSettings(_settings);
                      },
                      onSpeedChanged: (v) {
                        setState(() => _scrollSpeed = v);
                        _settings.scrollSpeed = v;
                        StorageService.saveSettings(_settings);
                      },
                      onOpacityChanged: (v) {
                        setState(() => _opacity = v);
                        _settings.opacity = v;
                        StorageService.saveSettings(_settings);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
