import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/thread_file_store.dart';
import '../../chat/domain/chat_message.dart';
import '../domain/dm_message.dart';

/// Local disk cache for the latest messages in one direct message thread.
///
/// Caps stored messages to 50 on Web (respecting `localStorage` limits) and
/// 100 on mobile/desktop.
class DmCache {
  DmCache(SharedPreferences preferences, {required this.threadId})
    : _store = ThreadFileStore(preferences, namespace: 'dm', id: threadId);

  final String threadId;
  final ThreadFileStore _store;

  static final Map<String, List<DmMessage>> _memoryCache = {};

  static int get maxEntries => kIsWeb ? 50 : 100;

  /// Synchronous hot-cache lookup so reopening a DM emits on frame 1 without
  /// waiting on an async disk read.
  List<DmMessage>? readMemory() => _memoryCache[threadId];

  static void clearMemory() => _memoryCache.clear();

  Future<List<DmMessage>?> read() async {
    final inMemory = _memoryCache[threadId];
    if (inMemory != null) return inMemory;

    final raw = await _store.read();
    if (raw == null) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;

    final messages = <DmMessage>[];
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        messages.add(_decodeMessage(entry));
      } on Object {
        continue;
      }
    }
    _memoryCache[threadId] = List.unmodifiable(messages);
    return messages;
  }

  Future<void> write(List<DmMessage> messages) async {
    try {
      final start = messages.length > maxEntries
          ? messages.length - maxEntries
          : 0;
      final tail = messages.sublist(start);
      _memoryCache[threadId] = List.unmodifiable(tail);
      final encoded = jsonEncode([
        for (final message in tail) _encodeMessage(message),
      ]);
      await _store.write(encoded);
    } on Object {
      // Best-effort cache; never crash on serialization/quota errors.
    }
  }

  Future<void> clear() {
    _memoryCache.remove(threadId);
    return _store.clear();
  }

  static Map<String, Object?> _encodeMessage(DmMessage m) => {
    'id': m.id,
    'threadId': m.threadId,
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
    'createdAt': m.createdAt.toUtc().toIso8601String(),
    if (m.replyTo != null)
      'replyTo': {
        'id': m.replyTo!.id,
        'senderId': m.replyTo!.senderId,
        'senderName': m.replyTo!.senderName,
        if (m.replyTo!.text != null) 'text': m.replyTo!.text,
        if (m.replyTo!.mediaPreview != null)
          'mediaPreview': m.replyTo!.mediaPreview,
      },
    if (m.editedAt != null) 'editedAt': m.editedAt!.toUtc().toIso8601String(),
    if (m.attachmentPath != null) 'attachmentPath': m.attachmentPath,
    if (m.attachmentName != null) 'attachmentName': m.attachmentName,
    if (m.attachmentSize != null) 'attachmentSize': m.attachmentSize,
    if (m.attachmentMime != null) 'attachmentMime': m.attachmentMime,
    if (m.attachmentExpiresAt != null)
      'attachmentExpiresAt': m.attachmentExpiresAt!.toUtc().toIso8601String(),
    if (m.attachmentExpired) 'attachmentExpired': true,
  };

  static DmMessage _decodeMessage(Map<String, dynamic> json) {
    final replyRaw = json['replyTo'];
    final replyTo = replyRaw is Map<String, dynamic>
        ? ChatMessageReply(
            id: replyRaw['id'] as String,
            senderId: (replyRaw['senderId'] as String?) ?? '',
            senderName: (replyRaw['senderName'] as String?) ?? 'Unknown',
            text: replyRaw['text'] as String?,
            mediaPreview: replyRaw['mediaPreview'] as String?,
          )
        : null;

    return DmMessage(
      id: json['id'] as String,
      threadId: json['threadId'] as String,
      senderId: json['senderId'] as String,
      senderName: (json['senderName'] as String?) ?? 'Unknown',
      senderAvatarUrl: json['senderAvatarUrl'] as String?,
      senderAvatarColor:
          (json['senderAvatarColor'] as num?)?.toInt() ?? 0xFF6F9E62,
      kind: ChatMessageKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => ChatMessageKind.text,
      ),
      text: json['text'] as String?,
      placeLabel: json['placeLabel'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      gifUrl: json['gifUrl'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      replyTo: replyTo,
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
  }
}
