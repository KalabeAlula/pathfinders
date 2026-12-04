import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/thread_file_store.dart';
import '../domain/chat_message.dart';
import '../domain/chat_poll.dart';

/// Local disk cache for the latest messages in one circle's group chat.
///
/// Caps stored messages to 50 on Web (respecting the ~5 MB `localStorage`
/// limit) and 100 on mobile/desktop.
class ChatCache {
  ChatCache(SharedPreferences preferences, {required this.circleId})
    : _store = ThreadFileStore(preferences, namespace: 'chat', id: circleId);

  final String circleId;
  final ThreadFileStore _store;

  static int get maxEntries => kIsWeb ? 50 : 100;

  Future<List<ChatMessage>?> read() async {
    final raw = await _store.read();
    if (raw == null) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;

    final messages = <ChatMessage>[];
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        messages.add(_decodeMessage(entry));
      } on Object {
        // Skip a single corrupt entry rather than discarding the thread.
        continue;
      }
    }
    return messages;
  }

  Future<void> write(List<ChatMessage> messages) async {
    try {
      final start = messages.length > maxEntries
          ? messages.length - maxEntries
          : 0;
      final tail = messages.sublist(start);
      final encoded = jsonEncode([
        for (final message in tail) _encodeMessage(message),
      ]);
      await _store.write(encoded);
    } on Object {
      // Best-effort cache; never crash on serialization/quota errors.
    }
  }

  Future<void> clear() => _store.clear();

  static Map<String, Object?> _encodeMessage(ChatMessage m) => {
    'id': m.id,
    'senderId': m.senderId,
    'senderName': m.senderName,
    if (m.senderAvatarUrl != null) 'senderAvatarUrl': m.senderAvatarUrl,
    'senderAvatarColor': m.senderAvatarColor,
    'kind': m.kind.name,
    if (m.text != null) 'text': m.text,
    if (m.placeLabel != null) 'placeLabel': m.placeLabel,
    if (m.latitude != null) 'latitude': m.latitude,
    if (m.longitude != null) 'longitude': m.longitude,
    if (m.gifUrl != null) 'gifUrl': m.gifUrl,
    if (m.poll != null) 'poll': _encodePoll(m.poll!),
    'createdAt': m.createdAt.toUtc().toIso8601String(),
    if (m.replyTo != null) 'replyTo': _encodeReply(m.replyTo!),
    if (m.mentionedUserIds.isNotEmpty) 'mentionedUserIds': m.mentionedUserIds,
    if (m.editedAt != null) 'editedAt': m.editedAt!.toUtc().toIso8601String(),
    if (m.attachmentPath != null) 'attachmentPath': m.attachmentPath,
    if (m.attachmentName != null) 'attachmentName': m.attachmentName,
    if (m.attachmentSize != null) 'attachmentSize': m.attachmentSize,
    if (m.attachmentMime != null) 'attachmentMime': m.attachmentMime,
    if (m.attachmentExpiresAt != null)
      'attachmentExpiresAt': m.attachmentExpiresAt!.toUtc().toIso8601String(),
    if (m.attachmentExpired) 'attachmentExpired': true,
  };

  static ChatMessage _decodeMessage(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    senderId: json['senderId'] as String,
    senderName: (json['senderName'] as String?) ?? 'A member',
    senderAvatarUrl: json['senderAvatarUrl'] as String?,
    senderAvatarColor: (json['senderAvatarColor'] as num?)?.toInt() ?? 0xFF6F9E62,
    kind: ChatMessageKind.values.firstWhere(
      (k) => k.name == json['kind'],
      orElse: () => ChatMessageKind.text,
    ),
    text: json['text'] as String?,
    placeLabel: json['placeLabel'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    gifUrl: json['gifUrl'] as String?,
    poll: json['poll'] is Map<String, dynamic>
        ? _decodePoll(json['poll'] as Map<String, dynamic>)
        : null,
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    replyTo: json['replyTo'] is Map<String, dynamic>
        ? _decodeReply(json['replyTo'] as Map<String, dynamic>)
        : null,
    mentionedUserIds:
        (json['mentionedUserIds'] as List?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const [],
    editedAt: json['editedAt'] is String
        ? DateTime.tryParse(json['editedAt'] as String)?.toLocal()
        : null,
    attachmentPath: json['attachmentPath'] as String?,
    attachmentName: json['attachmentName'] as String?,
    attachmentSize: (json['attachmentSize'] as num?)?.toInt(),
    attachmentMime: json['attachmentMime'] as String?,
    attachmentExpiresAt: json['attachmentExpiresAt'] is String
        ? DateTime.tryParse(json['attachmentExpiresAt'] as String)?.toLocal()
        : null,
    attachmentExpired: json['attachmentExpired'] as bool? ?? false,
  );

  static Map<String, Object?> _encodeReply(ChatMessageReply r) => {
    'id': r.id,
    'senderId': r.senderId,
    'senderName': r.senderName,
    if (r.text != null) 'text': r.text,
    if (r.mediaPreview != null) 'mediaPreview': r.mediaPreview,
  };

  static ChatMessageReply _decodeReply(Map<String, dynamic> json) =>
      ChatMessageReply(
        id: json['id'] as String,
        senderId: (json['senderId'] as String?) ?? '',
        senderName: (json['senderName'] as String?) ?? 'A member',
        text: json['text'] as String?,
        mediaPreview: json['mediaPreview'] as String?,
      );

  static Map<String, Object?> _encodePoll(ChatPoll poll) => {
    'options': [
      for (final o in poll.options)
        {
          'id': o.id,
          'position': o.position,
          'label': o.label,
          if (o.latitude != null) 'latitude': o.latitude,
          if (o.longitude != null) 'longitude': o.longitude,
          if (o.placeLabel != null) 'placeLabel': o.placeLabel,
          'voterIds': o.voterIds,
        },
    ],
  };

  static ChatPoll? _decodePoll(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    if (rawOptions is! List) return null;
    final options = <ChatPollOption>[];
    for (final entry in rawOptions) {
      if (entry is! Map<String, dynamic>) continue;
      options.add(
        ChatPollOption(
          id: entry['id'] as String,
          position: (entry['position'] as num?)?.toInt() ?? options.length,
          label: entry['label'] as String,
          latitude: (entry['latitude'] as num?)?.toDouble(),
          longitude: (entry['longitude'] as num?)?.toDouble(),
          placeLabel: entry['placeLabel'] as String?,
          voterIds:
              (entry['voterIds'] as List?)?.whereType<String>().toList(
                growable: false,
              ) ??
              const [],
        ),
      );
    }
    if (options.length < 2) return null;
    return ChatPoll(options: List.unmodifiable(options));
  }
}
