import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/animal_avatar.dart';
import '../domain/profile_details.dart';

/// Last known profile for one signed-in user.
///
/// Allows `watchProfile()` to emit immediately on frame 1 even when offline.
class ProfileCache {
  ProfileCache(this._preferences, {required this.userId});

  final SharedPreferences _preferences;
  final String userId;

  static const _prefix = 'profile.cache.';

  String get _key => '$_prefix$userId';

  ProfileDetails? read() {
    final raw = _preferences.getString(_key);
    if (raw == null) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;

    try {
      final id = decoded['userId'] as String?;
      final displayName = decoded['displayName'] as String?;
      final avatarId = decoded['avatarId'] as String?;
      final createdAt = DateTime.tryParse('${decoded['createdAt']}')?.toLocal();
      if (id == null || displayName == null || createdAt == null) return null;
      return ProfileDetails(
        userId: id,
        displayName: displayName,
        avatarId: (avatarId == null || avatarId.isEmpty)
            ? AnimalAvatar.fallbackId
            : avatarId,
        createdAt: createdAt,
      );
    } on Object {
      return null;
    }
  }

  Future<void> write(ProfileDetails profile) async {
    try {
      final encoded = jsonEncode({
        'userId': profile.userId,
        'displayName': profile.displayName,
        'avatarId': profile.avatarId,
        'createdAt': profile.createdAt.toUtc().toIso8601String(),
      });
      await _preferences.setString(_key, encoded);
    } on Object {
      // Best-effort cache; ignore quota/storage errors.
    }
  }

  Future<void> clear() async {
    try {
      await _preferences.remove(_key);
    } on Object {
      // Ignore cleanup errors.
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
