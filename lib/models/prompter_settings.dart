import 'dart:convert';

class PrompterSettings {
  double fontSize;
  double scrollSpeed; // pixels per second or auto-scroll factor
  double opacity; // 0.1 to 1.0
  bool isMirrored;
  bool isVoiceActivated;
  int textColorHex;
  int backgroundColorHex;
  int highlightColorHex;
  int usedColorHex;
  bool highlightCurrentWord;
  int lookaheadWords; // 1-10 words to look ahead for voice matching
  int matchStrictness; // 1-3 consecutive words required to match
  int scrollAlignment; // 10, 20, 30, 40 (percentage from top)
  bool isBoldText; // Use bold font weight for teleprompter text

  // Camera Settings
  String cameraResolution; // 'low', 'medium', 'high', 'max'
  bool cameraEnableAudio; // true / false
  String cameraLensDirection; // 'front', 'back'
  bool mirrorCameraPreview; // true / false
  bool showGridOverlay; // true / false
  bool allowTapToFocus; // true / false (default false)

  // Speech Settings
  String speechLanguage; // e.g. 'en-us', 'es-es', 'si-lk'
  bool useSystemSttOnAndroid; // true (Apple/Google) or false (Vosk)

  PrompterSettings({
    this.fontSize = 24.0,
    this.scrollSpeed = 30.0,
    this.opacity = 0.8,
    this.isMirrored = false,
    this.isVoiceActivated = true,
    this.textColorHex = 0xFFFFFFFF,
    this.backgroundColorHex = 0xCC000000,
    this.highlightColorHex = 0xFFFFFF00, // Yellow default
    this.usedColorHex = 0xFF9E9E9E, // Grey default
    this.highlightCurrentWord = true,
    this.lookaheadWords = 5,
    this.matchStrictness = 2,
    this.scrollAlignment = 20,
    this.cameraResolution = 'high',
    this.cameraEnableAudio = true,
    this.cameraLensDirection = 'front',
    this.mirrorCameraPreview = false,
    this.showGridOverlay = false,
    this.allowTapToFocus = false,
    this.speechLanguage = 'en-us',
    this.useSystemSttOnAndroid = false,
    this.isBoldText = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'fontSize': fontSize,
      'scrollSpeed': scrollSpeed,
      'opacity': opacity,
      'isMirrored': isMirrored,
      'isVoiceActivated': isVoiceActivated,
      'textColorHex': textColorHex,
      'backgroundColorHex': backgroundColorHex,
      'highlightColorHex': highlightColorHex,
      'usedColorHex': usedColorHex,
      'highlightCurrentWord': highlightCurrentWord,
      'lookaheadWords': lookaheadWords,
      'matchStrictness': matchStrictness,
      'scrollAlignment': scrollAlignment,
      'cameraResolution': cameraResolution,
      'cameraEnableAudio': cameraEnableAudio,
      'cameraLensDirection': cameraLensDirection,
      'mirrorCameraPreview': mirrorCameraPreview,
      'showGridOverlay': showGridOverlay,
      'allowTapToFocus': allowTapToFocus,
      'speechLanguage': speechLanguage,
      'useSystemSttOnAndroid': useSystemSttOnAndroid,
      'isBoldText': isBoldText,
    };
  }

  factory PrompterSettings.fromMap(Map<String, dynamic> map) {
    return PrompterSettings(
      fontSize: (map['fontSize'] as num?)?.toDouble() ?? 24.0,
      scrollSpeed: (map['scrollSpeed'] as num?)?.toDouble() ?? 30.0,
      opacity: (map['opacity'] as num?)?.toDouble() ?? 0.8,
      isMirrored: map['isMirrored'] as bool? ?? false,
      isVoiceActivated: map['isVoiceActivated'] as bool? ?? true,
      textColorHex: map['textColorHex'] as int? ?? 0xFFFFFFFF,
      backgroundColorHex: map['backgroundColorHex'] as int? ?? 0xCC000000,
      highlightColorHex: map['highlightColorHex'] as int? ?? 0xFFFFFF00,
      usedColorHex: map['usedColorHex'] as int? ?? 0xFF9E9E9E,
      highlightCurrentWord: map['highlightCurrentWord'] as bool? ?? true,
      lookaheadWords: map['lookaheadWords'] as int? ?? 5,
      matchStrictness: map['matchStrictness'] as int? ?? 2,
      scrollAlignment: map['scrollAlignment'] as int? ?? 20,
      cameraResolution: map['cameraResolution'] as String? ?? 'high',
      cameraEnableAudio: map['cameraEnableAudio'] as bool? ?? true,
      cameraLensDirection: map['cameraLensDirection'] as String? ?? 'front',
      mirrorCameraPreview: map['mirrorCameraPreview'] as bool? ?? false,
      showGridOverlay: map['showGridOverlay'] as bool? ?? false,
      allowTapToFocus: map['allowTapToFocus'] as bool? ?? false,
      speechLanguage: map['speechLanguage'] as String? ?? 'en-us',
      useSystemSttOnAndroid: map['useSystemSttOnAndroid'] as bool? ?? false,
      isBoldText: map['isBoldText'] as bool? ?? true,
    );
  }

  String toJson() => json.encode(toMap());

  factory PrompterSettings.fromJson(String source) =>
      PrompterSettings.fromMap(json.decode(source));

  PrompterSettings copyWith({
    double? fontSize,
    double? scrollSpeed,
    double? opacity,
    bool? isMirrored,
    bool? isVoiceActivated,
    int? textColorHex,
    int? backgroundColorHex,
    int? highlightColorHex,
    int? usedColorHex,
    bool? highlightCurrentWord,
    int? lookaheadWords,
    int? matchStrictness,
    int? scrollAlignment,
    String? cameraResolution,
    bool? cameraEnableAudio,
    String? cameraLensDirection,
    bool? mirrorCameraPreview,
    bool? showGridOverlay,
    bool? allowTapToFocus,
    String? speechLanguage,
    bool? useSystemSttOnAndroid,
    bool? isBoldText,
  }) {
    return PrompterSettings(
      fontSize: fontSize ?? this.fontSize,
      scrollSpeed: scrollSpeed ?? this.scrollSpeed,
      opacity: opacity ?? this.opacity,
      isMirrored: isMirrored ?? this.isMirrored,
      isVoiceActivated: isVoiceActivated ?? this.isVoiceActivated,
      textColorHex: textColorHex ?? this.textColorHex,
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      highlightColorHex: highlightColorHex ?? this.highlightColorHex,
      usedColorHex: usedColorHex ?? this.usedColorHex,
      highlightCurrentWord: highlightCurrentWord ?? this.highlightCurrentWord,
      lookaheadWords: lookaheadWords ?? this.lookaheadWords,
      matchStrictness: matchStrictness ?? this.matchStrictness,
      scrollAlignment: scrollAlignment ?? this.scrollAlignment,
      cameraResolution: cameraResolution ?? this.cameraResolution,
      cameraEnableAudio: cameraEnableAudio ?? this.cameraEnableAudio,
      cameraLensDirection: cameraLensDirection ?? this.cameraLensDirection,
      mirrorCameraPreview: mirrorCameraPreview ?? this.mirrorCameraPreview,
      showGridOverlay: showGridOverlay ?? this.showGridOverlay,
      allowTapToFocus: allowTapToFocus ?? this.allowTapToFocus,
      speechLanguage: speechLanguage ?? this.speechLanguage,
      useSystemSttOnAndroid:
          useSystemSttOnAndroid ?? this.useSystemSttOnAndroid,
      isBoldText: isBoldText ?? this.isBoldText,
    );
  }
}
