import 'package:flutter/services.dart';
import 'dart:io';

class IOSPip {
  static const MethodChannel _channel = MethodChannel(
    'kind_teleprompter/ios_pip',
  );

  /// Starts the PiP window
  static Future<void> startPiP() async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod('startPiP');
  }

  /// Stops the PiP window
  static Future<void> stopPiP() async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod('stopPiP');
  }

  /// Updates the text displayed in the PiP window
  static Future<void> updateText(String text) async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod('updateText', {'text': text});
  }

  /// Updates the scroll progress (0.0 to 1.0)
  static Future<void> updateProgress(double progress) async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod('updateProgress', {'progress': progress});
  }

  /// Checks if PiP is currently active
  static Future<bool> isPiPActive() async {
    if (!Platform.isIOS) return false;
    final bool isActive = await _channel.invokeMethod('isPiPActive');
    return isActive;
  }
}
