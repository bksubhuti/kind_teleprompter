import 'package:shared_preferences/shared_preferences.dart';
import '../models/script.dart';
import '../models/prompter_settings.dart';

class StorageService {
  static const String _scriptsKey = 'prompter_scripts_list';
  static const String _settingsKey = 'prompter_settings_key';

  static Future<List<Script>> loadScripts() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String>? rawList = prefs.getStringList(_scriptsKey);

    if (rawList == null || rawList.isEmpty) {
      // Create initial sample scripts
      final defaultScripts = [
        Script(
          id: '1',
          title: '🎤 Welcome & Voice Commands Demo',
          content: '''Welcome to the Free Floating Voice Teleprompter!

This teleprompter is designed to follow your spoken voice in real time as you record videos.

You can say:
- "START" or "PLAY" to start auto scrolling.
- "PAUSE" or "STOP" to pause scrolling.
- "FASTER" or "SLOWER" to adjust speed.

Or simply read your script aloud! The voice tracking engine matches your spoken words and automatically keeps your script aligned right where you are reading.

Features included:
1. Floating overlay window over your camera app.
2. Built-in HD Video Recorder.
3. Customizable text font size, background opacity, and color.
4. Horizontal mirror mode for beam splitter rigs.
5. Gemini AI speech optimization.

Try reading this sentence now to watch the voice tracking in action!''',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
        Script(
          id: '2',
          title: '🎬 Product Presentation Script',
          content: '''Hello everyone and welcome to today's update.

Today I am thrilled to introduce our new voice activated floating teleprompter application.

Whether you are creating content for YouTube, TikTok, or professional broadcasts, this tool allows you to read your script fluently without taking your eyes off the lens.

Key highlights include:
- Zero-lag real-time voice detection.
- Adjustable floating window on top of any video recording app.
- Gemini AI integration for smart speech analysis.

Thank you for watching and let's get started!''',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      ];

      await saveScripts(defaultScripts);
      return defaultScripts;
    }

    return rawList.map((item) => Script.fromJson(item)).toList();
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
