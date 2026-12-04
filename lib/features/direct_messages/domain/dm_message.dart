import '../../chat/domain/chat_message.dart';
import '../../location/domain/geo_point.dart';

/// A direct message in a 1-on-1 thread.
/// 
/// Reuses ChatMessage internally for consistency but adds thread_id.
class DmMessage {
  const DmMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.senderName,
    required this.kind,
    required this.createdAt,
    this.senderAvatarUrl,
    this.senderAvatarColor = 0xFF6F9E62,
    this.text,
    this.placeLabel,
    this.latitude,
    this.longitude,
    this.gifUrl,
    this.replyTo,
    this.editedAt,
    this.attachmentPath,
    this.attachmentName,
    this.attachmentSize,
    this.attachmentMime,
    this.attachmentExpiresAt,
    this.attachmentExpired = false,
  });

  final String id;
  final String threadId;
  final String senderId;
  final String senderName;
  final String? senderAvatarUrl;
  final int senderAvatarColor;
  final ChatMessageKind kind;
  final String? text;
  final String? placeLabel;
  final double? latitude;
  final double? longitude;
  final String? gifUrl;
  final DateTime createdAt;
  final ChatMessageReply? replyTo;
  final DateTime? editedAt;
  
  // Attachment fields
  final String? attachmentPath;
  final String? attachmentName;
  final int? attachmentSize;
  final String? attachmentMime;
  final DateTime? attachmentExpiresAt;
  final bool attachmentExpired;

  bool get hasLocation => latitude != null && longitude != null;
  bool get isGif => kind == ChatMessageKind.gif;
  bool get isFile => kind == ChatMessageKind.file;
  bool get isEdited => editedAt != null;

  GeoPoint? get point =>
      hasLocation ? GeoPoint(latitude: latitude!, longitude: longitude!) : null;

  String get attachmentSizeFormatted {
    if (attachmentSize == null) return '';
    final kb = attachmentSize! / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  int? get daysUntilExpiration {
    if (attachmentExpiresAt == null || attachmentExpired) return null;
    final now = DateTime.now();
    if (attachmentExpiresAt!.isBefore(now)) return 0;
    return attachmentExpiresAt!.difference(now).inDays;
  }

  bool get attachmentIsAvailable =>
      attachmentPath != null &&
      !attachmentExpired &&
      (attachmentExpiresAt?.isAfter(DateTime.now()) ?? false);

  String get quotePreview {
    if (isGif) return 'GIF';
    if (isFile) return attachmentName ?? 'File';
    if (text != null) return text!;
    final place = placeLabel;
    return switch (kind) {
      ChatMessageKind.locationShare =>
        place == null ? 'Shared a location' : 'Shared $place',
      ChatMessageKind.text ||
      ChatMessageKind.gif ||
      ChatMessageKind.file => 'Message',
      _ => 'Message',
    };
  }

  String get senderFirstName {
    final parts = senderName.split(' ');
    return parts.isEmpty ? senderName : parts.first;
  }

  /// The quote card a reply to this message shows.
  ChatMessageReply toReply() => ChatMessageReply(
    id: id,
    senderId: senderId,
    senderName: senderName,
    text: switch (kind) {
      ChatMessageKind.text => text,
      ChatMessageKind.file => attachmentName ?? 'File',
      _ => null,
    },
    mediaPreview: switch (kind) {
      ChatMessageKind.locationShare =>
        placeLabel == null ? 'Shared a location' : 'Shared $placeLabel',
      ChatMessageKind.gif => 'GIF',
      _ => null,
    },
  );

  /// Convert to ChatMessage for reusing chat UI components
  ChatMessage toChatMessage() {
    return ChatMessage(
      id: id,
      senderId: senderId,
      senderName: senderName,
      senderAvatarUrl: senderAvatarUrl,
      senderAvatarColor: senderAvatarColor,
      kind: kind,
      text: text,
      placeLabel: placeLabel,
      latitude: latitude,
      longitude: longitude,
      gifUrl: gifUrl,
      createdAt: createdAt,
      replyTo: replyTo,
      mentionedUserIds: const [], // No mentions in DMs
      editedAt: editedAt,
      attachmentPath: attachmentPath,
      attachmentName: attachmentName,
      attachmentSize: attachmentSize,
      attachmentMime: attachmentMime,
      attachmentExpiresAt: attachmentExpiresAt,
      attachmentExpired: attachmentExpired,
    );
  }

  factory DmMessage.fromJson(Map<String, dynamic> json) {
    final kindStr = json['kind'] as String;
    final kind = switch (kindStr) {
      'text' => ChatMessageKind.text,
      'location_share' => ChatMessageKind.locationShare,
      'gif' => ChatMessageKind.gif,
      'file' => ChatMessageKind.file,
      _ => ChatMessageKind.text,
    };

    ChatMessageReply? replyTo;
    final replyToJson = json['reply_to'];
    if (replyToJson is ChatMessageReply) {
      replyTo = replyToJson;
    } else if (replyToJson is Map<String, dynamic>) {
      final replyKind = replyToJson['kind'] as String?;
      final replyPlace = replyToJson['place_label'] as String?;
      final replySender = replyToJson['sender'];
      final replySenderName =
          replyToJson['sender_name'] as String? ??
          (replySender is Map<String, dynamic>
              ? replySender['display_name'] as String?
              : null) ??
          'Unknown';
      replyTo = ChatMessageReply(
        id: replyToJson['id'] as String,
        senderId: replyToJson['sender_id'] as String,
        senderName: replySenderName,
        text: switch (replyKind) {
          'text' || null => replyToJson['body'] as String?,
          'file' => replyToJson['attachment_name'] as String? ?? 'File',
          _ => null,
        },
        mediaPreview: switch (replyKind) {
          'location_share' =>
            replyPlace == null ? 'Shared a location' : 'Shared $replyPlace',
          'gif' => 'GIF',
          _ => replyPlace,
        },
      );
    }

    return DmMessage(
      id: json['id'] as String,
      threadId: json['thread_id'] as String,
      senderId: json['sender_id'] as String,
      senderName: json['sender_name'] as String? ?? 'Unknown',
      senderAvatarColor:
          (json['sender_avatar_color'] as int?) ?? 0xFF6F9E62,
      kind: kind,
      text: json['body'] as String?,
      placeLabel: json['place_label'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      gifUrl: kindStr == 'gif' ? json['body'] as String? : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      replyTo: replyTo,
      editedAt: json['edited_at'] == null
          ? null
          : DateTime.parse(json['edited_at'] as String),
      attachmentPath: json['attachment_path'] as String?,
      attachmentName: json['attachment_name'] as String?,
      attachmentSize: (json['attachment_size'] as num?)?.toInt(),
      attachmentMime: json['attachment_mime'] as String?,
      attachmentExpiresAt: json['attachment_expires_at'] == null
          ? null
          : DateTime.parse(json['attachment_expires_at'] as String),
      attachmentExpired: (json['attachment_expired'] as bool?) ?? false,
    );
  }
}
