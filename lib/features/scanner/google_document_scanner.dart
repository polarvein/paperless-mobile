import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:paperless_mobile/features/scanner/models/document_frame.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';
import 'package:path/path.dart' as p;

/// Thrown when the Google document scanner could not be started, e.g. because
/// Google Play services are missing or outdated.
class GoogleDocumentScannerUnavailableException implements Exception {
  final String? message;

  const GoogleDocumentScannerUnavailableException([this.message]);

  @override
  String toString() => 'GoogleDocumentScannerUnavailableException: $message';
}

/// Client for the Google ML Kit document scanner (Android only).
///
/// The native side is only functional in builds made with
/// `-PpaperlessGms=true` (e.g. Play Store builds). In default builds
/// (GitHub releases, F-Droid) [isAvailable] always returns `false`.
class GoogleDocumentScanner {
  static const channel = MethodChannel(
    'paperless_mobile/google_document_scanner',
  );

  /// Maximum number of pages per scan session.
  static const pageLimit = 100;

  final bool _isAndroid;

  GoogleDocumentScanner({bool? isAndroid})
    : _isAndroid = isAndroid ?? Platform.isAndroid;

  /// Whether the Google document scanner can be used on this device.
  Future<bool> isAvailable() async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the scanner and returns the paths of the scanned page images
  /// (already cropped and perspective-corrected), or `null` if the user
  /// cancelled.
  ///
  /// Throws [GoogleDocumentScannerUnavailableException] if the scanner could
  /// not be started.
  Future<List<String>?> scan() async {
    try {
      final paths = await channel.invokeListMethod<String>('scan', {
        'pageLimit': pageLimit,
        'allowGalleryImport': true,
      });
      if (paths == null || paths.isEmpty) return null;
      return paths;
    } on PlatformException catch (e) {
      throw GoogleDocumentScannerUnavailableException(e.message ?? e.code);
    } on MissingPluginException catch (e) {
      throw GoogleDocumentScannerUnavailableException(e.message);
    }
  }
}

/// Moves the page images returned by [GoogleDocumentScanner.scan] into
/// [directory], using the same layout as the built-in scanner
/// (`original/` and `edited/`), and returns the corresponding [ScanResult]s.
///
/// The pages are already cropped by the Google scanner, so each page is stored
/// both as original and as edited image, with a full-image crop frame. This
/// keeps them editable (rotation, filters, crop) with the built-in editor.
Future<List<ScanResult>> importGoogleScannedPages(
  List<String> imagePaths,
  Directory directory,
) async {
  final originalDirectory = await Directory(
    p.join(directory.path, 'original'),
  ).create(recursive: true);
  final editedDirectory = await Directory(
    p.join(directory.path, 'edited'),
  ).create(recursive: true);

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final pages = <ScanResult>[];
  for (var i = 0; i < imagePaths.length; i++) {
    final source = File(imagePaths[i]);
    final extension = p.extension(source.path).isEmpty
        ? '.jpg'
        : p.extension(source.path);
    final fileName = 'google_scan_${timestamp}_$i$extension';

    final original = await source.copy(
      p.join(originalDirectory.path, fileName),
    );
    await original.copy(p.join(editedDirectory.path, fileName));
    // The scanner writes to the app cache; clean up our copy source.
    await source.delete().catchError((_) => source);

    final size = await _readImageSize(original);
    pages.add(
      ScanResult(
        originalFileName: fileName,
        editedFileName: fileName,
        originalImageSize: size,
        cropFrame: DocumentFrame(
          topLeft: Offset.zero,
          topRight: Offset(size.width, 0),
          bottomRight: Offset(size.width, size.height),
          bottomLeft: Offset(0, size.height),
        ),
        quarterTurns: 0,
        colorFilter: ScanColorFilter.none,
        bwThreshold: 10,
        enhanced: false,
      ),
    );
  }
  return pages;
}

Future<Size> _readImageSize(File file) async {
  final buffer = await ImmutableBuffer.fromUint8List(await file.readAsBytes());
  final descriptor = await ImageDescriptor.encoded(buffer);
  try {
    return Size(descriptor.width.toDouble(), descriptor.height.toDouble());
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}
