import 'file_downloader_stub.dart'
    if (dart.library.js_interop) 'file_downloader_web.dart'
    as impl;

/// Outcome of a file download/open request.
enum FileDownloadOutcome {
  /// Native platform saved an image to the device's photo gallery.
  savedToGallery,

  /// Native platform opened the downloaded file in an external/system viewer.
  opened,

  /// Web browser saved the file via a Blob download to the Downloads folder.
  downloaded,

  /// Web browser opened the URL in a new tab (CORS fallback for external URLs).
  openedInBrowser,
}

/// Exception thrown when downloading or opening a file fails.
class FileDownloadException implements Exception {
  const FileDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Platform-agnostic file downloader.
///
/// - **Web**: downloads bytes as a `Blob` via `package:web` (`HTMLAnchorElement`
///   with `download` attribute) and falls back to `window.open` if CORS blocks
///   fetching an external URL.
/// - **Mobile / Desktop**: caches bytes in the temporary directory and opens
///   the file with `OpenFilex`.
class FileDownloader {
  const FileDownloader._();

  /// Downloads a file using [fetchBytes] (if not already cached on native) and
  /// saves/opens it with [fileName].
  ///
  /// On Web, if [fetchBytes] fails due to a network/CORS error and [fallbackUrl]
  /// is provided, opens that URL in a new browser tab.
  static Future<FileDownloadOutcome> downloadAndOpen({
    required String fileName,
    required Future<List<int>> Function() fetchBytes,
    String? mimeType,
    Future<String> Function()? fallbackUrl,
  }) {
    return impl.downloadAndOpen(
      fileName: fileName,
      fetchBytes: fetchBytes,
      mimeType: mimeType,
      fallbackUrl: fallbackUrl,
    );
  }

  /// Saves an image using [fetchBytes] to the device gallery on mobile
  /// (into [album]) or triggers a browser Blob download on Web.
  ///
  /// On Web, if [fetchBytes] fails due to a network/CORS error and [fallbackUrl]
  /// is provided, opens that URL in a new browser tab.
  static Future<FileDownloadOutcome> saveImage({
    required String fileName,
    required Future<List<int>> Function() fetchBytes,
    String? mimeType,
    Future<String> Function()? fallbackUrl,
    String album = 'Pathfinders',
  }) {
    return impl.saveImage(
      fileName: fileName,
      fetchBytes: fetchBytes,
      mimeType: mimeType,
      fallbackUrl: fallbackUrl,
      album: album,
    );
  }
  /// Downloads a file from [url] and saves/opens it with [fileName].
  ///
  /// On Web, fetches bytes via `http.get` to trigger a Blob download with the
  /// exact [fileName], falling back to opening [url] in a new tab if CORS
  /// blocks the fetch.
  static Future<FileDownloadOutcome> downloadFromUrl({
    required String url,
    required String fileName,
    String? mimeType,
  }) {
    return impl.downloadFromUrl(
      url: url,
      fileName: fileName,
      mimeType: mimeType,
    );
  }
}
