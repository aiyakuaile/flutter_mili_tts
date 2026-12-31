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
        checkFile: (f) async => f.localName != 'mili-yomi-zh-q8_0.gguf',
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
    test('only 4 Q8_0 files listed with real metadata', () {
      expect(modelFiles.length, 4);
      expect(modelFiles.every((f) => f.quant == 'q8_0'), isTrue);
      for (final id in voiceIds) {
        expect(filesForVoice(id).length, 1, reason: id);
      }
      expect(yomiFiles.length, 1);
      for (final f in modelFiles) {
        expect(f.bytes, greaterThan(1000000), reason: f.localName);
        expect(f.sha256.length, 64, reason: f.localName);
      }
      expect(modelFiles.map((f) => f.localName).toSet().length, 4);
    });

    test('voice + yomi downloaded makes ready', () async {
      final downloaded = <String>{'mili-tts-zh-suqing-q8_0.gguf'};
      final store = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store.init();
      expect(store.readyForVoice('suqing'), isFalse);
      downloaded.add('mili-yomi-zh-q8_0.gguf');
      final store2 = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store2.init();
      expect(store2.readyForVoice('suqing'), isTrue);
      expect(store2.readyForVoice('linxi'), isFalse);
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
          ['mili-yomi-zh-q8_0.gguf', 'mili-tts-zh-suqing-q8_0.gguf']);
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
      completers['mili-yomi-zh-q8_0.gguf']!.complete();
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
      expect(find.text('模型还没下载完'), findsNothing);
      await tester.scrollUntilVisible(find.text('模型就绪，可以合成'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('模型就绪，可以合成'), findsOneWidget);
    });
  });

  group('demo voice selection (Q8_0 only)', () {
    testWidgets('switching voice updates loaded-model label; '
        'undownloaded voice is labelled', (tester) async {
      final downloaded = {
        'mili-yomi-zh-q8_0.gguf',
        'mili-tts-zh-suqing-q8_0.gguf',
        'mili-tts-zh-linxi-q8_0.gguf',
      };
      final store = DownloadStore(
        checkFile: (f) async => downloaded.contains(f.localName),
        downloadFile: (f, onProgress) async {},
      );
      await store.init();
      await tester.pumpWidget(MaterialApp(home: HomePage(store: store)));
      await tester.pumpAndSettle();
      expect(find.textContaining('mili-tts-zh-suqing-q8_0.gguf'),
          findsWidgets);
      expect(find.textContaining('陆川（男声）（未下载）'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('voice-linxi')));
      await tester.pumpAndSettle();
      expect(find.textContaining('将使用模型：林溪（女声） Q8_0'
          '（mili-tts-zh-linxi-q8_0.gguf）'), findsOneWidget);
      expect(find.text('模型还没下载完'), findsNothing);
      await tester.scrollUntilVisible(find.text('模型就绪，可以合成'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('模型就绪，可以合成'), findsOneWidget);
    });
  });

  group('downloaded indicator consistency', () {
    testWidgets('both required rows downloaded => two green checks, '
        'no 100% pill', (tester) async {
      final store = DownloadStore(
        checkFile: (f) async => f.required,
        downloadFile: (f, onProgress) async {},
      );
      await store.init();
      await tester.pumpWidget(MaterialApp(home: HomePage(store: store)));
      await tester.pump();
      await tester.tap(find.text('下载'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
      expect(find.text('100%'), findsNothing);
      expect(find.text('已下载，校验通过'), findsNWidgets(2));
      expect(find.text('必需模型已下载'), findsOneWidget);
      expect(find.text('下载中…'), findsNothing);
    });

    test('download-all awaits a row download already in flight '
        'instead of skipping it', () async {
      final gate = Completer<void>();
      final attempted = <String>[];
      final store = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async {
          attempted.add(f.localName);
          if (f == requiredFiles.first) {
            onProgress(const DlProgress(1, '已下载，校验通过'));
            await gate.future;
          }
        },
      );
      await store.init();
      // User taps the yomi row first, then 全部下载.
      final rowFuture = store.download(requiredFiles.first);
      await Future<void>.delayed(Duration.zero);
      final state = store.stateOf(requiredFiles.first);
      expect(state.downloading, isTrue);
      expect(state.downloaded, isFalse);
      // Completion note must not leak before the state settles.
      expect(state.note, isNot('已下载，校验通过'));

      final allFuture = store.downloadAll();
      await Future<void>.delayed(Duration.zero);
      // Queue is waiting on yomi, not racing ahead to later rows.
      expect(attempted, [requiredFiles.first.localName]);
      expect(store.downloadingAll, isTrue);

      gate.complete();
      expect(await rowFuture, isTrue);
      await allFuture;
      expect(store.allDownloaded, isTrue);
      expect(store.summary, contains('全部下载完成'));
      expect(store.downloadingAll, isFalse);
      expect(store.downloadingRequired, isFalse);
      expect(store.anyDownloading, isFalse);
    });

    test('row stuck in 校验中 (platform future never completes) '
        'settles failed via watchdog, download-all finishes', () async {
      // Reproduces the web hang: bytes reach 100%, note says
      // verifying, then the platform future never resolves
      // (stalled stream / hung cache.put, previously no timeout).
      final store = DownloadStore(
        checkFile: (_) async => false,
        stallTimeout: const Duration(milliseconds: 100),
        downloadFile: (f, onProgress) {
          if (f == requiredFiles.first) {
            onProgress(const DlProgress(1, '校验 SHA256…'));
            return Completer<void>().future; // never completes
          }
          onProgress(const DlProgress(1));
          return Future<void>.value();
        },
      );
      await store.init();
      // Single-row tap, then 全部下载 joins the same in-flight row.
      final rowFuture = store.download(requiredFiles.first);
      final allFuture = store.downloadAll();
      expect(await rowFuture.timeout(const Duration(seconds: 5)), isFalse);
      await allFuture.timeout(const Duration(seconds: 5));
      final state = store.stateOf(requiredFiles.first);
      expect(state.status, FileDownloadStatus.failed);
      expect(state.error, contains('下载停滞'));
      expect(state.downloading, isFalse);
      // Remaining files still attempted; queue not wedged.
      expect(store.isDownloaded(requiredFiles.last), isTrue);
      expect(store.downloadingAll, isFalse);
      expect(store.anyDownloading, isFalse);
      expect(store.summary, contains('失败'));
    });

    test('watchdog does not cut off slow-but-progressing download',
        () async {
      final store = DownloadStore(
        checkFile: (_) async => false,
        stallTimeout: const Duration(milliseconds: 150),
        downloadFile: (f, onProgress) async {
          for (var i = 1; i <= 5; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 60));
            onProgress(DlProgress(i / 5));
          }
        },
      );
      await store.init();
      expect(await store.download(requiredFiles.first), isTrue);
      expect(store.isDownloaded(requiredFiles.first), isTrue);
    });

    test('busy flags reset after downloadRequired success and failure',
        () async {
      final ok = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async {},
      );
      await ok.init();
      await ok.downloadRequired();
      expect(ok.downloadingRequired, isFalse);
      expect(ok.downloadingAll, isFalse);

      final bad = DownloadStore(
        checkFile: (_) async => false,
        downloadFile: (f, onProgress) async =>
            throw Exception('network down'),
      );
      await bad.init();
      await bad.downloadRequired();
      expect(bad.downloadingRequired, isFalse);
      expect(bad.downloadingAll, isFalse);
      expect(bad.anyDownloading, isFalse);
      expect(bad.summary, contains('失败'));
    });
  });
}
