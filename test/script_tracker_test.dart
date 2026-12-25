import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/models/script_word.dart';
import 'package:kind_teleprompter/services/script_tracker.dart';
import 'package:kind_teleprompter/services/speech_vocabulary.dart';

const metta =
    'May all beings be happy. May all beings be peaceful. '
    'May all beings be safe. May all beings be free.';

ScriptTracker tracker(String script) =>
    ScriptTracker(ScriptWord.parseScript(script));

/// Sends an utterance the way an engine does: growing one word at a time.
void say(ScriptTracker t, String text, {bool end = true}) {
  final words = text.split(' ');
  for (int i = 1; i <= words.length; i++) {
    t.update(words.take(i).join(' '));
  }
  if (end) t.update(text, isFinal: true);
}

void main() {
  test('perfect reading advances one word at a time', () {
    final t = tracker(metta);
    final words = metta.toLowerCase().replaceAll('.', '').split(' ');
    for (int i = 1; i <= words.length; i++) {
      t.update(words.take(i).join(' '));
      expect(t.currentIndex, i);
    }
  });

  test('revised guesses do not skip through repeated sentences', () {
    final t = tracker(metta);
    for (final heard in [
      'may all being',
      'may all beings',
      'may all beings be',
      'may all beings be hat',
      'may all beings be happen',
    ]) {
      t.update(heard);
      expect(t.currentIndex, lessThanOrEqualTo(5), reason: heard);
    }
    t.update('may all beings be happy', isFinal: true);
    expect(t.currentIndex, 5);
    t.update('may all beings be happy', isFinal: true); // sent twice
    expect(t.currentIndex, 5);
  });

  test('repeated words inside a sentence do not skip', () {
    final t = tracker(
      'We breathe in and we breathe out and then we breathe in again slowly.',
    );
    t.update('we breathe in');
    expect(t.currentIndex, 3);
    t.update('we breathe in an');
    t.update('we breathe in and');
    expect(t.currentIndex, 4);
    t.update('we breathe in and we breathe out');
    expect(t.currentIndex, 7);
  });

  test('each sentence as its own utterance', () {
    final t = tracker(metta);
    say(t, 'may all beings be happy');
    expect(t.currentIndex, 5);
    say(t, 'may all beings be');
    expect(t.currentIndex, 9);
    say(t, 'may all beings be safe');
    expect(t.currentIndex, 15);
  });

  test('passes over misheard Pali', () {
    final t = tracker(
      'Today we chant the Karaniya Metta Sutta together with Bhikkhus and '
      'Samaneras before breakfast.',
    );
    say(t, 'today we chant the carrying a matter suit a together with because');
    expect(t.currentIndex, greaterThanOrEqualTo(9));
    say(t, 'and some men are us before breakfast');
    expect(t.currentIndex, 14);
  });

  test('finds the reader after a long unrecognized passage', () {
    final pali = List.filled(40, 'itipi').join(' ');
    final t = tracker('We begin. $pali Now please sit down quietly.');
    say(t, 'we begin');
    say(t, '[unk] [unk] [unk]');
    say(t, 'now please sit down quietly');
    expect(t.currentIndex, 47);
  });

  test('goes back when a line is read again', () {
    final t = tracker(
      'Patience is the highest practice. Anger burns our own heart first. '
      'Kindness cools the mind.',
    );
    say(t, 'patience is the highest practice anger burns our own heart first');
    expect(t.currentIndex, 11);
    say(t, 'patience is the highest practice');
    expect(t.currentIndex, 5);
  });

  test('one ad-libbed word does not cause a jump', () {
    final t = tracker('Please sit down and relax before we open the window.');
    say(t, 'please sit window', end: false);
    expect(t.currentIndex, 2);
  });

  test('a tap ignores what was already heard', () {
    final t = tracker(metta);
    t.update('may all beings be happy');
    t.jumpTo(0);
    t.update('may all beings be happy');
    expect(t.currentIndex, 0);
    expect(t.lastMatchedIndex, isNull);
    t.update('may all beings be happy may all');
    expect(t.currentIndex, 2);
  });

  test('long speech without a break stays on track', () {
    final words = List.generate(300, (i) => 'w${'abcdefghij'[i % 10]}$i');
    final t = tracker(words.join(' '));
    say(t, words.join(' '), end: false);
    expect(t.currentIndex, 300);
  });

  test('hyphens and diacritics match plain speech', () {
    final t = tracker('Practice loving-kindness, called mettā, daily.');
    say(t, 'practice loving kindness called metta daily');
    expect(t.currentIndex, 5);
  });

  test('vocabulary keeps apostrophes and leaves out stage directions', () {
    final p = SpeechVocabulary.phrases('Don’t worry. [smile] Loving-kindness');
    expect(p, contains("don't worry"));
    expect(p, contains('loving kindness'));
    expect(p, isNot(contains('smile')));
  });

  test('knows when a command was read from the script', () {
    final t = tracker('Say "Loving Kindness Start" to begin recording.');
    say(t, 'say loving kindness start', end: false);
    expect(t.justRead('loving kindness start'), isTrue);
    expect(t.justRead('loving kindness stop'), isFalse);
    expect(tracker(metta).justRead('loving kindness start'), isFalse);
  });
}
