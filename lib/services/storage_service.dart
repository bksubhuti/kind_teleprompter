import 'package:shared_preferences/shared_preferences.dart';
import '../models/script.dart';
import '../models/prompter_settings.dart';

class StorageService {
  static const String _scriptsKey = 'prompter_scripts_list';
  static const String _settingsKey = 'prompter_settings_key';
  static const String _defaultScriptsVersionKey = 'default_scripts_version';
  static const int _currentDefaultScriptsVersion = 3;

  static const String _voiceCommandsText =
      '3. Voice Commands: Control the camera hands-free! '
      'Say "loving kindness", followed by start, stop, pause or resume. '
      'Try it when you finish reading this script.';
  static const String _voiceCommandsTextV2 =
      '3. Voice Commands: Say "Loving Kindness Start", '
      '"Loving Kindness Stop", "Loving Kindness Pause", or '
      '"Loving Kindness Resume " while reading to control the camera '
      'entirely hands-free!';

  static Future<List<Script>> loadScripts() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String>? rawList = prefs.getStringList(_scriptsKey);
    final int defaultScriptsVersion =
        prefs.getInt(_defaultScriptsVersionKey) ?? 0;

    final defaultScripts = [
      Script(
        id: '1',
        title: '🎤 Welcome & Features Demo',
        content:
            '''Welcome to Kind Teleprompter!

This teleprompter is designed to follow your spoken voice in real time as you record videos.

Simply read your script aloud! The completely offline voice tracking engine matches your spoken words and automatically keeps your script aligned right where you are reading.

Available Features:
1. Completely Offline Voice Tracking for privacy and reliability.
2. Built-in Video Recorder with front and back camera support, and camera exposure locking.
$_voiceCommandsText
4. Tap Navigation: Tap on any word in the teleprompter to instantly jump to that place in the script.
5. Quick Script Creation: Kind Teleprompter accepts "shares"! Simply select any text from WhatsApp or other apps, tap "Share", and select Kind Teleprompter to automatically create a new script.
6. Adjustable Video Resolution settings, Customizable text display, and Advanced voice tracking controls.

If highlighting lag distracts you, you can turn it off in the settings.

Note: The floating window (PIP) feature was removed due to technical challenges, such as audio conflicts on Android and strict PIP limitations on iOS.

Try reading this sentence now to watch the voice tracking in action!''',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
      Script(
        id: '2',
        title: 'Loving-Kindness: 11 Benefits',
        content: '''
You should practice loving-kindness because you will get many benefits. The Buddha lists eleven benefits in the Mettānisaṃsa Sutta, but here are the ones that matter most for daily life.
First, your daily rest completely changes. When you cultivate genuine goodwill toward all beings, you fall asleep easily, wake up feeling refreshed, and no longer suffer from nightmares or restless thoughts.
Second, your connection with the world around you changes. Human beings will naturally love and trust you, and non-human beings will feel calm and safe in your presence. On top of that, mind-made protections arise to one with a mind steeped in love.
Third, your mind and body reflect this inner peace. Your mental focus sharpens, allowing you to enter deep concentration with ease. Your facial expression becomes radiant and serene, putting everyone around you at ease.
Finally, when the end of your life approaches, you pass away without confusion, remaining peaceful and mindful. Because of that serene state of mind, you set up a happy new existence in a peaceful heavenly realm.
Start cultivating goodwill today—for yourself, for those you love, and for all beings everywhere.''',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    ];

    if (rawList == null || rawList.isEmpty) {
      // Create initial sample scripts
      await saveScripts(defaultScripts);
      await prefs.setInt(
        _defaultScriptsVersionKey,
        _currentDefaultScriptsVersion,
      );
      return defaultScripts;
    }

    List<Script> scripts = rawList
        .map((item) => Script.fromJson(item))
        .toList();

    if (defaultScriptsVersion == 2) {
      // Only this line changed, so leave the user's own edits alone.
      final index = scripts.indexWhere((s) => s.id == '1');
      if (index >= 0) {
        scripts[index] = scripts[index].copyWith(
          content: scripts[index].content.replaceFirst(
            _voiceCommandsTextV2,
            _voiceCommandsText,
          ),
        );
        await saveScripts(scripts);
      }
      await prefs.setInt(
        _defaultScriptsVersionKey,
        _currentDefaultScriptsVersion,
      );
    } else if (defaultScriptsVersion < _currentDefaultScriptsVersion) {
      bool updated = false;
      for (final defaultScript in defaultScripts) {
        final index = scripts.indexWhere((s) => s.id == defaultScript.id);
        if (index >= 0) {
          // Update title and content of existing default script
          scripts[index] = scripts[index].copyWith(
            title: defaultScript.title,
            content: defaultScript.content,
            updatedAt: DateTime.now(),
          );
          updated = true;
        } else {
          // Re-insert the default script if it's missing (e.g. was deleted)
          if (defaultScript.id == '1') {
            scripts.insert(0, defaultScript);
          } else {
            scripts.add(defaultScript);
          }
          updated = true;
        }
      }

      if (updated) {
        await saveScripts(scripts);
      }
      await prefs.setInt(
        _defaultScriptsVersionKey,
        _currentDefaultScriptsVersion,
      );
    }

    return scripts;
  }

  static Future<void> saveScripts(List<Script> scripts) async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> rawList = scripts.map((s) => s.toJson()).toList();
    await prefs.setStringList(_scriptsKey, rawList);
  }

  static Future<void> saveScript(Script script) async {
    final scripts = await loadScripts();
    final index = scripts.indexWhere((s) => s.id == script.id);
    if (index >= 0) {
      scripts[index] = script;
    } else {
      scripts.insert(0, script);
    }
    await saveScripts(scripts);
  }

  static Future<void> deleteScript(String id) async {
    if (id == '1' || id == '2') return; // Prevent deleting the default scripts
    final scripts = await loadScripts();
    scripts.removeWhere((s) => s.id == id);
    await saveScripts(scripts);
  }

  static Future<PrompterSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_settingsKey);
    if (raw == null) {
      return PrompterSettings();
    }
    try {
      return PrompterSettings.fromJson(raw);
    } catch (_) {
      return PrompterSettings();
    }
  }

  static Future<void> saveSettings(PrompterSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.toJson());
  }
}
