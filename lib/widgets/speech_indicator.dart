import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class SpeechIndicator extends StatelessWidget {
  final bool isListening;
  final ValueListenable<String> recognizedTextListenable;
  final ValueListenable<double> soundLevelListenable;
  final VoidCallback onToggleListen;

  const SpeechIndicator({
    super.key,
    required this.isListening,
    required this.recognizedTextListenable,
    required this.soundLevelListenable,
    required this.onToggleListen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isListening
              ? Colors.redAccent.withValues(alpha: 0.8)
              : Colors.white24,
          width: 1.5,
        ),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: recognizedTextListenable,
        builder: (context, recognizedText, child) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onToggleListen,
                borderRadius: BorderRadius.circular(15),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: (isListening ? Colors.redAccent : Colors.grey)
                        .withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isListening ? Icons.mic : Icons.mic_off,
                    color: isListening ? Colors.redAccent : Colors.white70,
                    size: 16,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isListening ? 'VF:' : 'Voice OFF',
                style: TextStyle(
                  color: isListening ? Colors.white : Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isListening && recognizedText.isNotEmpty) ...[
                const SizedBox(width: 4),
                Container(height: 10, width: 1, color: Colors.white24),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '"$recognizedText"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
