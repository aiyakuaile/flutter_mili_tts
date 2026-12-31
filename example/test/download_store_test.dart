// Regression tests for the two user-reported download-state bugs:
// 1. 全部下载 must attempt every not-yet-downloaded file (a failure
//    on one row must not silently skip the rest).
// 2. After downloads complete, the demo page must flip from 未下载
//    to ready immediately, without an app refresh.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_mili_tts_example/download_store.dart';
import 'package:flutter_mili_tts_example/main.dart';
import 'package:flutter_mili_tts_example/model_defs.dart';

void main() {
  group('DownloadStore.downloadAll', () {
    test('attempts every file and marks all downloaded', () async {
      final attempted = <String>[];
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async {
          attempted.add(f.localName);
          onProgress(const DlProgress(0.5));
          onProgress(const DlProgress(1));
        },
      );
      await store.init();
      expect(store.allDownloaded, isFalse);
      await store.downloadAll();
      expect(attempted, modelFiles.map((f) => f.localName).toList());
      expect(store.allDownloaded, isTrue);
      expect(store.readyFor(voiceFiles.first), isTrue);
      expect(store.summary, contains('全部下载完成'));
    });

    test('one failure does not skip the remaining files', () async {
      final attempted = <String>[];
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async {
          attempted.add(f.localName);
          if (f == modelFiles.first) throw Exception('network down');
        },
      );
      await store.init();
      await store.downloadAll();
      expect(attempted.length, modelFiles.length);
      expect(store.stateOf(modelFiles.first).status,
          FileDownloadStatus.failed);
      expect(store.stateOf(modelFiles.first).error, contains('network down'));
      for (final f in modelFiles.skip(1)) {
        expect(store.isDownloaded(f), isTrue, reason: f.localName);
        expect(store.stateOf(f).error, isNull, reason: f.localName);
      }
      expect(store.summary, contains('失败'));
    });

    test('already-downloaded files are skipped, not re-downloaded',
        () async {
      var downloads = 0;
      final store = DownloadStore(
        checkFile: (f) async => f != yomiFile,
        downloadFile: (f, onProgress) async => downloads++,
      );
      await store.init();
      await store.downloadAll();
      expect(downloads, 1);
      expect(store.allDownloaded, isTrue);
    });

    test('init does not overwrite a download settled during check',
        () async {
      late final DownloadStore store;
      store = DownloadStore(
        checkFile: (f) async {
          // Simulate a download finishing while init is checking.
          if (f == modelFiles.first) {
            await store.download(f);
          }
          return false;
        },
        downloadFile: (f, onProgress) async {},
      );
      await store.init();
      expect(store.isDownloaded(modelFiles.first), isTrue);
    });
  });

  testWidgets('demo page flips from 未下载 to ready after download-all, '
      'without restart', (tester) async {
    final store = DownloadStore(
      checkFile: (_) async => false,
      downloadFile: (f, onProgress) async {
        onProgress(const DlProgress(1));
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: HomePage(store: store)),
    );
    await tester.pump();
    expect(find.text('模型还没下载完'), findsOneWidget);
    expect(find.textContaining('（未下载）'), findsWidgets);

    // Go to downloads page and tap 全部下载.
    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部下载'));
    await tester.pumpAndSettle();
    expect(find.text('全部下载完成，校验通过'), findsOneWidget);
    expect(find.text('已全部下载'), findsOneWidget);

    // Back to demo: banner gone, no 未下载 chips, ready status.
    await tester.tap(find.text('演示'));
    await tester.pumpAndSettle();
    expect(find.text('模型还没下载完'), findsNothing);
    expect(find.textContaining('（未下载）'), findsNothing);
    expect(find.text('模型就绪，可以合成'), findsOneWidget);
  });
}
