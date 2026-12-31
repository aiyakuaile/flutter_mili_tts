// Regression tests for the two user-reported download-state bugs:
// 1. 全部下载 must attempt every not-yet-downloaded file (a failure
//    on one row must not silently skip the rest).
// 2. After downloads complete, the demo page must flip from 未下载
//    to ready immediately, without an app refresh.
// ignore: deprecated_member_use
import 'dart:async';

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
      expect(store.readyForVoice('suqing'), isTrue);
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
        checkFile: (f) async => f.localName != 'mili-yomi-zh-q4_1.gguf',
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

  group('model listing', () {
    test('all 14 upstream runtime files listed with real metadata', () {
      expect(modelFiles.length, 14);
      expect(filesForVoice('suqing').length, 3);
      expect(filesForVoice('linxi').length, 3);
      expect(filesForVoice('luchuan').length, 3);
      expect(filesForVoice('duo').length, 3);
      expect(yomiFiles.length, 2);
      for (final f in modelFiles) {
        expect(f.bytes, greaterThan(1000000), reason: f.localName);
        expect(f.sha256.length, 64, reason: f.localName);
      }
      expect(modelFiles.map((f) => f.localName).toSet().length, 14);
    });

    test('any variant makes voice ready; preference Q8_0 > F16 > Q4_1',
        () async {
      final downloaded = <String>{};
      final store = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store.init();
      expect(store.readyForVoice('suqing'), isFalse);
      downloaded.add('mili-tts-zh-suqing-q4_1.gguf');
      downloaded.add('mili-yomi-zh-q8_0.gguf');
      final store2 = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store2.init();
      expect(store2.readyForVoice('suqing'), isTrue);
      expect(store2.bestVoiceFile('suqing')!.quant, 'q4_1');
      expect(store2.bestYomiFile()!.quant, 'q8_0');
      downloaded.add('mili-tts-zh-suqing-f16.gguf');
      final store3 = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store3.init();
      expect(store3.bestVoiceFile('suqing')!.quant, 'f16');
      downloaded.add('mili-tts-zh-suqing-q8_0.gguf');
      final store4 = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store4.init();
      expect(store4.bestVoiceFile('suqing')!.quant, 'q8_0');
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
    await tester.tap(find.textContaining('全部下载（'));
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

  group('ordering: required first, optional after', () {
    test('modelFiles starts with required set (yomi, then voice)', () {
      expect(requiredFiles.map((f) => f.localName),
          ['mili-yomi-zh-q4_1.gguf', 'mili-tts-zh-suqing-q8_0.gguf']);
      expect(modelFiles.take(requiredFiles.length), requiredFiles);
      expect(modelFiles.skip(requiredFiles.length), optionalFiles);
      expect(optionalFiles.every((f) => !f.required), isTrue);
    });

    test('downloadRequired downloads only required, in order', () async {
      final attempted = <String>[];
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async => attempted.add(f.localName),
      );
      await store.init();
      await store.downloadRequired();
      expect(attempted, requiredFiles.map((f) => f.localName).toList());
      expect(store.requiredDownloaded, isTrue);
      expect(store.readyForVoice('suqing'), isTrue);
      expect(store.allDownloaded, isFalse);
      expect(store.summary, contains('必需模型下载完成'));
    });

    testWidgets('download page shows 必需 section before 可选, '
        'rows badged', (tester) async {
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async {},
      );
      await tester.pumpWidget(MaterialApp(home: HomePage(store: store)));
      await tester.pump();
      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      expect(find.text('必需下载（下完即可合成）'), findsOneWidget);
      expect(find.text('必需'), findsWidgets);
      expect(find.textContaining('下载必需模型（'), findsOneWidget);
      // Optional section is below the required rows (lazy ListView:
      // scroll it into view, it must not appear before scrolling).
      expect(find.text('可选下载（按需）'), findsNothing);
      await tester.scrollUntilVisible(find.text('可选下载（按需）'), 300);
      expect(find.text('可选下载（按需）'), findsOneWidget);

    });
  });

  group('web-path async completion refreshes UI without restart', () {
    // Simulates the web Cache API path: download completes
    // asynchronously after fetch+cache.put, long after the tap.
    // Listeners must be notified on completion and the demo page
    // must flip ready with no manual refresh.
    testWidgets('async cache-style completion flips banner and rows',
        (tester) async {
      final completers = <String, Completer<void>>{};
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) {
          onProgress(const DlProgress(0.5, '下载中…'));
          final c = Completer<void>();
          completers[f.localName] = c;
          return c.future.then((_) {
            onProgress(const DlProgress(1, '已下载，校验通过'));
          });
        },
      );
      var notifications = 0;
      store.addListener(() => notifications++);
      await tester.pumpWidget(MaterialApp(home: HomePage(store: store)));
      await tester.pump();
      expect(find.text('模型还没下载完'), findsOneWidget);

      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('下载必需模型（'));
      await tester.pump();
      // First required file in flight, not yet ready.
      expect(store.readyForVoice('suqing'), isFalse);
      final before = notifications;
      completers['mili-yomi-zh-q4_1.gguf']!.complete();
      await tester.pump();
      await tester.pump();
      expect(store.isDownloaded(requiredFiles.first), isTrue);
      expect(notifications, greaterThan(before));
      completers['mili-tts-zh-suqing-q8_0.gguf']!.complete();
      await tester.pumpAndSettle();
      expect(store.requiredDownloaded, isTrue);
      expect(find.text('必需模型下载完成，可以合成'), findsOneWidget);
      expect(find.text('必需模型已下载'), findsOneWidget);

      await tester.tap(find.text('演示'));
      await tester.pumpAndSettle();
      expect(find.text('模型还没下载完'), findsNothing);
      expect(find.text('模型就绪，可以合成'), findsOneWidget);
    });
  });
}
