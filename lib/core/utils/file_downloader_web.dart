import 'dart:js_interop';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'package:web/web.dart' as web;

import 'file_downloader.dart';

/// Web (Wasm-compatible) implementation using `package:web` Blob downloads
/// with a `window.open` fallback when CORS blocks fetching external URLs.
Future<FileDownloadOutcome> downloadAndOpen({
  required String fileName,
  required Future<List<int>> Function() fetchBytes,
  String? mimeType,
  Future<String> Function()? fallbackUrl,
}) async {
  try {
    final bytes = await fetchBytes();
    return _triggerBlobDownload(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  } on FileDownloadException {
    rethrow;
  } on http.ClientException {
    if (fallbackUrl != null) {
      final url = await fallbackUrl();
      web.window.open(url, '_blank');
      return FileDownloadOutcome.openedInBrowser;
    }
    rethrow;
  }
}

/// Web implementation that downloads an image via the Blob downloader.
Future<FileDownloadOutcome> saveImage({
  required String fileName,
  required Future<List<int>> Function() fetchBytes,
  String? mimeType,
  Future<String> Function()? fallbackUrl,
  String album = 'Pathfinders',
}) {
  return downloadAndOpen(
    fileName: fileName,
    fetchBytes: fetchBytes,
    mimeType: mimeType,
    fallbackUrl: fallbackUrl,
  );
}

/// Web implementation that fetches bytes from [url] for a Blob download,
/// falling back to opening [url] in a new tab if CORS blocks the fetch.
Future<FileDownloadOutcome> downloadFromUrl({
  required String url,
  required String fileName,
  String? mimeType,
}) async {
  try {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw FileDownloadException(
        'Could not download file: HTTP ${response.statusCode}',
      );
    }
    return _triggerBlobDownload(
      bytes: response.bodyBytes,
      fileName: fileName,
      mimeType: mimeType ?? response.headers['content-type'],
    );
  } on FileDownloadException {
    rethrow;
  } catch (_) {
    // Fetch/CORS errors on external URLs fall back to opening in a new tab.
    web.window.open(url, '_blank');
    return FileDownloadOutcome.openedInBrowser;
  }
}

FileDownloadOutcome _triggerBlobDownload({
  required List<int> bytes,
  required String fileName,
  String? mimeType,
}) {
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final resolvedMime =
      mimeType ?? lookupMimeType(fileName) ?? 'application/octet-stream';
  final blob = web.Blob(
    <web.BlobPart>[data.toJS].toJS,
    web.BlobPropertyBag(type: resolvedMime),
  );
  final objectUrl = web.URL.createObjectURL(blob);
  try {
    final anchor =
        (web.document.createElement('a') as web.HTMLAnchorElement)
          ..href = objectUrl
          ..download = fileName
          ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
  } finally {
    web.URL.revokeObjectURL(objectUrl);
  }
  return FileDownloadOutcome.downloaded;
}
