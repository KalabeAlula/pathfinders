import 'package:shared_preferences/shared_preferences.dart';

/// Persists the `peerId -> threadId` mapping in [SharedPreferences] so
/// [DirectChatScreen] knows the `threadId` synchronously on frame 1 even
/// after an app restart.
class DmThreadMapStore {
  DmThreadMapStore(this._preferences);

  final SharedPreferences _preferences;

  static const _prefix = 'dm.thread_map.';

  String _key(String userId, String peerId) => '$_prefix$userId.$peerId';

  String? read(String userId, String peerId) {
    try {
      final value = _preferences.getString(_key(userId, peerId));
      return (value == null || value.isEmpty) ? null : value;
    } on Object {
      return null;
    }
  }

  Future<void> write(String userId, String peerId, String threadId) async {
    try {
      await _preferences.setString(_key(userId, peerId), threadId);
    } on Object {
      // Best-effort cache; ignore quota/storage errors.
    }
  }

  static Future<void> clearAll(SharedPreferences preferences) async {
    try {
      final keys = preferences
          .getKeys()
          .where((key) => key.startsWith(_prefix))
          .toList(growable: false);
      for (final key in keys) {
        await preferences.remove(key);
      }
    } on Object {
      // Ignore cleanup errors.
    }
  }
}
