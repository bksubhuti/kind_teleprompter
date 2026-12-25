package org.americanmonk.kindteleprompter

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread
import cl.puntito.simple_pip_mode.PipCallbackHelperActivityWrapper

class MainActivity: PipCallbackHelperActivityWrapper() {
    private val CHANNEL = "org.americanmonk.kindteleprompter/audio_devices"
    private val RECORDINGS_CHANNEL = "org.americanmonk.kindteleprompter/recordings"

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RECORDINGS_CHANNEL).setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            if (call.method == "needsStoragePermission") {
                result.success(needsStoragePermission())
            } else if (call.method != "saveVideo" || path == null) {
                result.notImplemented()
            } else {
                thread {
                    val saved = try {
                        saveVideo(path)
                    } catch (e: Exception) {
                        Log.e("KindTeleprompter", "Saving video failed", e)
                        false
                    }
                    runOnUiThread { result.success(saved) }
                }
            }
        }
    }

    /** Copies a video beside the phone's own camera videos. True only if every byte arrived. */
    private fun saveVideo(path: String): Boolean {
        val source = File(path)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return saveVideoLegacy(source)

        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, source.name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_DCIM}/Camera")
            put(MediaStore.Video.Media.DATE_TAKEN, System.currentTimeMillis())
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = contentResolver.insert(collection, values) ?: return false
        try {
            val output = contentResolver.openOutputStream(uri) ?: throw IOException("No output")
            val copied = output.use { out -> source.inputStream().use { it.copyTo(out) } }
            if (copied != source.length()) throw IOException("Only $copied bytes copied")
            val ready = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            if (contentResolver.update(uri, ready, null, null) != 1) throw IOException("Not published")
            return true
        } catch (e: Exception) {
            Log.e("KindTeleprompter", "Saving video failed", e)
            contentResolver.delete(uri, null, null)
            return false
        }
    }

    private fun needsStoragePermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED

    /** Android 9 and older write to the Camera folder directly. */
    @Suppress("DEPRECATION")
    private fun saveVideoLegacy(source: File): Boolean {
        if (needsStoragePermission()) return false
        val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DCIM), "Camera")
        val target = File(folder, source.name)
        try {
            folder.mkdirs()
            source.copyTo(target, overwrite = true)
            if (target.length() != source.length()) throw IOException("Incomplete copy")
            MediaScannerConnection.scanFile(this, arrayOf(target.path), arrayOf("video/mp4"), null)
            return true
        } catch (e: IOException) {
            Log.e("KindTeleprompter", "Saving video failed", e)
            target.delete()
            return false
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
