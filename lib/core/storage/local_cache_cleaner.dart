import 'package:shared_preferences/shared_preferences.dart';

import '../../features/circle/data/circle_cache.dart';
import '../../features/profile/data/profile_cache.dart';
import 'thread_file_store.dart';

/// Clears all user-scoped local offline caches on sign-out or account deletion
/// so another account logging in on the same device/browser never sees stale
/// private data.
class LocalCacheCleaner {
  const LocalCacheCleaner._();

  static Future<void> clearAll(SharedPreferences preferences) {
    return Future.wait([
      ProfileCache.clearAll(preferences),
      CircleListCache.clearAll(preferences),
      CircleSnapshotCache.clearAll(preferences),
      ThreadFileStore.clearAll(preferences),
    ]);
  }
}
