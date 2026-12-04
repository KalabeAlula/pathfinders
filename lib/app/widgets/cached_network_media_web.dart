import 'package:flutter/material.dart';

/// Web implementation delegating caching to the browser's HTTP cache.
class CachedNetworkMediaImpl extends StatelessWidget {
  const CachedNetworkMediaImpl({
    super.key,
    required this.url,
    this.cacheKey,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.memCacheWidth,
    this.placeholder,
    this.errorWidget,
  });

  final String url;
  final String? cacheKey;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? memCacheWidth;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: memCacheWidth,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : (placeholder ?? const SizedBox.shrink()),
      errorBuilder: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}
