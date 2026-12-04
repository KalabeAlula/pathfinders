import 'package:shared_preferences/shared_preferences.dart';

import '../../features/circle/data/circle_cache.dart';
import '../../features/direct_messages/data/dm_cache.dart';
import '../../features/direct_messages/data/dm_thread_map_store.dart';
import '../../features/profile/data/profile_cache.dart';
import 'thread_file_store.dart';

/// Clears all user-scoped local offline caches on sign-out or account deletion
/// so another account logging in on the same device/browser never sees stale
/// private data.
class LocalCacheCleaner {
  const LocalCacheCleaner._();

  static Future<void> clearAll(SharedPreferences preferences) {
    DmCache.clearMemory();
    return Future.wait([
      ProfileCache.clearAll(preferences),
      CircleListCache.clearAll(preferences),
      CircleSnapshotCache.clearAll(preferences),
      DmThreadMapStore.clearAll(preferences),
      ThreadFileStore.clearAll(preferences),
    ]);
  }
}
