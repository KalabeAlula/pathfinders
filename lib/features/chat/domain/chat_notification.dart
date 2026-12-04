import 'dart:convert';

import 'chat_message.dart';

/// What the operating system renders when a message arrives while the app is
/// away from the screen.
class ChatNotification {
  const ChatNotification({
    required this.id,
    required this.circleId,
    required this.senderName,
    required this.title,
    required this.body,
    required this.payload,
    this.threadId,
    this.peerId,
  });

  factory ChatNotification.fromMessage({
    required ChatMessage message,
    required String circleId,
    required String circleName,
  }) {
    return ChatNotification(
      // Stable per message so a redelivered row replaces its own entry.
      id: message.id.hashCode & 0x7fffffff,
      circleId: circleId,
      senderName: message.senderName,
      title: '${message.senderName} • $circleName',
      body: chatNotificationBody(message),
      payload: jsonEncode({'kind': 'chat', 'circle_id': circleId}),
    );
  }

  /// Mirrors [ChatNotification.fromMessage] for messages that arrived as a
  /// cloud push, so both paths post the same grouped entry.
  factory ChatNotification.fromPush({
    required String messageId,
    required String circleId,
    required String senderName,
    required String title,
    required String body,
  }) {
    return ChatNotification(
      id: messageId.hashCode & 0x7fffffff,
      circleId: circleId,
      senderName: senderName,
      title: title,
      body: body,
      payload: jsonEncode({'kind': 'chat', 'circle_id': circleId}),
    );
  }

  /// Creates a notification for a direct message push.
  factory ChatNotification.fromDirectMessagePush({
    required String threadId,
    required String peerId,
    required String senderName,
    required String title,
    required String body,
  }) {
    return ChatNotification(
      id: threadId.hashCode & 0x7fffffff,
      circleId: '', // DMs don't belong to a circle
      threadId: threadId,
      peerId: peerId,
      senderName: senderName,
      title: title,
      body: body,
      payload: jsonEncode({
        'type': 'dm',
        'kind': 'dm',
        'thread_id': threadId,
        'sender_id': peerId,
        'peer_id': peerId,
      }),
    );
  }

  final int id;
  final String circleId;
  final String senderName;
  final String title;
  final String body;

  /// For DMs only: the thread ID
  final String? threadId;

  /// For DMs only: the peer (sender) ID
  final String? peerId;

  /// Carried with the notification so a tap can open the right circle later.
  final String payload;

  static String groupKeyFor(String circleId) => 'chat-$circleId';

  static String groupKeyForDm(String threadId) => 'dm-$threadId';

  static int summaryIdFor(String circleId) =>
      'chat-summary-$circleId'.hashCode & 0x7fffffff;

  static int summaryIdForDm(String threadId) =>
      'dm-summary-$threadId'.hashCode & 0x7fffffff;
}

String chatNotificationBody(ChatMessage message) => switch (message.kind) {
  ChatMessageKind.text => message.text ?? '',
  ChatMessageKind.locationShare => '📍 Shared a location',
  ChatMessageKind.destinationUpdate => '📍 Updated the destination',
  ChatMessageKind.gif => 'Sent a GIF',
  ChatMessageKind.poll => '🗳️ Started a vote',
  ChatMessageKind.file => '📎 ${message.attachmentName ?? "Sent a file"}',
};

/// The circle a notification payload points at, or null for payloads this
/// feature does not own (warmth, or malformed data).
String? chatCircleFromPayload(String? payload) {
  if (payload == null) return null;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map<String, dynamic> && decoded['kind'] == 'chat') {
      final circleId = decoded['circle_id'];
      if (circleId is String && circleId.isNotEmpty) return circleId;
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Extracts the thread ID from a DM notification payload.
String? dmThreadFromPayload(String? payload) {
  if (payload == null) return null;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map<String, dynamic> && decoded['kind'] == 'dm') {
      final threadId = decoded['thread_id'];
      if (threadId is String && threadId.isNotEmpty) return threadId;
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Extracts the peer ID from a DM notification payload.
String? dmPeerFromPayload(String? payload) {
  if (payload == null) return null;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map<String, dynamic> && decoded['kind'] == 'dm') {
      final peerId = decoded['peer_id'];
      if (peerId is String && peerId.isNotEmpty) return peerId;
    }
  } on FormatException {
    return null;
  }
  return null;
}
