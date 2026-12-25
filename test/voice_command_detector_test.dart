import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/services/voice_command_detector.dart';

void main() {
  late VoiceCommandDetector d;
  setUp(() => d = VoiceCommandDetector());

  /// Sends an utterance growing by one word, and lists the commands reported.
  List<VoiceCommand> say(String text, {bool end = true}) {
    final words = text.split(' ');
    final found = <VoiceCommand?>[
      for (int i = 1; i <= words.length; i++) d.update(words.take(i).join(' ')),
      if (end) d.update(text, isFinal: true),
    ];
    return found.nonNulls.toList();
  }

  test('each command is reported once', () {
    expect(say('loving kindness start'), [VoiceCommand.start]);
    expect(say('loving kindness pause'), [VoiceCommand.pause]);
    expect(say('loving kindness resume'), [VoiceCommand.resume]);
    expect(say('loving kindness stop'), [VoiceCommand.stop]);
  });

  test('the same command works twice in a row', () {
    expect(say('loving kindness stop'), [VoiceCommand.stop]);
    expect(say('loving kindness stop'), [VoiceCommand.stop]);
  });

  test('several commands and script words in one utterance', () {
    expect(
      say(
        'loving kindness start may all beings be happy '
        'loving kindness stop loving kindness stop',
      ),
      [VoiceCommand.start, VoiceCommand.stop, VoiceCommand.stop],
    );
  });

  test('revisions and double finals do not repeat a command', () {
    expect(d.update('loving kindness start'), VoiceCommand.start);
    expect(d.update('loving kindness'), isNull);
    expect(d.update('loving kindness start'), isNull);
    expect(d.update('loving kindness start may all'), isNull);
    expect(d.update('loving kindness start', isFinal: true), isNull);
    expect(d.update('loving kindness start', isFinal: true), isNull);
  });

  test('a corrected word is reported', () {
    expect(d.update('loving kindness start'), VoiceCommand.start);
    expect(d.update('loving kindness stop'), VoiceCommand.stop);
  });

  test('hyphens and joined words', () {
    expect(say('Loving-kindness start.'), [VoiceCommand.start]);
    expect(say('lovingkindness pose'), [VoiceCommand.pause]);
  });

  test('ordinary script text is not a command', () {
    expect(say('practice loving kindness because we start today'), isEmpty);
  });
}
