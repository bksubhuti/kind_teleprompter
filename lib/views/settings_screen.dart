import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/prompter_settings.dart';
import '../services/storage_service.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late PrompterSettings _settings;
  bool _isLoading = true;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _version = '${info.version}+${info.buildNumber}';
      });
    }
  }

  Future<void> _loadSettings() async {
    final s = await StorageService.loadSettings();
    setState(() {
      _settings = s;
      _isLoading = false;
    });
  }

  void _updateSettings(VoidCallback fn) {
    setState(fn);
    _saveSettings(); // auto-save fire-and-forget
  }

  void _saveSettings() {
    StorageService.saveSettings(_settings);
  }

  Future<void> _requestPermissions() async {
    final micStatus = await Permission.microphone.request();
    final cameraStatus = await Permission.camera.request();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Mic: ${micStatus.isGranted ? "Granted" : "Denied"} | '
            'Camera: ${cameraStatus.isGranted ? "Granted" : "Denied"}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF121212),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Camera Settings Section
          _buildSectionHeader('Camera Settings'),
          Card(
            color: const Color(0xFF1E1E1E),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text(
                    'Enable Audio on Video',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Record audio with video. May conflict with voice tracking on some devices.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.cameraEnableAudio,
                  activeTrackColor: Colors.amberAccent.withValues(alpha: 0.5),
                  activeColor: Colors.amberAccent,
                  onChanged: (val) {
                    _updateSettings(() {
                      _settings.cameraEnableAudio = val;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Default Camera',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: DropdownButton<String>(
                    value: _settings.cameraLensDirection,
                    dropdownColor: const Color(0xFF2E2E2E),
                    style: const TextStyle(color: Colors.amberAccent),
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(
                        value: 'front',
                        child: Text('Front Camera'),
                      ),
                      DropdownMenuItem(
                        value: 'back',
                        child: Text('Back Camera'),
                      ),
                    ],
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        _updateSettings(() {
                          _settings.cameraLensDirection = newValue;
                        });
                      }
                    },
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Video Resolution',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: DropdownButton<String>(
                    value: _settings.cameraResolution,
                    dropdownColor: const Color(0xFF2E2E2E),
                    style: const TextStyle(color: Colors.amberAccent),
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('Low (360p)')),
                      DropdownMenuItem(
                        value: 'medium',
                        child: Text('Medium (480p)'),
                      ),
                      DropdownMenuItem(
                        value: 'high',
                        child: Text('High (720p 16:9)'),
                      ),
                      DropdownMenuItem(
                        value: 'veryHigh',
                        child: Text('FHD (1080p 16:9)'),
                      ),
                      DropdownMenuItem(
                        value: 'ultraHigh',
                        child: Text('4K (2160p 16:9)'),
                      ),
                      DropdownMenuItem(
                        value: 'max',
                        child: Text('Max (Full Sensor 4:3)'),
                      ),
                    ],
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        _updateSettings(() {
                          _settings.cameraResolution = newValue;
                        });
                      }
                    },
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                SwitchListTile(
                  title: const Text(
                    'Mirror Camera Preview',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Flip the camera preview horizontally',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.mirrorCameraPreview,
                  activeColor: Colors.amberAccent,
                  onChanged: (bool val) {
                    _updateSettings(() {
                      _settings.mirrorCameraPreview = val;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Framing & Social Overlay',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    _settings.gridOverlayMode == 'grid'
                        ? 'Rule-of-Thirds grid lines & eye level guide'
                        : (_settings.gridOverlayMode == 'safeZone'
                              ? '${_settings.safeAreaPercentage.round()}% top/bottom shaded overlay for FB/Reels'
                              : (_settings.gridOverlayMode == 'gridAndSafeZone'
                                    ? 'Grid + ${_settings.safeAreaPercentage.round()}% top/bottom shaded overlay'
                                    : 'Disabled')),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  trailing: DropdownButton<String>(
                    value: _settings.gridOverlayMode,
                    dropdownColor: const Color(0xFF2E2E2E),
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 13,
                    ),
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(
                        value: 'off',
                        child: Text(
                          'Off',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: 'grid',
                        child: Text(
                          'Rule of Thirds',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'safeZone',
                        child: Text(
                          '${_settings.safeAreaPercentage.round()}% Blind Spots (FB)',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'gridAndSafeZone',
                        child: Text(
                          'Grid + ${_settings.safeAreaPercentage.round()}% Blind Spots',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                    onChanged: (String? val) {
                      if (val != null) {
                        _updateSettings(() {
                          _settings.gridOverlayMode = val;
                        });
                      }
                    },
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                SwitchListTile(
                  title: const Text(
                    'Allow Tap-to-Focus',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Tap screen preview to target focus & exposure',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.allowTapToFocus,
                  activeColor: Colors.amberAccent,
                  onChanged: (bool val) {
                    _updateSettings(() {
                      _settings.allowTapToFocus = val;
                    });
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Display Preferences
          _buildSectionHeader('Display Defaults'),
          Card(
            color: const Color(0xFF1E1E1E),
            child: Column(
              children: [
                ListTile(
                  title: const Text(
                    'Default Font Size',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    '${_settings.fontSize.toInt()} pt',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: SizedBox(
                    width: 140,
                    child: Slider(
                      value: _settings.fontSize.clamp(14.0, 50.0),
                      min: 14.0,
                      max: 50.0,
                      activeColor: Colors.amberAccent,
                      onChanged: (val) {
                        _updateSettings(() {
                          _settings.fontSize = val;
                        });
                      },
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Overlay Opacity',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    '${(_settings.opacity * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: SizedBox(
                    width: 140,
                    child: Slider(
                      value: _settings.opacity.clamp(0.2, 1.0),
                      min: 0.2,
                      max: 1.0,
                      activeColor: Colors.lightBlueAccent,
                      onChanged: (val) {
                        _updateSettings(() {
                          _settings.opacity = val;
                        });
                      },
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Reading Position',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    '${_settings.scrollAlignment}% from top',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: SizedBox(
                    width: 140,
                    child: Slider(
                      value: _settings.scrollAlignment.toDouble().clamp(
                        20.0,
                        40.0,
                      ),
                      min: 20,
                      max: 40,
                      divisions: 4, // 20, 25, 30, 35, 40
                      activeColor: Colors.amberAccent,
                      onChanged: (val) {
                        _updateSettings(() {
                          _settings.scrollAlignment = val.round();
                        });
                      },
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                SwitchListTile(
                  title: const Text(
                    'Use Bold Font',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Makes the teleprompter text thicker and easier to read',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  activeColor: Colors.amberAccent,
                  value: _settings.isBoldText,
                  onChanged: (bool value) {
                    _updateSettings(() {
                      _settings.isBoldText = value;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                SwitchListTile(
                  title: const Text(
                    'Highlight Current Word',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Change colors of spoken words (Voice tracking must be on)',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  activeColor: Colors.amberAccent,
                  value: _settings.highlightCurrentWord,
                  onChanged: (bool value) {
                    _updateSettings(() {
                      _settings.highlightCurrentWord = value;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                _buildColorPickerTile(
                  title: 'Text Color',
                  currentColor: _settings.textColorHex,
                  onColorChanged: (color) {
                    _updateSettings(() {
                      _settings.textColorHex = color;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                _buildColorPickerTile(
                  title: 'Highlight Color',
                  currentColor: _settings.highlightColorHex,
                  onColorChanged: (color) {
                    _updateSettings(() {
                      _settings.highlightColorHex = color;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                _buildColorPickerTile(
                  title: 'Used Color',
                  currentColor: _settings.usedColorHex,
                  onColorChanged: (color) {
                    _updateSettings(() {
                      _settings.usedColorHex = color;
                    });
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Speech Tracking Settings
          _buildSectionHeader('Speech Tracking Settings'),
          Card(
            color: const Color(0xFF1E1E1E),
            child: Column(
              children: [
                if (false) ...[
                  ListTile(
                    title: const Text(
                      'Speech Language',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'For System Speech Engine',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    trailing: DropdownButton<String>(
                      value: _settings.speechLanguage,
                      dropdownColor: const Color(0xFF2E2E2E),
                      style: const TextStyle(color: Colors.amberAccent),
                      underline: const SizedBox(),
                      items: const [
                        DropdownMenuItem(
                          value: 'en-us',
                          child: Text('English (US)'),
                        ),
                        DropdownMenuItem(
                          value: 'si-lk',
                          child: Text('Sinhala (LK)'),
                        ),
                        DropdownMenuItem(
                          value: 'es-es',
                          child: Text('Spanish (ES)'),
                        ),
                        DropdownMenuItem(
                          value: 'fr-fr',
                          child: Text('French (FR)'),
                        ),
                      ],
                      onChanged: (String? newValue) {
                        if (newValue != null) {
                          _updateSettings(() {
                            _settings.speechLanguage = newValue;
                          });
                        }
                      },
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                ],
                SwitchListTile(
                  title: const Text(
                    'Voice Auto-Scroll Enabled by Default',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: _settings.isVoiceActivated,
                  activeTrackColor: Colors.amberAccent.withValues(alpha: 0.5),
                  activeColor: Colors.amberAccent,
                  onChanged: (val) {
                    _updateSettings(() {
                      _settings.isVoiceActivated = val;
                    });
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Voice Lookahead Words',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    '${_settings.lookaheadWords} words ahead',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: SizedBox(
                    width: 140,
                    child: Slider(
                      value: _settings.lookaheadWords.toDouble(),
                      min: 1,
                      max: 10,
                      divisions: 9,
                      activeColor: Colors.lightBlueAccent,
                      label: '${_settings.lookaheadWords}',
                      onChanged: (val) {
                        _updateSettings(() {
                          _settings.lookaheadWords = val.round();
                        });
                      },
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  title: const Text(
                    'Match Strictness',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    'Require ${_settings.matchStrictness} consecutive words to match',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: SizedBox(
                    width: 140,
                    child: Slider(
                      value: _settings.matchStrictness.toDouble(),
                      min: 1,
                      max: 3,
                      divisions: 2,
                      activeColor: Colors.lightBlueAccent,
                      label: '${_settings.matchStrictness}',
                      onChanged: (val) {
                        _updateSettings(() {
                          _settings.matchStrictness = val.round();
                        });
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Device Permissions Section
          _buildSectionHeader('Device Permissions'),
          Card(
            color: const Color(0xFF1E1E1E),
            child: ListTile(
              leading: const Icon(Icons.security, color: Colors.amberAccent),
              title: const Text(
                'Grant Mic & Camera Permissions',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Enables microphone access for voice tracking and camera access for recording.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              trailing: const Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: Colors.white54,
              ),
              onTap: _requestPermissions,
            ),
          ),

          const SizedBox(height: 20),

          // About Section
          _buildSectionHeader('About'),
          Card(
            color: const Color(0xFF1E1E1E),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.self_improvement,
                    color: Colors.amberAccent,
                  ),
                  title: const Text(
                    'Message from the Developer',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: Colors.white54,
                  ),
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        backgroundColor: const Color(0xFF1E1E1E),
                        title: const Text(
                          'About the Developer',
                          style: TextStyle(color: Colors.amberAccent),
                          textAlign: TextAlign.center,
                        ),
                        content: const SingleChildScrollView(
                          child: Text(
                            'I am a Buddhist monk who was frustrated by all of the paywalls and ads in other teleprompter apps. So, I made this app with the help of free open-source code to build upon.  This app is free and without ads.  There is no donation button either.  If you like it, be "kind" and give a nice review so others can know about this app.\n\nMy only request is that you use this app to make "kind" videos and spread loving-kindness. 🙏\n\nI also help make other apps for Buddhism: Tipitaka Pali Reader, Buddhist Sun, and Buddhist Compass. It is my hope that other monks can use this app to make Theravāda Buddhist Videos. May this bring Peace to those who use it and those who view the resultant videos.\n\n— Bhante Subhūti',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 15,
                              height: 1.4,
                              fontStyle: FontStyle.italic,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text(
                              'Close',
                              style: TextStyle(color: Colors.amberAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(
                    Icons.language,
                    color: Colors.amberAccent,
                  ),
                  title: const Text(
                    'Visit americanmonk.org',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: const Icon(
                    Icons.open_in_new,
                    size: 14,
                    color: Colors.white54,
                  ),
                  onTap: () async {
                    final uri = Uri.parse(
                      'https://americanmonk.org/categories/software/',
                    );
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                ),
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(
                    Icons.star_rate,
                    color: Colors.amberAccent,
                  ),
                  title: const Text(
                    'Rate Kind Teleprompter',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: Colors.white54,
                  ),
                  onTap: () async {
                    final InAppReview inAppReview = InAppReview.instance;
                    if (await inAppReview.isAvailable()) {
                      inAppReview.requestReview();
                    } else {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Rating is not available on this device',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(
                    Icons.info_outline,
                    color: Colors.amberAccent,
                  ),
                  title: const Text(
                    'Open Source Licenses',
                    style: TextStyle(color: Colors.white),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: Colors.white54,
                  ),
                  onTap: () {
                    showLicensePage(
                      context: context,
                      applicationName: 'Kind Teleprompter',
                      applicationVersion: _version.isNotEmpty
                          ? _version
                          : '1.0.0',
                      applicationLegalese: '\u00a9 2026 Bhante Subhuti',
                    );
                  },
                ),
                if (_version.isNotEmpty) ...[
                  const Divider(height: 1, color: Colors.white12),
                  ListTile(
                    leading: const Icon(
                      Icons.verified,
                      color: Colors.amberAccent,
                    ),
                    title: const Text(
                      'Version',
                      style: TextStyle(color: Colors.white),
                    ),
                    trailing: Text(
                      _version,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Colors.amberAccent,
          fontWeight: FontWeight.bold,
          fontSize: 12,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _buildColorPickerTile({
    required String title,
    required int currentColor,
    required ValueChanged<int> onColorChanged,
  }) {
    final colors = [
      0xFFFFFFFF, // White
      0xFF000000, // Black
      0xFFFFFF00, // Yellow
      0xFF00FF00, // Green
      0xFF00FFFF, // Cyan
      0xFF0000FF, // Blue
      0xFFFF00FF, // Magenta
      0xFFFF0000, // Red
      0xFF9E9E9E, // Grey
    ];

    return ListTile(
      title: Text(title, style: const TextStyle(color: Colors.white)),
      trailing: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Color(currentColor),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white54),
        ),
      ),
      onTap: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: const Color(0xFF1E1E1E),
            title: Text(
              'Select $title',
              style: const TextStyle(color: Colors.amberAccent),
            ),
            content: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: colors.map((colorHex) {
                return InkWell(
                  onTap: () {
                    onColorChanged(colorHex);
                    Navigator.pop(context);
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(colorHex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: currentColor == colorHex
                            ? Colors.amberAccent
                            : Colors.white24,
                        width: currentColor == colorHex ? 3 : 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _showColorWheelPicker(title, currentColor, onColorChanged);
                },
                child: const Text(
                  'Custom Color',
                  style: TextStyle(color: Colors.amberAccent),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.amberAccent),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showColorWheelPicker(
    String title,
    int currentColor,
    ValueChanged<int> onColorChanged,
  ) {
    Color selectedColor = Color(currentColor);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text(
          'Pick $title',
          style: const TextStyle(color: Colors.amberAccent),
        ),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: selectedColor,
            onColorChanged: (color) => selectedColor = color,
            pickerAreaHeightPercent: 0.8,
            enableAlpha: false,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              onColorChanged(selectedColor.value);
              Navigator.pop(context);
            },
            child: const Text(
              'Save',
              style: TextStyle(color: Colors.amberAccent),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.amberAccent),
            ),
          ),
        ],
      ),
    );
  }
}
