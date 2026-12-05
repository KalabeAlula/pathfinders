import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Result of [compressImageIfNeeded].
class CompressedImage {
  const CompressedImage({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// Resizes and JPEG-compresses static image attachments before upload.
///
/// Non-images, GIFs, and WebP images (including animated stickers) are
/// returned untouched so animations and documents are preserved. Falls back to
/// the original bytes if decoding fails.
Future<CompressedImage> compressImageIfNeeded({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  int maxDimension = 1600,
  int jpegQuality = 82,
}) async {
  final lowerName = fileName.toLowerCase();
  final lowerMime = mimeType.toLowerCase();
  final isAnimatedOrWebp =
      lowerMime == 'image/gif' ||
      lowerMime == 'image/webp' ||
      lowerName.endsWith('.gif') ||
      lowerName.endsWith('.webp');
  if (!lowerMime.startsWith('image/') || isAnimatedOrWebp) {
    return CompressedImage(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  }

  try {
    final encoded = await compute(
      _compressInIsolate,
      _CompressRequest(
        bytes: bytes,
        maxDimension: maxDimension,
        jpegQuality: jpegQuality,
      ),
    );
    if (encoded == null || encoded.length >= bytes.length) {
      return CompressedImage(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );
    }

    return CompressedImage(
      bytes: encoded,
      fileName: _withJpgExtension(fileName),
      mimeType: 'image/jpeg',
    );
  } catch (_) {
    return CompressedImage(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  }
}

class _CompressRequest {
  const _CompressRequest({
    required this.bytes,
    required this.maxDimension,
    required this.jpegQuality,
  });

  final Uint8List bytes;
  final int maxDimension;
  final int jpegQuality;
}

Uint8List? _compressInIsolate(_CompressRequest request) {
  final decoded = img.decodeImage(request.bytes);
  if (decoded == null) return null;

  var processed = img.bakeOrientation(decoded);
  if (processed.width > request.maxDimension ||
      processed.height > request.maxDimension) {
    if (processed.width >= processed.height) {
      processed = img.copyResize(processed, width: request.maxDimension);
    } else {
      processed = img.copyResize(processed, height: request.maxDimension);
    }
  }

  return Uint8List.fromList(
    img.encodeJpg(processed, quality: request.jpegQuality),
  );
}

String _withJpgExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0) return '$fileName.jpg';
  return '${fileName.substring(0, dot)}.jpg';
}
