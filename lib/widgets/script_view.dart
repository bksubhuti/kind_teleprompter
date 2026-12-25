import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/script_word.dart';

/// Where the reader is: the next word to say and the word to highlight.
typedef ReadingPosition = ({int current, int highlight});

/// The script text, one tappable widget per word.
///
/// Word widgets are kept and only those whose color changes are replaced, so
/// following the reader costs the same in a long script as in a short one.
class ScriptView extends StatefulWidget {
  const ScriptView({
    super.key,
    required this.words,
    required this.position,
    required this.wordKeys,
    required this.onWordTap,
    required this.fontSize,
    required this.isBold,
    required this.highlight,
    required this.textColor,
    required this.usedColor,
    required this.highlightColor,
  });

  final List<ScriptWord> words;
  final ValueListenable<ReadingPosition> position;

  /// One key per word, for scrolling to it.
  final List<GlobalKey> wordKeys;
  final ValueChanged<int> onWordTap;
  final double fontSize;
  final bool isBold;
  final bool highlight;
  final Color textColor;
  final Color usedColor;
  final Color highlightColor;

  @override
  State<ScriptView> createState() => _ScriptViewState();
}

class _ScriptViewState extends State<ScriptView> {
  List<Widget> _children = [];
  late ReadingPosition _shown;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_follow);
    _buildAll();
  }

  @override
  void didUpdateWidget(ScriptView old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      old.position.removeListener(_follow);
      widget.position.addListener(_follow);
    }
    if (old.words != widget.words ||
        old.fontSize != widget.fontSize ||
        old.isBold != widget.isBold ||
        old.highlight != widget.highlight ||
        old.textColor != widget.textColor ||
        old.usedColor != widget.usedColor ||
        old.highlightColor != widget.highlightColor) {
      _buildAll();
    }
  }

  @override
  void dispose() {
    widget.position.removeListener(_follow);
    super.dispose();
  }

  void _buildAll() {
    _shown = widget.position.value;
    _children = [for (int i = 0; i < widget.words.length; i++) _word(i)];
  }

  void _follow() {
    final before = _shown;
    final now = widget.position.value;
    if (before == now) return;
    setState(() {
      _shown = now;
      // Wrap compares lists by identity, so it needs a new one.
      _children = List.of(_children);
      final low = before.highlight < now.highlight ? before : now;
      final high = before.highlight < now.highlight ? now : before;
      for (int i = low.highlight; i <= high.highlight; i++) {
        if (i < _children.length) _children[i] = _word(i);
      }
    });
  }

  Color _color(int index) {
    if (!widget.highlight) return widget.textColor;
    if (widget.words[index].skip || index < _shown.highlight) {
      return widget.usedColor;
    }
    return index == _shown.highlight ? widget.highlightColor : widget.textColor;
  }

  Widget _word(int index) {
    final word = widget.words[index];
    if (word.isBreak) return const SizedBox(width: double.infinity, height: 24);

    return GestureDetector(
      key: widget.wordKeys[index],
      onTap: () => widget.onWordTap(index),
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        style: TextStyle(
          fontSize: widget.fontSize,
          color: _color(index),
          fontWeight: widget.isBold ? FontWeight.bold : FontWeight.normal,
          height: 1.5,
        ),
        child: Text('${word.word} '),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(children: _children);
}
