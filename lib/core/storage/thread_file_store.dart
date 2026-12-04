import 'package:shared_preferences/shared_preferences.dart';

import 'thread_file_store_io.dart'
    if (dart.library.js_interop) 'thread_file_store_web.dart'
    as impl;

/// Platform-adaptive JSON string store for cached message threads.
///
/// Uses app support files on mobile/desktop and `SharedPreferences`
/// (`localStorage`) on Web, swallowing storage quota errors so caching never
/// crashes the app.
abstract interface class ThreadFileStore {
  factory ThreadFileStore(
    SharedPreferences preferences, {
    required String namespace,
    required String id,
  }) => impl.createThreadFileStore(preferences, namespace: namespace, id: id);

  Future<String?> read();

  Future<void> write(String content);

  Future<void> clear();

  static Future<void> clearAll(SharedPreferences preferences) =>
      impl.clearAllThreadFiles(preferences);
}
