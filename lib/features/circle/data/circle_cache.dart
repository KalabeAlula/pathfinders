import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../location/domain/geo_point.dart';
import '../../location/domain/member_status.dart';
import '../../location/domain/privacy_mode.dart';
import '../domain/circle.dart';
import '../domain/circle_member.dart';
import '../domain/circle_snapshot.dart';
import '../domain/circle_summary.dart';
import '../domain/group_type.dart';
import '../domain/user_profile.dart';

/// Last known list of circles for one user.
class CircleListCache {
  CircleListCache(this._preferences, {required this.userId});

  final SharedPreferences _preferences;
  final String userId;

  static const _prefix = 'circle.list.cache.';

  String get _key => '$_prefix$userId';

  List<CircleSummary>? read() {
    final raw = _preferences.getString(_key);
    if (raw == null) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;

    final summaries = <CircleSummary>[];
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        summaries.add(_decodeSummary(entry));
      } on Object {
        continue;
      }
    }
    return summaries;
  }

  Future<void> write(List<CircleSummary> circles) async {
    try {
      final encoded = jsonEncode([
        for (final circle in circles) _encodeSummary(circle),
      ]);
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

  static Map<String, Object?> _encodeSummary(CircleSummary circle) => {
    'id': circle.id,
    'name': circle.name,
    'type': circle.type.dbValue,
    'memberCount': circle.memberCount,
    'createdAt': circle.createdAt.toUtc().toIso8601String(),
    'petId': circle.petId,
    'petName': circle.petName,
    'petLevel': circle.petLevel,
    'petEnergy': circle.petEnergy,
    if (circle.petUpdatedAt != null)
      'petUpdatedAt': circle.petUpdatedAt!.toUtc().toIso8601String(),
    'hasDestination': circle.hasDestination,
  };

  static CircleSummary _decodeSummary(Map<String, dynamic> json) =>
      CircleSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        type: GroupType.fromDb(json['type']),
        memberCount: (json['memberCount'] as num).toInt(),
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        petId: (json['petId'] as String?) ?? 'fox',
        petName: (json['petName'] as String?) ?? 'Momo',
        petLevel: (json['petLevel'] as num?)?.toInt() ?? 1,
        petEnergy: (json['petEnergy'] as num?)?.toDouble() ?? 100.0,
        petUpdatedAt: json['petUpdatedAt'] is String
            ? DateTime.tryParse(json['petUpdatedAt'] as String)?.toLocal()
            : null,
        hasDestination: json['hasDestination'] as bool? ?? false,
      );
}

/// Last known full [CircleSnapshot] (circle, pet stats, members, statuses).
class CircleSnapshotCache {
  CircleSnapshotCache(this._preferences, {required this.circleId});

  final SharedPreferences _preferences;
  final String circleId;

  static const _prefix = 'circle.snapshot.cache.';

  String get _key => '$_prefix$circleId';

  CircleSnapshot? read() {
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
      final circleJson = decoded['circle'];
      final membersJson = decoded['members'];
      if (circleJson is! Map<String, dynamic> || membersJson is! List) {
        return null;
      }

      final now = DateTime.now();
      final members = <CircleMember>[];
      for (final entry in membersJson) {
        if (entry is! Map<String, dynamic>) continue;
        members.add(_decodeMember(entry, now: now));
      }

      return CircleSnapshot(
        circle: _decodeCircle(
          circleJson,
          memberIds: [for (final m in members) m.profile.id],
        ),
        members: members,
      );
    } on Object {
      return null;
    }
  }

  Future<void> write(CircleSnapshot snapshot) async {
    try {
      final encoded = jsonEncode({
        'circle': _encodeCircle(snapshot.circle),
        'members': [for (final m in snapshot.members) _encodeMember(m)],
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

  static Map<String, Object?> _encodeCircle(Circle circle) => {
    'id': circle.id,
    'name': circle.name,
    'inviteCode': circle.inviteCode,
    'createdAt': circle.createdAt.toUtc().toIso8601String(),
    'type': circle.type.dbValue,
    'createdBy': circle.createdBy,
    'petId': circle.petId,
    'petName': circle.petName,
    'petLevel': circle.petLevel,
    'petMood': circle.petMood,
    'petExperience': circle.petExperience,
    'petHunger': circle.petHunger,
    'petEnergy': circle.petEnergy,
    'petHygiene': circle.petHygiene,
    'petHappiness': circle.petHappiness,
    'petLastAction': circle.petLastAction,
    if (circle.petLastActionAt != null)
      'petLastActionAt': circle.petLastActionAt!.toUtc().toIso8601String(),
    if (circle.petUpdatedAt != null)
      'petUpdatedAt': circle.petUpdatedAt!.toUtc().toIso8601String(),
  };

  static Circle _decodeCircle(
    Map<String, dynamic> json, {
    required List<String> memberIds,
  }) => Circle(
    id: json['id'] as String,
    name: json['name'] as String,
    inviteCode: (json['inviteCode'] as String?) ?? '',
    memberIds: memberIds,
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    type: GroupType.fromDb(json['type']),
    createdBy: json['createdBy'] as String?,
    petId: (json['petId'] as String?) ?? 'fox',
    petName: (json['petName'] as String?) ?? 'Momo',
    petLevel: (json['petLevel'] as num?)?.toInt() ?? 1,
    petMood: (json['petMood'] as String?) ?? 'content',
    petExperience: (json['petExperience'] as num?)?.toInt() ?? 0,
    petHunger: (json['petHunger'] as num?)?.toDouble() ?? 70.0,
    petEnergy: (json['petEnergy'] as num?)?.toDouble() ?? 70.0,
    petHygiene: (json['petHygiene'] as num?)?.toDouble() ?? 70.0,
    petHappiness: (json['petHappiness'] as num?)?.toDouble() ?? 70.0,
    petLastAction: json['petLastAction'] as String?,
    petLastActionAt: json['petLastActionAt'] is String
        ? DateTime.tryParse(json['petLastActionAt'] as String)?.toLocal()
        : null,
    petUpdatedAt: json['petUpdatedAt'] is String
        ? DateTime.tryParse(json['petUpdatedAt'] as String)?.toLocal()
        : null,
  );

  static Map<String, Object?> _encodeMember(CircleMember member) => {
    'profile': {
      'id': member.profile.id,
      'displayName': member.profile.displayName,
      'avatarColor': member.profile.avatarColor,
      'avatarId': member.profile.avatarId,
      'statusLine': member.profile.statusLine,
    },
    if (member.status != null)
      'status': {
        'userId': member.status!.userId,
        if (member.status!.location != null) ...{
          'latitude': member.status!.location!.latitude,
          'longitude': member.status!.location!.longitude,
        },
        'batteryPercent': member.status!.batteryPercent,
        'isCharging': member.status!.isCharging,
        'speedKph': member.status!.speedKph,
        'privacyMode': member.status!.privacyMode.name,
        'updatedAt': member.status!.updatedAt.toUtc().toIso8601String(),
        if (member.status!.arrivedAt != null)
          'arrivedAt': member.status!.arrivedAt!.toUtc().toIso8601String(),
      },
  };

  static CircleMember _decodeMember(
    Map<String, dynamic> json, {
    required DateTime now,
  }) {
    final profileJson = json['profile'] as Map<String, dynamic>;
    final profile = UserProfile(
      id: profileJson['id'] as String,
      displayName: profileJson['displayName'] as String,
      avatarColor: (profileJson['avatarColor'] as num).toInt(),
      avatarId: profileJson['avatarId'] as String?,
      statusLine: profileJson['statusLine'] as String?,
    );

    MemberStatus? status;
    final statusJson = json['status'];
    if (statusJson is Map<String, dynamic>) {
      final lat = (statusJson['latitude'] as num?)?.toDouble();
      final lng = (statusJson['longitude'] as num?)?.toDouble();
      final updatedAt = DateTime.parse(
        statusJson['updatedAt'] as String,
      ).toLocal();
      final mode = PrivacyMode.values.firstWhere(
        (m) => m.name == statusJson['privacyMode'],
        orElse: () => PrivacyMode.exact,
      );
      status = MemberStatus(
        userId: statusJson['userId'] as String,
        location: (mode != PrivacyMode.paused && lat != null && lng != null)
            ? GeoPoint(latitude: lat, longitude: lng)
            : null,
        batteryPercent: (statusJson['batteryPercent'] as num?)?.toInt(),
        isCharging: statusJson['isCharging'] as bool? ?? false,
        speedKph: (statusJson['speedKph'] as num?)?.toDouble() ?? 0.0,
        isOnline:
            now.toUtc().difference(updatedAt.toUtc()) <=
            MemberStatus.onlineWindow,
        privacyMode: mode,
        updatedAt: updatedAt,
        arrivedAt: statusJson['arrivedAt'] is String
            ? DateTime.tryParse(statusJson['arrivedAt'] as String)?.toLocal()
            : null,
      );
    }

    return CircleMember(profile: profile, status: status);
  }
}
