import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/services/storage_service.dart';
import 'package:kind_teleprompter/services/voice_command_detector.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('updating the welcome script keeps the user\'s edits', () async {
    SharedPreferences.setMockInitialValues({});
    final fresh = (await StorageService.loadScripts()).first;
    expect(VoiceCommandDetector().update(fresh.content), isNull);

    const old =
        'My own intro.\n3. Voice Commands: Say "Loving Kindness Start", '
        '"Loving Kindness Stop", "Loving Kindness Pause", or "Loving Kindness '
        'Resume " while reading to control the camera entirely hands-free!';
    SharedPreferences.setMockInitialValues({
      'prompter_scripts_list': [fresh.copyWith(content: old).toJson()],
      'default_scripts_version': 2,
    });
    final updated = await StorageService.loadScripts();
    expect(updated, hasLength(1)); // Deleted scripts stay deleted.
    expect(updated.first.content, startsWith('My own intro.'));
    expect(updated.first.content, contains('followed by start, stop'));
    expect(updated.first.content, isNot(contains('Loving Kindness Stop')));
  });
}
