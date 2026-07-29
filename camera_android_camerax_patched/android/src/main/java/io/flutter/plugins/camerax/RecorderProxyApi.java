// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

package io.flutter.plugins.camerax;

import android.media.MediaRecorder;
import android.util.Log;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.camera.video.FileOutputOptions;
import androidx.camera.video.PendingRecording;
import androidx.camera.video.QualitySelector;
import androidx.camera.video.Recorder;
import java.io.File;
import java.lang.reflect.Method;

/**
 * ProxyApi implementation for {@link Recorder}. This class may handle instantiating native object
 * instances that are attached to a Dart instance or handle method calls on the associated native
 * class or an instance of that class.
 */
class RecorderProxyApi extends PigeonApiRecorder {
  private static final String TAG = "RecorderProxyApi";

  RecorderProxyApi(@NonNull ProxyApiRegistrar pigeonRegistrar) {
    super(pigeonRegistrar);
  }

  @NonNull
  @Override
  public ProxyApiRegistrar getPigeonRegistrar() {
    return (ProxyApiRegistrar) super.getPigeonRegistrar();
  }

  @NonNull
  @Override
  public Recorder pigeon_defaultConstructor(
      @Nullable Long aspectRatio,
      @Nullable Long targetVideoEncodingBitRate,
      @Nullable QualitySelector qualitySelector) {
    final Recorder.Builder builder = new Recorder.Builder();
    if (aspectRatio != null) {
      builder.setAspectRatio(aspectRatio.intValue());
    }
    if (targetVideoEncodingBitRate != null) {
      builder.setTargetVideoEncodingBitRate(targetVideoEncodingBitRate.intValue());
    }
    if (qualitySelector != null) {
      builder.setQualitySelector(qualitySelector);
    }

    // Force AudioSource.MIC instead of default CAMCORDER via reflection.
    // CAMCORDER is hardwired to the internal mic on most devices and ignores
    // external USB-C microphones (e.g. Hollyland Lark M2).
    // MIC follows the system's default audio routing which picks up USB peripherals
    // when connected, and falls back to internal mic when not.
    try {
      Method setAudioSource = Recorder.Builder.class.getDeclaredMethod("setAudioSource", int.class);
      setAudioSource.setAccessible(true);
      setAudioSource.invoke(builder, MediaRecorder.AudioSource.MIC);
      Log.d(TAG, "Successfully set AudioSource to MIC for external mic support");
    } catch (Exception e) {
      Log.w(TAG, "Could not set AudioSource.MIC via reflection, using default: " + e.getMessage());
    }

    return builder.build();
  }

  @Override
  public long getAspectRatio(Recorder pigeonInstance) {
    return pigeonInstance.getAspectRatio();
  }

  @Override
  public long getTargetVideoEncodingBitRate(Recorder pigeonInstance) {
    return pigeonInstance.getTargetVideoEncodingBitRate();
  }

  @NonNull
  @Override
  public PendingRecording prepareRecording(Recorder pigeonInstance, @NonNull String path) {
    final File temporaryCaptureFile = openTempFile(path);
    final FileOutputOptions fileOutputOptions =
        new FileOutputOptions.Builder(temporaryCaptureFile).build();

    final PendingRecording pendingRecording =
        pigeonInstance.prepareRecording(getPigeonRegistrar().getContext(), fileOutputOptions);

    return pendingRecording;
  }

  @NonNull
  File openTempFile(@NonNull String path) {
    try {
      return new File(path);
    } catch (NullPointerException | SecurityException e) {
      throw new RuntimeException(e);
    }
  }

  @NonNull
  @Override
  public QualitySelector getQualitySelector(@NonNull Recorder pigeonInstance) {
    return pigeonInstance.getQualitySelector();
  }
}
