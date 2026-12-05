import 'package:flutter/widgets.dart';

/// Derives a clean filename (e.g. `gboard_1733412345678.gif`) from an IME
/// [KeyboardInsertedContent] payload's MIME type and URI.
String keyboardInsertedFileName(KeyboardInsertedContent content) {
  final mime = content.mimeType.toLowerCase();
  final ext = switch (mime) {
    'image/gif' => '.gif',
    'image/webp' => '.webp',
    'image/png' => '.png',
    'image/jpeg' || 'image/jpg' => '.jpg',
    _ => _extensionFromUri(content.uri) ?? '.png',
  };
  return 'gboard_${DateTime.now().millisecondsSinceEpoch}$ext';
}

String? _extensionFromUri(String rawUri) {
  final segment = Uri.tryParse(rawUri)?.pathSegments.lastOrNull?.toLowerCase();
  if (segment == null) return null;
  for (final ext in const ['.gif', '.webp', '.png', '.jpg', '.jpeg']) {
    if (segment.endsWith(ext)) return ext == '.jpeg' ? '.jpg' : ext;
  }
  return null;
}
