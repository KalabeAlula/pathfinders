/// A 1-on-1 direct message thread between two users.
class DmThread {
  const DmThread({
    required this.id,
    required this.userA,
    required this.userB,
    required this.userALastReadAt,
    required this.userBLastReadAt,
    required this.createdAt,
    this.lastMessageAt,
  });

  final String id;
  final String userA;
  final String userB;
  final DateTime userALastReadAt;
  final DateTime userBLastReadAt;
  final DateTime? lastMessageAt;
  final DateTime createdAt;

  /// Get the peer user ID given the current user ID
  String peerIdFor(String currentUserId) {
    if (currentUserId == userA) return userB;
    if (currentUserId == userB) return userA;
    throw StateError('Current user is not a participant in this thread');
  }

  /// Get the last read timestamp for a specific user
  DateTime lastReadFor(String userId) {
    if (userId == userA) return userALastReadAt;
    if (userId == userB) return userBLastReadAt;
    throw StateError('User is not a participant in this thread');
  }

  /// Check if there are unread messages for a specific user
  bool hasUnreadFor(String userId) {
    final lastRead = lastReadFor(userId);
    final lastMsg = lastMessageAt;
    return lastMsg != null && lastMsg.isAfter(lastRead);
  }

  factory DmThread.fromJson(Map<String, dynamic> json) {
    return DmThread(
      id: json['id'] as String,
      userA: json['user_a'] as String,
      userB: json['user_b'] as String,
      userALastReadAt: DateTime.parse(json['user_a_last_read_at'] as String),
      userBLastReadAt: DateTime.parse(json['user_b_last_read_at'] as String),
      lastMessageAt: json['last_message_at'] == null
          ? null
          : DateTime.parse(json['last_message_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_a': userA,
      'user_b': userB,
      'user_a_last_read_at': userALastReadAt.toIso8601String(),
      'user_b_last_read_at': userBLastReadAt.toIso8601String(),
      'last_message_at': lastMessageAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }
}
