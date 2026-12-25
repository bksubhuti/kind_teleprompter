import 'dart:async';
import 'package:flutter/material.dart';

/// A red dot and the recorded time, not counting pauses.
class RecordingBadge extends StatefulWidget {
  const RecordingBadge({super.key, required this.time, required this.isPaused});

  final Stopwatch time;
  final bool isPaused;

  static String format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final rest = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return d.inHours > 0 ? '${d.inHours}:$rest' : rest;
  }

  @override
  State<RecordingBadge> createState() => _RecordingBadgeState();
}

class _RecordingBadgeState extends State<RecordingBadge> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 250),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isPaused ? Colors.amberAccent : Colors.red;
    final time = RecordingBadge.format(widget.time.elapsed);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            widget.isPaused ? Icons.pause : Icons.fiber_manual_record,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            widget.isPaused ? '$time  PAUSED' : time,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
