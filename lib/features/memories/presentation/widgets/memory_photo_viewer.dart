import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/widgets/photo_viewer_screen.dart';
import '../../../../core/utils/file_downloader.dart';
import '../../../auth/application/auth_providers.dart';
import '../../application/memories_providers.dart';

/// Opens the memory photo in the shared Telegram-style [PhotoViewerScreen]
/// with Hero transition, pinch/double-tap zoom, swipe-to-dismiss, and Save.
Future<void> showMemoryPhotoViewer(
  BuildContext context, {
  required String path,
  String? label,
  Object? heroTag,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final rawName = path.split('/').last;
  final fileName = rawName.isNotEmpty ? rawName : 'memory.jpg';

  return showPhotoViewer(
    context,
    heroTag: heroTag ?? 'memory-photo-$path',
    loadImageUrl: () => container.read(memoryPhotoUrlsProvider).signedUrl(path),
    title: 'Memory',
    subtitle: label,
    onSave: () {
      final client = container.read(supabaseClientProvider);
      final urls = container.read(memoryPhotoUrlsProvider);
      return FileDownloader.saveImage(
        fileName: fileName,
        fetchBytes: () => client.storage.from('memories').download(path),
        fallbackUrl: () => urls.signedUrl(path),
      );
    },
  );
}
