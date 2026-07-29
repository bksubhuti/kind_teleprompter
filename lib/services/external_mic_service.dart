import 'dart:async';
import 'package:flutter/services.dart';

/// Service to detect external microphones (USB-C, Bluetooth, wired headset)
/// via platform channel to Android's AudioManager.
class ExternalMicService {
  static const _channel =
      MethodChannel('org.americanmonk.kind_teleprompter/audio_devices');

  Timer? _pollTimer;
  bool _hasExternalMic = false;
  String? _micName;

  bool get hasExternalMic => _hasExternalMic;
  String? get micName => _micName;

  /// Callback when external mic status changes
  Function(bool hasExternalMic, String? micName)? onStatusChanged;

  /// Check once if an external mic is connected
  Future<bool> checkExternalMic() async {
    try {
      _hasExternalMic = await _channel.invokeMethod<bool>('hasExternalMic') ?? false;
      if (_hasExternalMic) {
        _micName = await _channel.invokeMethod<String?>('getExternalMicName');
      } else {
        _micName = null;
      }
    } catch (e) {
      _hasExternalMic = false;
      _micName = null;
    }
    return _hasExternalMic;
  }

  /// Start polling for external mic changes (every 2 seconds)
  void startPolling() {
    _pollTimer?.cancel();
    // Check immediately
    _poll();
    // Then poll every 2 seconds
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  Future<void> _poll() async {
    final oldStatus = _hasExternalMic;
    await checkExternalMic();
    if (_hasExternalMic != oldStatus) {
      onStatusChanged?.call(_hasExternalMic, _micName);
    }
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void dispose() {
    stopPolling();
  }
}
