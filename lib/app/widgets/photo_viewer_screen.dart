import 'package:flutter/material.dart';

import '../../core/utils/file_downloader.dart';

/// Opens a Telegram-style full-screen photo viewer with Hero transition,
/// pinch-to-zoom, double-tap zoom, vertical swipe-to-dismiss, and optional Save.
Future<void> showPhotoViewer(
  BuildContext context, {
  required Object heroTag,
  String? imageUrl,
  Future<String> Function()? loadImageUrl,
  String? title,
  String? subtitle,
  String? caption,
  Future<FileDownloadOutcome> Function()? onSave,
}) {
  assert(
    imageUrl != null || loadImageUrl != null,
    'Either imageUrl or loadImageUrl must be provided.',
  );

  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (context, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: animation,
          child: PhotoViewerScreen(
            heroTag: heroTag,
            imageUrl: imageUrl,
            loadImageUrl: loadImageUrl,
            title: title,
            subtitle: subtitle,
            caption: caption,
            onSave: onSave,
          ),
        );
      },
    ),
  );
}

/// Full-screen, translucent-backdrop photo viewer.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.heroTag,
    this.imageUrl,
    this.loadImageUrl,
    this.title,
    this.subtitle,
    this.caption,
    this.onSave,
  });

  final Object heroTag;
  final String? imageUrl;
  final Future<String> Function()? loadImageUrl;
  final String? title;
  final String? subtitle;
  final String? caption;
  final Future<FileDownloadOutcome> Function()? onSave;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen>
    with SingleTickerProviderStateMixin {
  final _transformController = TransformationController();
  late final AnimationController _zoomAnimController;
  Animation<Matrix4>? _zoomAnimation;

  TapDownDetails? _doubleTapDetails;
  bool _showOverlay = true;
  bool _saving = false;
  double _dragOffset = 0;

  late Future<String> _urlFuture;

  @override
  void initState() {
    super.initState();
    _urlFuture = widget.imageUrl != null
        ? Future.value(widget.imageUrl!)
        : widget.loadImageUrl!();
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..addListener(() {
        if (_zoomAnimation != null) {
          _transformController.value = _zoomAnimation!.value;
        }
      });
  }

  @override
  void dispose() {
    _zoomAnimController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  double get _currentScale => _transformController.value.getMaxScaleOnAxis();

  bool get _isZoomed => _currentScale > 1.05;

  void _handleDoubleTap() {
    final targetMatrix = _isZoomed ? Matrix4.identity() : _zoomedMatrix();
    _zoomAnimation = Matrix4Tween(
      begin: _transformController.value,
      end: targetMatrix,
    ).animate(
      CurvedAnimation(parent: _zoomAnimController, curve: Curves.easeOutCubic),
    );
    _zoomAnimController.forward(from: 0);
  }

  Matrix4 _zoomedMatrix() {
    const scale = 2.5;
    final position = _doubleTapDetails?.localPosition;
    if (position == null) {
      return Matrix4.diagonal3Values(scale, scale, 1.0);
    }
    final dx = -position.dx * (scale - 1);
    final dy = -position.dy * (scale - 1);
    return Matrix4.identity()
      ..translateByDouble(dx, dy, 0.0, 1.0)
      ..scaleByDouble(scale, scale, 1.0, 1.0);
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (_isZoomed) return;
    setState(() {
      _dragOffset += details.delta.dy;
    });
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    if (_isZoomed) return;
    final velocity = details.primaryVelocity?.abs() ?? 0;
    if (_dragOffset.abs() > 110 || velocity > 650) {
      Navigator.of(context).pop();
    } else {
      setState(() => _dragOffset = 0);
    }
  }

  Future<void> _savePhoto() async {
    final onSave = widget.onSave;
    if (onSave == null || _saving) return;

    setState(() => _saving = true);
    try {
      final outcome = await onSave();
      if (!mounted) return;
      final message = switch (outcome) {
        FileDownloadOutcome.savedToGallery => 'Saved to Gallery ✓',
        FileDownloadOutcome.downloaded => 'Download started ✓',
        FileDownloadOutcome.openedInBrowser => 'Opened in a new tab',
        FileDownloadOutcome.opened => 'Opened ✓',
      };
      _showSnack(message);
    } catch (error) {
      _showSnack('Could not save photo: $error');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final backdropOpacity =
        (1.0 - (_dragOffset.abs() / 320)).clamp(0.15, 1.0);
    final dragScale = (1.0 - (_dragOffset.abs() / 1600)).clamp(0.88, 1.0);

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: backdropOpacity),
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _showOverlay = !_showOverlay),
              onDoubleTapDown: (details) => _doubleTapDetails = details,
              onDoubleTap: _handleDoubleTap,
              onVerticalDragUpdate: _handleVerticalDragUpdate,
              onVerticalDragEnd: _handleVerticalDragEnd,
              child: Transform.translate(
                offset: Offset(0, _dragOffset),
                child: Transform.scale(
                  scale: dragScale,
                  child: FutureBuilder<String>(
                    future: _urlFuture,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _ViewerError(
                          onRetry: widget.loadImageUrl == null
                              ? null
                              : () => setState(() {
                                    _urlFuture = widget.loadImageUrl!();
                                  }),
                        );
                      }
                      final url = snapshot.data;
                      if (url == null) {
                        return const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        );
                      }
                      return InteractiveViewer(
                        transformationController: _transformController,
                        minScale: 1.0,
                        maxScale: 4.0,
                        onInteractionEnd: (_) {
                          // Trigger rebuild so vertical swipe-to-dismiss
                          // re-enables when zoomed back to 1.0x.
                          setState(() {});
                        },
                        child: Center(
                          child: Hero(
                            tag: widget.heroTag,
                            child: Image.network(
                              url,
                              fit: BoxFit.contain,
                              loadingBuilder: (context, child, progress) =>
                                  progress == null
                                      ? child
                                      : const Center(
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                          ),
                                        ),
                              errorBuilder: (_, _, _) => const _ViewerError(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          // Translucent top bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_showOverlay,
              child: AnimatedOpacity(
                opacity: _showOverlay ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xB3000000), Colors.transparent],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () => Navigator.of(context).pop(),
                            color: Colors.white,
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.title != null &&
                                    widget.title!.isNotEmpty)
                                  Text(
                                    widget.title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (widget.subtitle != null &&
                                    widget.subtitle!.isNotEmpty)
                                  Text(
                                    widget.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.onSave != null)
                            IconButton(
                              tooltip: 'Save',
                              onPressed: _saving ? null : _savePhoto,
                              color: Colors.white,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.download_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Optional bottom caption
          if (widget.caption != null && widget.caption!.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: !_showOverlay,
                child: AnimatedOpacity(
                  opacity: _showOverlay ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xB3000000)],
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Text(
                        widget.caption!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewerError extends StatelessWidget {
  const _ViewerError({this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.broken_image_outlined,
            size: 36,
            color: Colors.white54,
          ),
          const SizedBox(height: 8),
          const Text(
            'Could not load this photo.',
            style: TextStyle(color: Colors.white70),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
