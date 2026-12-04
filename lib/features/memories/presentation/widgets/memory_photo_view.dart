import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/widgets/cached_network_media.dart';
import '../../application/memory_photo_providers.dart';

/// Photo from the private bucket, backed by a short-lived signed URL.
///
/// The parent decides the box ([width] x [height]); the image fills it with
/// [fit]. When [onTap] is provided the photo becomes a button, used by the
/// detail screen to open the full-screen viewer.
class MemoryPhotoView extends ConsumerWidget {
  const MemoryPhotoView({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.borderRadius = 16,
    this.fit = BoxFit.cover,
    this.onTap,
    this.heroTag,
  });

  final String path;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;
  final VoidCallback? onTap;
  final Object? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final url = ref.watch(memoryPhotoUrlProvider(path));
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.photo_rounded,
          size: 22,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: url.when(
          data: (value) {
            final isGif = path.toLowerCase().endsWith('.gif');
            final image = CachedNetworkMedia(
              url: value,
              cacheKey: path,
              width: width,
              height: height,
              fit: fit,
              memCacheWidth: isGif ? null : 720,
              placeholder: placeholder,
              errorWidget: placeholder,
            );
            return heroTag == null ? image : Hero(tag: heroTag!, child: image);
          },
          loading: () => placeholder,
          error: (error, stack) => placeholder,
        ),
      ),
    );

    if (onTap == null) return photo;
    return Semantics(
      button: true,
      label: 'Open photo',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: photo,
      ),
    );
  }
}
