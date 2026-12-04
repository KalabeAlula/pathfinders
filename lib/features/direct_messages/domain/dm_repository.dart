import 'dart:typed_data';

import 'dm_message.dart';
import 'dm_thread.dart';

/// Local echo info for optimistic UI updates
class DmSender {
  const DmSender({required this.displayName, required this.avatarColor});

  final String displayName;
  final int avatarColor;
}

/// Repository for 1-on-1 direct messages.
abstract interface class DmRepository {
  /// Watch all DM threads for the current user, ordered by last_message_at
  Stream<List<DmThread>> watchThreads();

  /// Watch messages in a specific DM thread
  Stream<List<DmMessage>> watchMessages(String threadId);

  /// Get or create a thread between two users
  Future<DmThread> getOrCreateThread({
    required String currentUserId,
    required String peerId,
  });

  /// Send a text message
  Future<void> sendText({
    required String threadId,
    required String senderId,
    required String text,
    DmMessage? replyTo,
    DmSender? localEcho,
  });

  /// Share location
  Future<void> shareLocation({
    required String threadId,
    required String senderId,
    required double latitude,
    required double longitude,
    String? placeLabel,
    DmMessage? replyTo,
    DmSender? localEcho,
  });

  /// Send a GIF
  Future<void> sendGif({
    required String threadId,
    required String senderId,
    required String url,
    DmMessage? replyTo,
    DmSender? localEcho,
  });

  /// Upload and send a file
  Future<void> sendFile({
    required String threadId,
    required String senderId,
    required Uint8List fileBytes,
    required String fileName,
    required String mimeType,
    DmMessage? replyTo,
    DmSender? localEcho,
  });

  /// Edit own message
  Future<void> editText({required String messageId, required String text});

  /// Delete own message
  Future<void> deleteMessage(String messageId);

  /// Mark thread as read
  Future<void> markThreadRead(String threadId);

  /// Forces an immediate re-fetch (after app resume or tab switch).
  void forceRefresh(String threadId, {bool full = true});

  /// Loads an older page of messages before the oldest currently loaded
  /// message. Returns true if more older messages may still exist.
  Future<bool> loadOlder();

  bool get hasMoreOlder;
}
