import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_mobile/features/scanner/google_document_scanner.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';
import 'package:path/path.dart' as p;

/// A valid 2x3 px PNG.
final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAADCAIAAAA2iEnWAAAADklEQVR4nGP4DwYMKBQAvFgR71PJ/rgAAAAASUVORK5CYII=',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void mockChannel(Future<Object?>? Function(MethodCall call)? handler) {
    messenger.setMockMethodCallHandler(
      GoogleDocumentScanner.channel,
      handler == null
          ? null
          : (call) {
              calls.add(call);
              return handler(call);
            },
    );
  }

  setUp(calls.clear);
  tearDown(() => mockChannel(null));

  group('GoogleDocumentScanner.isAvailable', () {
    test('is false on non-Android platforms without calling native', () async {
      mockChannel((_) async => true);
      expect(
        await GoogleDocumentScanner(isAndroid: false).isAvailable(),
        false,
      );
      expect(calls, isEmpty);
    });

    test('reflects the native answer on Android', () async {
      mockChannel((_) async => true);
      expect(await GoogleDocumentScanner(isAndroid: true).isAvailable(), true);
      mockChannel((_) async => false);
      expect(await GoogleDocumentScanner(isAndroid: true).isAvailable(), false);
    });

    test('is false when the native side is missing', () async {
      mockChannel(null);
      expect(await GoogleDocumentScanner(isAndroid: true).isAvailable(), false);
    });

    test('is false when the native side fails', () async {
      mockChannel((_) async => throw PlatformException(code: 'ERROR'));
      expect(await GoogleDocumentScanner(isAndroid: true).isAvailable(), false);
    });
  });

  group('GoogleDocumentScanner.scan', () {
    final scanner = GoogleDocumentScanner(isAndroid: true);

    test('returns the scanned image paths', () async {
      mockChannel((_) async => ['/cache/a.jpg', '/cache/b.jpg']);
      expect(await scanner.scan(), ['/cache/a.jpg', '/cache/b.jpg']);
      expect(calls.single.method, 'scan');
      expect(calls.single.arguments, {
        'pageLimit': GoogleDocumentScanner.pageLimit,
        'allowGalleryImport': true,
      });
    });

    test('returns null when the user cancels', () async {
      mockChannel((_) async => null);
      expect(await scanner.scan(), isNull);
    });

    test('returns null when no page was scanned', () async {
      mockChannel((_) async => <String>[]);
      expect(await scanner.scan(), isNull);
    });

    test('throws when the scanner cannot be started', () async {
      mockChannel((_) async => throw PlatformException(code: 'UNAVAILABLE'));
      await expectLater(
        scanner.scan(),
        throwsA(isA<GoogleDocumentScannerUnavailableException>()),
      );
    });

    test('throws when the native side is missing', () async {
      mockChannel(null);
      await expectLater(
        scanner.scan(),
        throwsA(isA<GoogleDocumentScannerUnavailableException>()),
      );
    });
  });

  group('importGoogleScannedPages', () {
    late Directory tempDir;
    late Directory cacheDir;
    late Directory scanDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('google_scan_test');
      cacheDir = await Directory(p.join(tempDir.path, 'cache')).create();
      scanDir = Directory(p.join(tempDir.path, 'scan'));
    });

    tearDown(() => tempDir.delete(recursive: true));

    test('stores pages as original and edited images', () async {
      final sources = [
        for (final name in ['page1.png', 'page2.png'])
          await File(p.join(cacheDir.path, name)).writeAsBytes(_pngBytes),
      ];

      final pages = await importGoogleScannedPages([
        for (final f in sources) f.path,
      ], scanDir);

      expect(pages, hasLength(2));
      for (final page in pages) {
        final original = page.originalFile(
          Directory(p.join(scanDir.path, 'original')),
        );
        final edited = page.editedFile(
          Directory(p.join(scanDir.path, 'edited')),
        );
        expect(await original.readAsBytes(), _pngBytes);
        expect(await edited.readAsBytes(), _pngBytes);
        expect(p.extension(page.editedFileName), '.png');

        expect(page.originalImageSize, const Size(2, 3));
        expect(page.cropFrame.topLeft, Offset.zero);
        expect(page.cropFrame.topRight, const Offset(2, 0));
        expect(page.cropFrame.bottomRight, const Offset(2, 3));
        expect(page.cropFrame.bottomLeft, const Offset(0, 3));
        expect(page.quarterTurns, 0);
        expect(page.colorFilter, ScanColorFilter.none);
        expect(page.enhanced, false);
      }
      expect(
        pages.map((page) => page.editedFileName).toSet(),
        hasLength(2),
        reason: 'each page needs its own file',
      );
      for (final source in sources) {
        expect(await source.exists(), false, reason: 'cache copy is removed');
      }
    });
  });
}
