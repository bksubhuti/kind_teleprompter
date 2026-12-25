import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/models/script_word.dart';
import 'package:kind_teleprompter/widgets/recording_badge.dart';
import 'package:kind_teleprompter/widgets/script_view.dart';

void main() {
  testWidgets('colors follow the reader, forwards and back', (tester) async {
    final position = ValueNotifier<ReadingPosition>((current: 0, highlight: 0));
    final keys = List.generate(5, (_) => GlobalKey());
    int? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: ScriptView(
          words: ScriptWord.parseScript('one two three four five'),
          position: position,
          wordKeys: keys,
          onWordTap: (i) => tapped = i,
          fontSize: 20,
          isBold: false,
          highlight: true,
          textColor: Colors.white,
          usedColor: Colors.grey,
          highlightColor: Colors.yellow,
        ),
      ),
    );

    List<Color?> colors() => [
      for (final w in tester.widgetList<AnimatedDefaultTextStyle>(
        find.descendant(
          of: find.byType(ScriptView),
          matching: find.byType(AnimatedDefaultTextStyle),
        ),
      ))
        w.style.color,
    ];
    const used = Colors.grey, now = Colors.yellow, next = Colors.white;
    expect(colors(), [now, next, next, next, next]);

    position.value = (current: 4, highlight: 3);
    await tester.pump();
    expect(colors(), [used, used, used, now, next]);
    expect(
      find.descendant(of: find.byKey(keys[4]), matching: find.text('five ')),
      findsOneWidget,
    );

    position.value = (current: 2, highlight: 1);
    await tester.pump();
    expect(colors(), [used, now, next, next, next]);

    await tester.tap(find.text('four '));
    expect(tapped, 3);
  });

  test('recording time', () {
    expect(RecordingBadge.format(const Duration(seconds: 75)), '01:15');
    expect(
      RecordingBadge.format(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });
}
