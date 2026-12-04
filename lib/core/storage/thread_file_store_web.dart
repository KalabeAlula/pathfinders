import 'package:shared_preferences/shared_preferences.dart';

import 'thread_file_store.dart';

const _prefix = 'thread.cache.';

ThreadFileStore createThreadFileStore(
  SharedPreferences preferences, {
  required String namespace,
  required String id,
}) => _WebThreadFileStore(preferences, key: '$_prefix$namespace.$id');

Future<void> clearAllThreadFiles(SharedPreferences preferences) async {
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

class _WebThreadFileStore implements ThreadFileStore {
  _WebThreadFileStore(this._preferences, {required this.key});

  final SharedPreferences _preferences;
  final String key;

  @override
  Future<String?> read() async {
    try {
      return _preferences.getString(key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String content) async {
    try {
      await _preferences.setString(key, content);
    } on Object {
      // Browser localStorage has a ~5 MB quota; never crash if full.
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _preferences.remove(key);
    } on Object {
      // Ignore cleanup errors.
    }
  }
}
