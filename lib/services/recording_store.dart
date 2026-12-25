import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class SaveResult {
  const SaveResult({
    required this.inGallery,
    this.downloadPath,
    required this.file,
  });

  final bool inGallery;
  final String? downloadPath;

  /// A copy that can still be shared.
  final File file;

  bool get saved => inGallery || downloadPath != null;
}

/// Keeps every recording safe until the user has saved or deleted it.
class RecordingStore {
  RecordingStore({
    Future<Directory> Function()? keepIn,
    Future<Directory> Function()? shareFrom,
  }) : _keepIn = keepIn ?? getApplicationSupportDirectory,
       _shareFrom = shareFrom ?? getTemporaryDirectory;

  static const _channel = MethodChannel(
    'org.americanmonk.kindteleprompter/recordings',
  );
  static const _album = 'PrompterApp';

  final Future<Directory> Function() _keepIn;
  final Future<Directory> Function() _shareFrom;

  Future<Directory> _folder(Future<Directory> Function() root, String name) =>
      root().then((d) => Directory('${d.path}/$name').create(recursive: true));

  /// Moves a finished recording out of the cache, which the system may empty.
  Future<File> keep(String path) async {
    final source = File(path);
    if (!await source.exists() || await source.length() == 0) {
      throw const FileSystemException('The recording is empty');
    }
    final folder = await _folder(_keepIn, 'unsaved_recordings');
    final stamp = DateTime.now()
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(RegExp('[-:]'), '')
        .replaceAll('T', '_');
    var target = File('${folder.path}/Prompter_$stamp.mp4');
    for (int i = 2; await target.exists(); i++) {
      target = File('${folder.path}/Prompter_${stamp}_$i.mp4');
    }
    return _move(source, target);
  }

  /// Recordings that were neither saved nor deleted, oldest first.
  Future<List<File>> unsaved() async {
    final folder = await _folder(_keepIn, 'unsaved_recordings');
    final files = await folder
        .list()
        .where((f) => f is File && f.path.endsWith('.mp4'))
        .cast<File>()
        .toList();
    return files..sort((a, b) => a.path.compareTo(b.path));
  }

  /// Saves beside the phone's own camera videos. If that fails on Android, it
  /// uses Downloads. The kept copy is only released once a save has worked.
  Future<SaveResult> save(File file) async {
    var inGallery = false;
    try {
      if (Platform.isAndroid) {
        // Only Android 9 and older ask for this.
        if (await _channel.invokeMethod<bool>('needsStoragePermission') ??
            false) {
          await Permission.storage.request();
        }
        // gallery_saver_plus reports success on Android even when it fails.
        final result = await _channel.invokeMethod<bool>('saveVideo', {
          'path': file.path,
        });
        inGallery = result ?? false;
      } else {
        inGallery =
            await GallerySaver.saveVideo(file.path, albumName: _album) ?? false;
      }
    } catch (e) {
      debugPrint('Gallery save failed: $e');
    }

    final downloadPath = inGallery ? null : await _saveToDownloads(file);
    if (!inGallery && downloadPath == null) {
      return SaveResult(inGallery: false, file: file);
    }
    return SaveResult(
      inGallery: inGallery,
      downloadPath: downloadPath,
      file: await _release(file),
    );
  }

  Future<void> discard(File file) async {
    if (await file.exists()) await file.delete();
  }

  Future<String?> _saveToDownloads(File file) async {
    if (!Platform.isAndroid) return null;
    final folder = Directory('/storage/emulated/0/Download');
    final target = File('${folder.path}/${file.uri.pathSegments.last}');
    try {
      if (!await folder.exists()) return null;
      await file.copy(target.path);
      if (await target.length() == await file.length()) return target.path;
    } catch (e) {
      debugPrint('Downloads save failed: $e');
    }
    try {
      if (await target.exists()) await target.delete();
    } catch (_) {}
    return null;
  }

  /// Leaves one saved recording in the cache so it can be shared.
  Future<File> _release(File file) async {
    try {
      final folder = await _folder(_shareFrom, 'last_recording');
      await for (final old in folder.list()) {
        await old.delete();
      }
      return await _move(
        file,
        File('${folder.path}/${file.uri.pathSegments.last}'),
      );
    } catch (e) {
      debugPrint('Could not move saved recording: $e');
      return file;
    }
  }

  Future<File> _move(File source, File target) async {
    try {
      return await source.rename(target.path);
    } on FileSystemException {
      final copy = await source.copy(target.path);
      await source.delete();
      return copy;
    }
  }
}
