import 'package:flutter/material.dart';

class ControlBar extends StatefulWidget {
  final bool isPlaying;
  final bool isVoiceActivated;
  final bool isMirrored;
  final bool isRecording;
  final bool isRecordingPaused;
  final bool hasCamera;
  final double fontSize;
  final double scrollSpeed;
  final double opacity;
  final ValueChanged<String> onModeChanged;
  final VoidCallback onToggleMirror;
  final VoidCallback onToggleRecording;
  final VoidCallback onTogglePauseRecording;
  final ValueChanged<String> onCameraModeChanged;
  final String cameraMode;
  final Function(double) onFontSizeChanged;
  final Function(double) onSpeedChanged;
  final Function(double) onOpacityChanged;

  const ControlBar({
    super.key,
    required this.isPlaying,
    required this.isVoiceActivated,
    required this.isMirrored,
    this.isRecording = false,
    this.isRecordingPaused = false,
    this.hasCamera = false,
    required this.fontSize,
    required this.scrollSpeed,
    required this.opacity,
    required this.onModeChanged,
    required this.onToggleMirror,
    required this.onToggleRecording,
    required this.onTogglePauseRecording,
    required this.onCameraModeChanged,
    required this.cameraMode,
    required this.onFontSizeChanged,
    required this.onSpeedChanged,
    required this.onOpacityChanged,
  });

  @override
  State<ControlBar> createState() => _ControlBarState();
}

class _ControlBarState extends State<ControlBar>
    with SingleTickerProviderStateMixin {
  bool _isModeExpanded = false;
  bool _isCollapsed = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleModeMenu() {
    setState(() {
      _isModeExpanded = !_isModeExpanded;
      if (_isModeExpanded) {
        _animController.forward();
      } else {
        _animController.reverse();
      }
    });
  }

  void _selectMode(String mode) {
    widget.onModeChanged(mode);
    // Collapse after selection
    setState(() => _isModeExpanded = false);
    _animController.reverse();
  }

  String get _currentMode {
    if (widget.isPlaying) return 'play';
    if (widget.isVoiceActivated) return 'voice';
    return 'paused';
  }

  IconData _iconForMode(String mode) {
    switch (mode) {
      case 'play':
        return Icons.play_arrow;
      case 'voice':
        return Icons.record_voice_over;
      default:
        return Icons.pause;
    }
  }

  Color _colorForMode(String mode) {
    switch (mode) {
      case 'play':
        return Colors.greenAccent;
      case 'voice':
        return Colors.lightBlueAccent;
      default:
        return Colors.white;
    }
  }

  String _labelForMode(String mode) {
    switch (mode) {
      case 'play':
        return 'Scroll';
      case 'voice':
        return 'Voice';
      default:
        return 'Pause';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCollapsed) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.85),
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.visibility, color: Colors.white70),
            onPressed: () {
              setState(() => _isCollapsed = false);
            },
            tooltip: 'Show Controls',
          ),
        ),
      );
    }

    final barDecoration = BoxDecoration(
      color: Colors.black.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 4)),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // --- Vertical expanding mode list (grows upward, anchored to bar) ---
        SizeTransition(
          sizeFactor: _expandAnimation,
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.only(bottom: 6, left: 0),
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final mode in ['paused', 'play', 'voice'])
                    _buildModeItem(mode),
                ],
              ),
            ),
          ),
        ),

        // --- Main bottom control bar ---
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: barDecoration,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: (MediaQuery.of(context).size.width - 104)
                              .clamp(0.0, 512.0),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            // Mode selector button (taps to expand list upward)
                            _buildModeToggleButton(),

                            // Record Video Button
                            if (widget.hasCamera)
                              IconButton(
                                icon: Icon(
                                  widget.isRecording
                                      ? Icons.stop
                                      : Icons.circle,
                                  color: Colors.red,
                                  size: 30,
                                ),
                                onPressed: widget.onToggleRecording,
                                tooltip: widget.isRecording
                                    ? 'Stop Recording'
                                    : 'Record Video',
                              ),

                            // Pause Video Recording Button
                            if (widget.hasCamera && widget.isRecording)
                              IconButton(
                                icon: Icon(
                                  widget.isRecordingPaused
                                      ? Icons.play_arrow
                                      : Icons.pause,
                                  color: Colors.amberAccent,
                                  size: 30,
                                ),
                                onPressed: widget.onTogglePauseRecording,
                                tooltip: widget.isRecordingPaused
                                    ? 'Resume Recording'
                                    : 'Pause Recording',
                              ),

                            // Switch Camera Mode Button
                            if (widget.hasCamera)
                              PopupMenuButton<String>(
                                initialValue: widget.cameraMode,
                                tooltip: 'Camera Mode',
                                color: const Color(0xFF2E2E2E),
                                onSelected: widget.onCameraModeChanged,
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
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      widget.cameraMode == 'off'
                                          ? Icons.visibility_off
                                          : Icons.visibility_rounded,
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

                            // Font Size adjustment
                            PopupMenuButton<double>(
                              initialValue: widget.fontSize,
                              tooltip: 'Font Size',
                              color: const Color(0xFF2E2E2E),
                              onSelected: widget.onFontSizeChanged,
                              itemBuilder: (context) {
                                return [
                                      14,
                                      16,
                                      18,
                                      20,
                                      22,
                                      24,
                                      28,
                                      32,
                                      36,
                                      40,
                                      48,
                                      56,
                                      60,
                                    ]
                                    .map(
                                      (size) => PopupMenuItem<double>(
                                        value: size.toDouble(),
                                        child: Text(
                                          'Size $size',
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList();
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.text_fields,
                                    color: Colors.white54,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${widget.fontSize.toInt()}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_drop_down,
                                    color: Colors.white54,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),

                            // Mirror Text toggle
                            IconButton(
                              icon: Icon(
                                Icons.flip,
                                color: widget.isMirrored
                                    ? Colors.amberAccent
                                    : Colors.white54,
                              ),
                              onPressed: widget.onToggleMirror,
                              tooltip: 'Mirror Display',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Collapse Controls button
                  IconButton(
                    icon: const Icon(
                      Icons.visibility_off,
                      color: Colors.white54,
                    ),
                    onPressed: () => setState(() => _isCollapsed = true),
                    tooltip: 'Hide Controls',
                  ),
                ],
              ),
              // Sliders for Speed & Opacity
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    const Icon(Icons.speed, color: Colors.white54, size: 16),
                    const SizedBox(width: 4),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          value: widget.scrollSpeed.clamp(5.0, 100.0),
                          min: 5.0,
                          max: 100.0,
                          activeColor: Colors.amberAccent,
                          inactiveColor: Colors.white24,
                          onChanged: widget.onSpeedChanged,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.opacity, color: Colors.white54, size: 16),
                    const SizedBox(width: 4),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          value: widget.opacity.clamp(0.2, 1.0),
                          min: 0.2,
                          max: 1.0,
                          activeColor: Colors.lightBlueAccent,
                          inactiveColor: Colors.white24,
                          onChanged: widget.onOpacityChanged,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The mode toggle chip in the bar — shows current mode, taps to expand list
  Widget _buildModeToggleButton() {
    final mode = _currentMode;
    final color = _colorForMode(mode);
    final icon = _iconForMode(mode);
    final label = _labelForMode(mode);

    return Material(
      color: color.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _toggleModeMenu,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: _isModeExpanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  Icons.expand_less,
                  color: color.withValues(alpha: 0.7),
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A single mode item in the expanded vertical list
  Widget _buildModeItem(String mode) {
    final bool isActive = _currentMode == mode;
    final color = _colorForMode(mode);
    final icon = _iconForMode(mode);
    final label = _labelForMode(mode);

    return Material(
      color: isActive ? color.withValues(alpha: 0.2) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _selectMode(mode),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          child: Row(
            children: [
              Icon(icon, color: isActive ? color : Colors.white54, size: 22),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  color: isActive ? color : Colors.white70,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 16),
              if (isActive) Icon(Icons.check_circle, color: color, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
