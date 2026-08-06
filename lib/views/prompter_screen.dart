import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_pip_mode/pip_widget.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/script.dart';
import '../models/script_word.dart';
import '../models/prompter_settings.dart';
import '../services/storage_service.dart';
import '../services/speech_service.dart';
import '../services/external_mic_service.dart';
import '../widgets/control_bar.dart';
import '../widgets/speech_indicator.dart';
import '../widgets/grid_overlay_painter.dart';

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
  double _fontSize = 28.0;
  double _scrollSpeed = 30.0;
  double _opacity = 0.9;
  double _scrollAlignment = 0.25; // Defaults to 25% from the top
  double? _lastScreenHeight; // To detect PiP transitions

  Timer? _scrollTimer;

  // Word-level tracking (VoicePrompter approach)
  List<ScriptWord> _scriptWords = [];
  List<String> _paragraphs = []; // For display grouping
  int _currentWordIndex = 0;

  // Camera tracking
  List<CameraDescription> _cameras = [];
  CameraController? _cameraController;
  int _selectedCameraIdx = 1; // Default to front camera
  bool _isRecording = false;
  bool _isRecordingPaused = false;
  bool _hasExternalMic = false;
  String? _externalMicName;
  bool _showCameraPreview = true;
  String _cameraMode = 'front';
  bool _isAeAfLocked = false;
  String _ignoredTranscriptPrefix = '';

  // Voice command tracking (sliding pointer)
  DateTime? _lastCommandTime;
  static const int _maxRecentWords = 20;
  // Voice command tracking – simple + reliable
  String _lastExecutedCommand = ''; // the exact phrase we last fired
  static const int _commandCooldownMs = 500; // 0.5 s is enough
  bool _isFlashOn = false;
  bool _isCameraSettingsExpanded = false;
  bool _isGridPopoutExpanded = false;
  bool _isZoomPopoutExpanded = false;

  IconData _getGridIconForMode(String mode) {
    switch (mode) {
      case 'grid':
        return Icons.grid_on;
      case 'safeZone':
        return Icons.crop_16_9;
      case 'gridAndSafeZone':
        return Icons.space_dashboard;
      case 'off':
      default:
        return Icons.grid_off;
    }
  }

  double _exposureOffset = 0.0;
  double _minExposureOffset = 0.0;
  double _maxExposureOffset = 0.0;

  // Zoom & Tap-to-Focus tracking
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;
  double _baseZoom = 1.0;
  bool _showZoomBadge = false;
  Timer? _zoomBadgeTimer;

  Offset? _focusTargetPosition;
  Timer? _focusTargetTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WakelockPlus.enable();
    _loadSettingsAndInit();
    _initExternalMicDetection();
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
      _cameraMode = _settings.cameraLensDirection == 'back' ? 'back' : 'front';
    });

    _speechService = SpeechService();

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
      case 'veryHigh':
      case '1080p':
        res = ResolutionPreset.veryHigh;
        break;
      case 'ultraHigh':
      case '4k':
        res = ResolutionPreset.ultraHigh;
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

    if (_cameraController != null) {
      try {
        _minExposureOffset = await _cameraController!.getMinExposureOffset();
        _maxExposureOffset = await _cameraController!.getMaxExposureOffset();
        _exposureOffset = 0.0;
        _isAeAfLocked = false;
        _isFlashOn = false;

        _minZoom = await _cameraController!.getMinZoomLevel();
        final rawMaxZoom = await _cameraController!.getMaxZoomLevel();
        _maxZoom = rawMaxZoom.clamp(_minZoom, 4.0);
        _currentZoom = 1.0;
        _baseZoom = 1.0;
      } catch (e) {
        debugPrint('Error getting exposure/zoom limits: $e');
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (details.pointerCount >= 2) {
      _baseZoom = _currentZoom;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;
    if (details.pointerCount >= 2) {
      final newZoom = (_baseZoom * details.scale).clamp(_minZoom, _maxZoom);
      _setZoom(newZoom);
    }
  }

  Future<void> _setZoom(double zoomLevel) async {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;
    try {
      final targetZoom = zoomLevel.clamp(_minZoom, _maxZoom);
      await _cameraController!.setZoomLevel(targetZoom);
      setState(() {
        _currentZoom = targetZoom;
        _showZoomBadge = true;
      });
      _zoomBadgeTimer?.cancel();
      _zoomBadgeTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _showZoomBadge = false);
        }
      });
    } catch (e) {
      debugPrint('Error setting zoom: $e');
    }
  }

  List<Widget> _buildZoomPresetButtons() {
    final presets = <double>[1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];
    final validPresets = presets
        .where((z) => z >= _minZoom && z <= _maxZoom)
        .toList();
    if (validPresets.isEmpty) {
      validPresets.add(_minZoom);
    }

    return validPresets.map((zoom) {
      final isSelected = (_currentZoom - zoom).abs() < 0.05;
      final label = zoom == zoom.roundToDouble()
          ? '${zoom.toInt()}x'
          : '${zoom.toString()}x';

      return GestureDetector(
        onTap: () => _setZoom(zoom),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.amberAccent
                : Colors.white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.black : Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }).toList();
  }

  void _closePopouts({bool closeMainSettings = false}) {
    if (_settings.allowTapToFocus)
      return; // Except if Focus Mode (Tap-to-Focus) is ON

    if (_isCameraSettingsExpanded ||
        _isGridPopoutExpanded ||
        _isZoomPopoutExpanded) {
      setState(() {
        if (closeMainSettings) {
          _isCameraSettingsExpanded = false;
        }
        _isGridPopoutExpanded = false;
        _isZoomPopoutExpanded = false;
      });
    }
  }

  Future<void> _onCameraTap(
    TapUpDetails details,
    BoxConstraints constraints,
  ) async {
    if (!_settings.allowTapToFocus) return; // Deactivated when OFF in Settings

    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    final Offset localPosition = details.localPosition;
    final double dx = (localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final double dy = (localPosition.dy / constraints.maxHeight).clamp(
      0.0,
      1.0,
    );

    try {
      await controller.setFocusPoint(Offset(dx, dy));
      await controller.setExposurePoint(Offset(dx, dy));
      await controller.setFocusMode(FocusMode.auto);
      await controller.setExposureMode(ExposureMode.auto);
    } catch (e) {
      debugPrint('Error setting tap focus/exposure point: $e');
    }

    setState(() {
      _focusTargetPosition = localPosition;
    });

    _focusTargetTimer?.cancel();
    _focusTargetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _focusTargetPosition = null);
      }
    });
  }

  Future<void> _setCameraMode(String mode) async {
    if (_isRecording) return; // Can't switch while recording

    setState(() {
      _cameraMode = mode;
      _showCameraPreview = (mode != 'off');
      if (mode != 'off') {
        _settings.cameraLensDirection = mode;
        StorageService.saveSettings(_settings);
      }
    });

    if (mode == 'off') {
      final oldController = _cameraController;
      _cameraController = null;
      await oldController?.dispose();
    } else {
      final targetDirection = mode == 'front'
          ? CameraLensDirection.front
          : CameraLensDirection.back;

      _selectedCameraIdx = _cameras.indexWhere(
        (c) => c.lensDirection == targetDirection,
      );
      if (_selectedCameraIdx == -1) _selectedCameraIdx = 0;

      await _setupCameraController(_cameras[_selectedCameraIdx]);
    }
  }

  Future<void> _setCameraResolution(String resolution) async {
    if (_isRecording) return; // Can't switch while recording
    setState(() {
      _settings.cameraResolution = resolution;
      StorageService.saveSettings(_settings);
    });
    if (_showCameraPreview && _cameras.isNotEmpty) {
      await _setupCameraController(_cameras[_selectedCameraIdx]);
    }
  }

  Future<void> _toggleRecording() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    if (_isRecording) {
      // Stop recording
      setState(() {
        _isRecording = false;
        _isRecordingPaused = false;
      });
      try {
        final XFile file = await controller.stopVideoRecording();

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
            final String pathText = backupPath != null ? '\n$backupPath' : '';
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Expanded(
                      child: Text(
                        success == true
                            ? 'Saved to Gallery!$pathText'
                            : (backupPath != null
                                  ? 'Saved to Downloads folder!$pathText'
                                  : 'Failed to save video.'),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share),
                      color: Colors.blueAccent,
                      onPressed: () {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        Share.shareXFiles([
                          XFile(file.path),
                        ], text: 'My Kind Teleprompter Video');
                      },
                    ),
                  ],
                ),
                duration: const Duration(seconds: 8),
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
    if (controller == null ||
        !controller.value.isInitialized ||
        !_isRecording) {
      return;
    }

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

  Future<void> _toggleAeAfLock() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    bool exposureSuccess = true;
    bool focusSuccess = true;

    if (_isAeAfLocked) {
      try {
        await controller.setExposureMode(ExposureMode.auto);
      } catch (e) {
        exposureSuccess = false;
        debugPrint('Error setting exposure mode: $e');
      }
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (e) {
        focusSuccess = false;
        debugPrint('Error setting focus mode: $e');
      }
    } else {
      try {
        await controller.setExposureMode(ExposureMode.locked);
      } catch (e) {
        exposureSuccess = false;
        debugPrint('Error locking exposure mode: $e');
      }
      try {
        await controller.setFocusMode(FocusMode.locked);
      } catch (e) {
        focusSuccess = false;
        debugPrint('Error locking focus mode: $e');
      }
    }

    if (!exposureSuccess && !focusSuccess) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('AE/AF Lock is not supported on this camera.'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } else {
      setState(() => _isAeAfLocked = !_isAeAfLocked);
      if (mounted && (!exposureSuccess || !focusSuccess)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !exposureSuccess
                  ? 'Only Focus Lock is supported on this camera.'
                  : 'Only Exposure Lock is supported on this camera.',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    try {
      if (_isFlashOn) {
        await controller.setFlashMode(FlashMode.off);
      } else {
        await controller.setFlashMode(FlashMode.torch);
      }
      setState(() => _isFlashOn = !_isFlashOn);
    } catch (e) {
      debugPrint('Error toggling flash: $e');
    }
  }

  Future<void> _setExposureOffset(double offset) async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    try {
      final validOffset = offset.clamp(_minExposureOffset, _maxExposureOffset);
      await controller.setExposureOffset(validOffset);
      setState(() => _exposureOffset = validOffset);
    } catch (e) {
      debugPrint('Error setting exposure offset: $e');
    }
  }

  Future<void> _initSpeech() async {
    await _speechService.initialize(language: _settings.speechLanguage);

    _speechService.recognizedTextNotifier.addListener(() {
      if (!mounted) return;

      String transcript = _speechService.recognizedTextNotifier.value;

      // Script-side ignore prefix (unchanged – keeps highlighting stable)
      if (_ignoredTranscriptPrefix.isNotEmpty) {
        if (transcript.startsWith(_ignoredTranscriptPrefix)) {
          transcript = transcript.substring(_ignoredTranscriptPrefix.length);
        } else {
          _ignoredTranscriptPrefix = '';
        }
      }

      // Clean spoken words
      final spokenWords = transcript
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .map(
            (w) =>
                w.replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), ''),
          )
          .where((w) => w.isNotEmpty)
          .toList();

      if (spokenWords.isEmpty) return;

      // ────────────────────────────────────────────────
      // COMMAND DETECTION (simple recent-window version)
      // ────────────────────────────────────────────────
      // Look only at the last 8 words – enough for the longest command
      // ────────────────────────────────────────────────
      // COMMAND DETECTION
      // ────────────────────────────────────────────────
      final recent = spokenWords.length > 6
          ? spokenWords.sublist(spokenWords.length - 6)
          : spokenWords;
      final recentJoined = recent.join(' ');

      final now = DateTime.now();
      final canFire =
          _lastCommandTime == null ||
          now.difference(_lastCommandTime!).inMilliseconds > _commandCooldownMs;

      if (canFire) {
        void tryCommand(String phrase, VoidCallback action) {
          if (recentJoined.contains(phrase) && phrase != _lastExecutedCommand) {
            _lastCommandTime = now;
            _lastExecutedCommand = phrase;
            _ignoredTranscriptPrefix =
                _speechService.recognizedTextNotifier.value;
            action();
          }
        }

        // Start / Resume
        tryCommand('loving kindness start', () {
          if (!_isRecording) {
            _toggleRecording();
          } else if (_isRecordingPaused) {
            _togglePauseRecording();
          }
        });

        // Stop
        tryCommand('loving kindness stop', () {
          if (_isRecording) _toggleRecording();
        });

        // Pause (with common mis-hearings of “pause”)
        if (recentJoined.contains('loving kindness pause') ||
            recentJoined.contains('loving kindness pose') ||
            recentJoined.contains('loving kindness paws') ||
            recentJoined.contains('loving kindness posts') ||
            recentJoined.contains('loving kindness force')) {
          if (_isRecording && !_isRecordingPaused) {
            _lastCommandTime = now;
            _lastExecutedCommand = 'loving kindness pause';
            _ignoredTranscriptPrefix =
                _speechService.recognizedTextNotifier.value;
            _togglePauseRecording();
          }
        }

        // Resume
        tryCommand('loving kindness resume', () {
          if (_isRecording && _isRecordingPaused) _togglePauseRecording();
        });
      }
      // ────────────────────────────────────────────────
      // SCRIPT WORD MATCHING (completely unchanged)
      // ────────────────────────────────────────────────
      final lookahead = _settings.lookaheadWords;
      final matchWordsList = spokenWords.length > lookahead
          ? spokenWords.sublist(spokenWords.length - lookahead)
          : spokenWords;

      final newIndex = _speechService.matchWords(
        matchWordsList,
        _scriptWords,
        _currentWordIndex,
        _settings.lookaheadWords,
        _settings.matchStrictness,
      );

      if (newIndex > _currentWordIndex) {
        setState(() {
          _currentWordIndex = newIndex;
        });
        _scrollToCurrentWord();
      }
    });
  }

  void _startVoiceTracking() {
    _pauseAutoScroll();

    final uniqueWords = _scriptWords
        .map((w) => w.clean.toLowerCase())
        .where((w) => w.isNotEmpty)
        .toSet()
        .toList();

    // Add voice commands to vocabulary so the engine can recognize them!
    uniqueWords.addAll([
      'loving',
      'kindness',
      'start',
      'stop',
      'pause',
      'resume',
    ]);

    final biasString = uniqueWords.join(' ');

    _speechService.startListening(
      language: _settings.speechLanguage,
      biasString: biasString,
    );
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
    WakelockPlus.disable();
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
      FontWeight weight = _settings.isBoldText
          ? FontWeight.bold
          : FontWeight.normal;

      int highlightIndex =
          _speechService.lastMatchedWordIndex ?? _currentWordIndex;

      if (!_settings.highlightCurrentWord) {
        color = Color(_settings.textColorHex);
      } else {
        if (sw.skip) {
          color = Color(_settings.usedColorHex);
        } else if (idx < highlightIndex) {
          color = Color(_settings.usedColorHex);
        } else if (idx == highlightIndex) {
          color = Color(_settings.highlightColorHex);
        } else {
          color = Color(_settings.textColorHex);
        }
      }

      Widget wordWidget = GestureDetector(
        onTapUp: (details) {
          final screenHeight = MediaQuery.of(context).size.height;
          final tapY = details.globalPosition.dy;
          setState(() {
            _currentWordIndex = idx;
            _ignoredTranscriptPrefix =
                _speechService.recognizedTextNotifier.value;
            _lastExecutedCommand = ''; // ← add this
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              // 0. Camera Background
              if (_cameraController != null &&
                  _cameraController!.value.isInitialized)
                Positioned.fill(
                  child: Opacity(
                    opacity: _showCameraPreview ? 1.0 : 0.0,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      child: SizedBox(
                        width:
                            MediaQuery.of(context).orientation ==
                                Orientation.portrait
                            ? (_cameraController!.value.previewSize?.height ??
                                  1080)
                            : (_cameraController!.value.previewSize?.width ??
                                  1920),
                        height:
                            MediaQuery.of(context).orientation ==
                                Orientation.portrait
                            ? (_cameraController!.value.previewSize?.width ??
                                  1920)
                            : (_cameraController!.value.previewSize?.height ??
                                  1080),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..scale(
                              _settings.mirrorCameraPreview ? -1.0 : 1.0,
                              1.0,
                              1.0,
                            ),
                          child: CameraPreview(_cameraController!),
                        ),
                      ),
                    ),
                  ),
                )
              else
                Positioned.fill(child: Container(color: Colors.black)),

              // 1. Framing Grid & Blind Spots Overlay
              if (_showCameraPreview && _settings.gridOverlayMode != 'off')
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: RuleOfThirdsPainter(
                        mode: _settings.gridOverlayMode,
                        safeAreaPercentage: _settings.safeAreaPercentage,
                      ),
                    ),
                  ),
                ),

              // 2. Teleprompter Text Canvas & Multi-Touch Gestures
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onScaleStart: (details) {
                    _closePopouts(closeMainSettings: true);
                    _onScaleStart(details);
                  },
                  onScaleUpdate: _onScaleUpdate,
                  onTapUp: (details) {
                    _closePopouts(closeMainSettings: true);
                    _onCameraTap(details, constraints);
                  },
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
              ),

              // 2b. Draggable Safe Zone Handle (Visible only when Camera Settings menu is open)
              if (_showCameraPreview &&
                  _isCameraSettingsExpanded &&
                  (_settings.gridOverlayMode == 'safeZone' ||
                      _settings.gridOverlayMode == 'gridAndSafeZone'))
                Positioned(
                  top:
                      (constraints.maxHeight *
                                  (_settings.safeAreaPercentage / 100.0) -
                              18)
                          .clamp(10.0, constraints.maxHeight - 50.0),
                  left: (constraints.maxWidth - 140) / 2,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => _closePopouts(),
                    onVerticalDragUpdate: (details) {
                      final box = context.findRenderObject() as RenderBox;
                      final localOffset = box.globalToLocal(
                        details.globalPosition,
                      );
                      final newPct =
                          (localOffset.dy / constraints.maxHeight * 100.0)
                              .clamp(10.0, 40.0);
                      setState(() {
                        _settings.safeAreaPercentage =
                            (newPct * 10).roundToDouble() / 10;
                      });
                    },
                    onVerticalDragEnd: (_) {
                      StorageService.saveSettings(_settings);
                    },
                    child: Container(
                      width: 140,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.90),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.amberAccent,
                          width: 1.8,
                        ),
                        boxShadow: const [
                          BoxShadow(color: Colors.black87, blurRadius: 8),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.drag_handle,
                            color: Colors.amberAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${_settings.safeAreaPercentage.round()}% SAFE',
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 3. Tap-to-Focus Target Ring Overlay
              if (_focusTargetPosition != null)
                Positioned(
                  left: _focusTargetPosition!.dx - 24,
                  top: _focusTargetPosition!.dy - 24,
                  child: IgnorePointer(
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.amberAccent,
                          width: 2.5,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 4),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.center_focus_strong,
                          color: Colors.amberAccent,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),

              // 4. Floating Zoom Badge Indicator Overlay
              if (_showZoomBadge)
                Positioned(
                  bottom: 120,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => _setZoom(1.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.amberAccent.withOpacity(0.9),
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                        child: Text(
                          'Zoom: ${_currentZoom.toStringAsFixed(1)}x  (Tap to reset 1x)',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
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
                        recognizedTextListenable:
                            _speechService.recognizedTextNotifier,
                        soundLevelListenable: _speechService.soundLevelNotifier,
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
                    if (_cameras.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _isCameraSettingsExpanded =
                                !_isCameraSettingsExpanded;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.tune,
                                color: _isCameraSettingsExpanded
                                    ? Colors.amber
                                    : Colors.white,
                                size: 20,
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                _isCameraSettingsExpanded
                                    ? Icons.arrow_drop_up
                                    : Icons.arrow_drop_down,
                                color: _isCameraSettingsExpanded
                                    ? Colors.amber
                                    : Colors.white70,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Camera Controls Layer
              if (_cameras.isNotEmpty && _isCameraSettingsExpanded)
                Positioned(
                  right: 12,
                  top: MediaQuery.of(context).padding.top + 80,
                  child: Opacity(
                    opacity: _isPlaying ? 0.3 : 1.0,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Camera Mode Selection
                          PopupMenuButton<String>(
                            initialValue: _cameraMode,
                            tooltip: 'Camera Mode',
                            color: const Color(0xFF2E2E2E),
                            onSelected: _setCameraMode,
                            itemBuilder: (context) {
                              return [
                                const PopupMenuItem(
                                  value: 'front',
                                  child: Text(
                                    'Front (Selfie)',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'back',
                                  child: Text(
                                    'Back',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'off',
                                  child: Text(
                                    'Off (Black)',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ];
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _cameraMode == 'off'
                                        ? Icons.visibility_off
                                        : Icons.flip_camera_ios,
                                    color: Colors.white54,
                                    size: 24,
                                  ),
                                  const Icon(
                                    Icons.arrow_drop_down,
                                    color: Colors.white54,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Video Resolution Selection
                          if (_cameraMode != 'off')
                            PopupMenuButton<String>(
                              initialValue: _settings.cameraResolution,
                              tooltip: 'Video Resolution',
                              color: const Color(0xFF2E2E2E),
                              onSelected: _setCameraResolution,
                              itemBuilder: (context) {
                                return [
                                  const PopupMenuItem(
                                    value: 'low',
                                    child: Text(
                                      'Low',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'medium',
                                    child: Text(
                                      'Medium',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'high',
                                    child: Text(
                                      'High (720p 16:9)',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'veryHigh',
                                    child: Text(
                                      'FHD (1080p 16:9)',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'ultraHigh',
                                    child: Text(
                                      '4K (2160p 16:9)',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'max',
                                    child: Text(
                                      'Max (Sensor 4:3)',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                ];
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.hd,
                                      color: Colors.white54,
                                      size: 24,
                                    ),
                                    Icon(
                                      Icons.arrow_drop_down,
                                      color: Colors.white54,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_cameraController != null &&
                              _cameraController!.value.isInitialized &&
                              _showCameraPreview) ...[
                            const Divider(color: Colors.white24),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isGridPopoutExpanded) ...[
                                  Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2E2E2E),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: Colors.amberAccent.withOpacity(
                                          0.6,
                                        ),
                                        width: 1.2,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black54,
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Tooltip(
                                          message: 'Overlay Off',
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            padding: EdgeInsets.zero,
                                            icon: const Icon(
                                              Icons.grid_off,
                                              size: 20,
                                            ),
                                            color:
                                                _settings.gridOverlayMode ==
                                                    'off'
                                                ? Colors.amberAccent
                                                : Colors.white54,
                                            onPressed: () {
                                              setState(() {
                                                _settings.gridOverlayMode =
                                                    'off';
                                                StorageService.saveSettings(
                                                  _settings,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                        Tooltip(
                                          message: 'Rule-of-Thirds Grid',
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            padding: EdgeInsets.zero,
                                            icon: const Icon(
                                              Icons.grid_on,
                                              size: 20,
                                            ),
                                            color:
                                                _settings.gridOverlayMode ==
                                                    'grid'
                                                ? Colors.amberAccent
                                                : Colors.white54,
                                            onPressed: () {
                                              setState(() {
                                                _settings.gridOverlayMode =
                                                    'grid';
                                                StorageService.saveSettings(
                                                  _settings,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                        Tooltip(
                                          message:
                                              '30% Top & Bottom Blind Spots (FB / Social)',
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            padding: EdgeInsets.zero,
                                            icon: const Icon(
                                              Icons.crop_16_9,
                                              size: 20,
                                            ),
                                            color:
                                                _settings.gridOverlayMode ==
                                                    'safeZone'
                                                ? Colors.amberAccent
                                                : Colors.white54,
                                            onPressed: () {
                                              setState(() {
                                                _settings.gridOverlayMode =
                                                    'safeZone';
                                                StorageService.saveSettings(
                                                  _settings,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                        Tooltip(
                                          message: 'Grid + 30% Blind Spots',
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            padding: EdgeInsets.zero,
                                            icon: const Icon(
                                              Icons.space_dashboard,
                                              size: 20,
                                            ),
                                            color:
                                                _settings.gridOverlayMode ==
                                                    'gridAndSafeZone'
                                                ? Colors.amberAccent
                                                : Colors.white54,
                                            onPressed: () {
                                              setState(() {
                                                _settings.gridOverlayMode =
                                                    'gridAndSafeZone';
                                                StorageService.saveSettings(
                                                  _settings,
                                                );
                                              });
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                IconButton(
                                  icon: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _isGridPopoutExpanded
                                            ? Icons.chevron_right
                                            : Icons.chevron_left,
                                        size: 14,
                                        color: Colors.amberAccent,
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        _getGridIconForMode(
                                          _settings.gridOverlayMode,
                                        ),
                                        size: 22,
                                      ),
                                    ],
                                  ),
                                  color: _settings.gridOverlayMode != 'off'
                                      ? Colors.amberAccent
                                      : Colors.white54,
                                  tooltip:
                                      'Framing & Blind Spots Overlay Modes',
                                  onPressed: () {
                                    setState(() {
                                      _isGridPopoutExpanded =
                                          !_isGridPopoutExpanded;
                                    });
                                  },
                                ),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.flip_camera_android),
                              color: _settings.mirrorCameraPreview
                                  ? Colors.amberAccent
                                  : Colors.white54,
                              tooltip: 'Mirror Camera Preview',
                              onPressed: () {
                                setState(() {
                                  _settings.mirrorCameraPreview =
                                      !_settings.mirrorCameraPreview;
                                  StorageService.saveSettings(_settings);
                                });
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                _settings.allowTapToFocus
                                    ? Icons.center_focus_strong
                                    : Icons.center_focus_weak,
                              ),
                              color: _settings.allowTapToFocus
                                  ? Colors.amberAccent
                                  : Colors.white54,
                              tooltip: 'Tap-to-Focus',
                              onPressed: () {
                                setState(() {
                                  _settings.allowTapToFocus =
                                      !_settings.allowTapToFocus;
                                  StorageService.saveSettings(_settings);
                                });
                              },
                            ),
                            if (_minZoom < _maxZoom)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4.0,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_isZoomPopoutExpanded) ...[
                                      Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2E2E2E),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: Colors.amberAccent
                                                .withOpacity(0.6),
                                            width: 1.2,
                                          ),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Colors.black54,
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            GestureDetector(
                                              onTap: () => _setZoom(1.0),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 3,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: _currentZoom == 1.0
                                                      ? Colors.amberAccent
                                                      : Colors.white12,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '1x',
                                                  style: TextStyle(
                                                    color: _currentZoom == 1.0
                                                        ? Colors.black
                                                        : Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 130,
                                              height: 28,
                                              child: SliderTheme(
                                                data: SliderThemeData(
                                                  trackHeight: 3,
                                                  thumbShape:
                                                      const RoundSliderThumbShape(
                                                        enabledThumbRadius: 6,
                                                      ),
                                                  overlayShape:
                                                      const RoundSliderOverlayShape(
                                                        overlayRadius: 12,
                                                      ),
                                                  activeTrackColor:
                                                      Colors.amberAccent,
                                                  inactiveTrackColor:
                                                      Colors.white24,
                                                  thumbColor:
                                                      Colors.amberAccent,
                                                ),
                                                child: Slider(
                                                  value: _currentZoom.clamp(
                                                    _minZoom,
                                                    _maxZoom,
                                                  ),
                                                  min: _minZoom,
                                                  max: _maxZoom,
                                                  onChanged: (val) {
                                                    _setZoom(
                                                      (val * 10)
                                                              .roundToDouble() /
                                                          10,
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _isZoomPopoutExpanded =
                                              !_isZoomPopoutExpanded;
                                        });
                                      },
                                      child: Tooltip(
                                        message:
                                            'Camera Zoom Controls (Popout)',
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                _currentZoom > 1.0 ||
                                                    _isZoomPopoutExpanded
                                                ? Colors.amber.withOpacity(0.25)
                                                : Colors.white12,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color:
                                                  _currentZoom > 1.0 ||
                                                      _isZoomPopoutExpanded
                                                  ? Colors.amberAccent
                                                  : Colors.white30,
                                              width: 1,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _isZoomPopoutExpanded
                                                    ? Icons.chevron_right
                                                    : Icons.chevron_left,
                                                size: 14,
                                                color: Colors.amberAccent,
                                              ),
                                              const SizedBox(width: 2),
                                              Icon(
                                                Icons.zoom_in,
                                                size: 16,
                                                color: _currentZoom > 1.0
                                                    ? Colors.amberAccent
                                                    : Colors.white70,
                                              ),
                                              const SizedBox(width: 2),
                                              Text(
                                                '${_currentZoom.toStringAsFixed(1)}x',
                                                style: TextStyle(
                                                  color: _currentZoom > 1.0
                                                      ? Colors.amberAccent
                                                      : Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            IconButton(
                              icon: Icon(
                                _isAeAfLocked ? Icons.lock : Icons.lock_open,
                              ),
                              color: _isAeAfLocked
                                  ? Colors.amber
                                  : Colors.white,
                              tooltip: 'AE/AF Lock',
                              onPressed: _toggleAeAfLock,
                            ),
                            if (_cameraMode == 'back')
                              IconButton(
                                icon: Icon(
                                  _isFlashOn ? Icons.flash_on : Icons.flash_off,
                                ),
                                color: _isFlashOn ? Colors.amber : Colors.white,
                                tooltip: 'Flash',
                                onPressed: _toggleFlash,
                              ),
                            if (_minExposureOffset < _maxExposureOffset) ...[
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () => _setExposureOffset(0.0),
                                child: Tooltip(
                                  message: 'Tap to reset exposure (0.0 EV)',
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _exposureOffset != 0.0
                                          ? Colors.amber.withOpacity(0.25)
                                          : Colors.white12,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _exposureOffset != 0.0
                                            ? Colors.amberAccent
                                            : Colors.white30,
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      _exposureOffset > 0
                                          ? '+${_exposureOffset.toStringAsFixed(1)}'
                                          : _exposureOffset.toStringAsFixed(1),
                                      style: TextStyle(
                                        color: _exposureOffset != 0.0
                                            ? Colors.amberAccent
                                            : Colors.white70,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 100,
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Slider(
                                    value: _exposureOffset,
                                    min: _minExposureOffset,
                                    max: _maxExposureOffset,
                                    onChanged: _setExposureOffset,
                                    activeColor: Colors.amber,
                                    inactiveColor: Colors.white24,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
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
                          cameraMode: _cameraMode,
                          onCameraModeChanged: _setCameraMode,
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
          );
        },
      ),
    );
  }
}
