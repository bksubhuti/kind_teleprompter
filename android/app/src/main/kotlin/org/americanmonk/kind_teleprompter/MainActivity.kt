package org.americanmonk.kind_teleprompter

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import cl.puntito.simple_pip_mode.PipCallbackHelperActivityWrapper

class MainActivity: PipCallbackHelperActivityWrapper() {
    private val CHANNEL = "org.americanmonk.kind_teleprompter/audio_devices"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasExternalMic" -> {
                    result.success(hasExternalMicrophone())
                }
                "getExternalMicName" -> {
                    result.success(getExternalMicrophoneName())
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun hasExternalMicrophone(): Boolean {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        return devices.any { isExternalMic(it) }
    }

    private fun getExternalMicrophoneName(): String? {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        val externalMic = devices.firstOrNull { isExternalMic(it) }
        return externalMic?.productName?.toString()
    }

    private fun isExternalMic(device: AudioDeviceInfo): Boolean {
        return device.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
               device.type == AudioDeviceInfo.TYPE_USB_ACCESSORY ||
               device.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
               device.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
               device.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO
    }
}
