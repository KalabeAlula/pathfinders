import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'file_downloader.dart';

/// Native (Android / iOS / Desktop) implementation using `dart:io`,
/// `path_provider`, and `open_filex`.
Future<FileDownloadOutcome> downloadAndOpen({
  required String fileName,
  required Future<List<int>> Function() fetchBytes,
  String? mimeType,
  Future<String> Function()? fallbackUrl,
}) async {
  final safeName = _sanitizeLocalFileName(fileName);
  final tempDir = await getTemporaryDirectory();
  final localPath = '${tempDir.path}${Platform.pathSeparator}$safeName';
  final localFile = File(localPath);

  if (!await localFile.exists()) {
    final bytes = await fetchBytes();
    await localFile.writeAsBytes(bytes, flush: true);
  }

  final result = await OpenFilex.open(localPath);
  if (result.type != ResultType.done) {
    throw FileDownloadException('Could not open file: ${result.message}');
  }
  return FileDownloadOutcome.opened;
}

/// Native implementation that caches [url] in the temporary directory and
/// opens it with `OpenFilex`.
Future<FileDownloadOutcome> downloadFromUrl({
  required String url,
  required String fileName,
  String? mimeType,
}) {
  return downloadAndOpen(
    fileName: fileName,
    mimeType: mimeType,
    fetchBytes: () async {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) {
        throw FileDownloadException(
          'Could not download file: HTTP ${response.statusCode}',
        );
      }
      return response.bodyBytes;
    },
  );
}

String _sanitizeLocalFileName(String fileName) {
  final cleaned = fileName.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_').trim();
  return cleaned.isEmpty ? 'download' : cleaned;
}
