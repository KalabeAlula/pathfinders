import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Mobile / desktop implementation backed by `DefaultCacheManager` + `Image.file`.
class CachedNetworkMediaImpl extends StatefulWidget {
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
  State<CachedNetworkMediaImpl> createState() => _CachedNetworkMediaImplState();
}

class _CachedNetworkMediaImplState extends State<CachedNetworkMediaImpl> {
  Future<File>? _fileFuture;

  @override
  void initState() {
    super.initState();
    _loadFile();
  }

  @override
  void didUpdateWidget(covariant CachedNetworkMediaImpl oldWidget) {
    super.didUpdateWidget(oldWidget);
    final keyChanged = oldWidget.cacheKey != widget.cacheKey;
    final urlChangedWithoutKey =
        widget.cacheKey == null && oldWidget.url != widget.url;
    if (keyChanged || urlChangedWithoutKey) {
      _loadFile();
    }
  }

  void _loadFile() {
    _fileFuture = DefaultCacheManager().getSingleFile(
      widget.url,
      key: widget.cacheKey ?? widget.url,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: _fileFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.errorWidget ?? const SizedBox.shrink();
        }
        final file = snapshot.data;
        if (file == null) {
          return widget.placeholder ?? const SizedBox.shrink();
        }
        return Image.file(
          file,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          cacheWidth: widget.memCacheWidth,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) =>
              widget.errorWidget ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
