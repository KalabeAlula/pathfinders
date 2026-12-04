import 'cached_network_media_io.dart'
    if (dart.library.js_interop) 'cached_network_media_web.dart';

/// Platform-agnostic network image/GIF widget with disk caching on native.
///
/// - **Mobile / Desktop**: caches bytes to disk via `DefaultCacheManager`
///   keyed by [cacheKey] (falling back to [url]) and renders via `Image.file`
///   with `gaplessPlayback: true`. Pass [memCacheWidth] (e.g. `720`) for
///   static thumbnails, and omit it (`null`) for animated GIFs.
/// - **Web**: renders via `Image.network` with `gaplessPlayback: true` so the
///   browser HTTP cache handles persistence cleanly.
typedef CachedNetworkMedia = CachedNetworkMediaImpl;
