import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/services/recording_store.dart';

void main() {
  late Directory root;
  late RecordingStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('recordings');
    store = RecordingStore(
      keepIn: () async => root,
      shareFrom: () async => root,
    );
  });
  tearDown(() => root.delete(recursive: true));

  Future<File> record(String text) =>
      File('${root.path}/REC.mp4').writeAsString(text);

  test('a kept recording survives until discarded', () async {
    final kept = await store.keep((await record('one')).path);
    final second = await store.keep((await record('two')).path);
    expect(kept.path, isNot(second.path));

    final unsaved = await RecordingStore(keepIn: () async => root).unsaved();
    expect(unsaved, hasLength(2));
    expect(await kept.readAsString(), 'one');

    await store.discard(kept);
    expect(await store.unsaved(), hasLength(1));
  });

  test('an empty recording is an error', () async {
    final empty = await record('');
    expect(store.keep(empty.path), throwsA(isA<FileSystemException>()));
  });

  test('a failed save keeps the recording', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final kept = await store.keep((await record('one')).path);
    final result = await store.save(kept); // No gallery in tests.
    expect(result.saved, isFalse);
    expect(await store.unsaved(), hasLength(1));
  });
}
