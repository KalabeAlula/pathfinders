import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../chat/domain/chat_message.dart';
import '../domain/dm_failure.dart';
import '../domain/dm_message.dart';
import '../domain/dm_repository.dart';
import '../domain/dm_thread.dart';

/// Supabase implementation of DM repository.
class SupabaseDmRepository implements DmRepository {
  SupabaseDmRepository(this._client, {required this.threadId});

  final sb.SupabaseClient _client;
  final String threadId;

  DateTime? _cursor;
  final List<_PendingEcho> _pending = [];
  final Set<String> _confirmedIds = {};
  final StreamController<void> _wake = StreamController<void>.broadcast();
  bool _needsFullFetch = true;

  static const _refreshDebounce = Duration(milliseconds: 250);
  static const _cursorOverlap = Duration(seconds: 5);

  static const _columns =
      'id, thread_id, sender_id, kind, body, latitude, longitude, place_label, '
      'created_at, edited_at, reply_to_id, '
      'attachment_path, attachment_name, attachment_size, attachment_mime, '
      'attachment_expires_at, attachment_expired, '
      'sender:profiles!direct_messages_sender_id_fkey'
      '(display_name, avatar_color)';

  @override
  void forceRefresh(String threadId) {
    if (threadId != this.threadId) return;
    _needsFullFetch = true;
    developer.log(
      'forceRefresh requested for thread $threadId',
      name: 'pathfinders.dm',
    );
    _wake.add(null);
  }

  @override
  Stream<List<DmMessage>> watchMessages(String threadId) {
    if (threadId != this.threadId) {
      return Stream.error(
        DmFailure('Repository initialized for different thread'),
      );
    }

    final out = StreamController<List<DmMessage>>();
    Timer? debounce;
    sb.RealtimeChannel? channel;
    StreamSubscription<void>? wake;
    var messages = const <DmMessage>[];
    _needsFullFetch = true;
    var fetching = false;
    var fetchAgain = false;

    Future<void> refresh() async {
      if (fetching) {
        fetchAgain = true;
        return;
      }
      fetching = true;
      try {
        do {
          fetchAgain = false;
          try {
            developer.log(
              'refresh: needsFullFetch=$_needsFullFetch cursor=$_cursor',
              name: 'pathfinders.dm',
            );
            messages = _needsFullFetch
                ? await _fetch()
                : await _fetchSince(messages);
            _needsFullFetch = false;
            _dropConfirmed(messages);
            developer.log(
              'refresh: loaded ${messages.length} messages',
              name: 'pathfinders.dm',
            );
            if (!out.isClosed) {
              out.add([...messages, ..._pending.map((p) => p.message)]);
            }
          } catch (error, stack) {
            developer.log(
              'Could not refresh DM thread',
              name: 'pathfinders.dm',
              error: error,
              stackTrace: stack,
            );
            if (!out.isClosed) {
              out.addError(error, stack);
            }
            return; // Stop retrying on error
          }
        } while (fetchAgain);
      } finally {
        fetching = false;
      }
    }

    void scheduleRefresh() {
      debounce?.cancel();
      debounce = Timer(_refreshDebounce, () => unawaited(refresh()));
    }

    void onChange(Map<String, dynamic> message) {
      final body = message['payload'];
      final table = body is Map ? body['table'] : message['table'];
      final messageInsert =
          message['event'] == 'INSERT' &&
          (table == null || table == 'direct_messages');
      if (!messageInsert) _needsFullFetch = true;
      scheduleRefresh();
    }

    out.onListen = () {
      channel =
          _client.channel(
              'dm:$threadId',
              opts: const sb.RealtimeChannelConfig(private: true),
            )
            ..onBroadcast(event: '*', callback: (message) => onChange(message))
            ..subscribe((status, error) {
              developer.log(
                'Realtime subscription status: $status, error: $error',
                name: 'pathfinders.dm',
              );
              if (status != sb.RealtimeSubscribeStatus.channelError &&
                  status != sb.RealtimeSubscribeStatus.timedOut) {
                return;
              }
              developer.log(
                'Could not join DM broadcast topic',
                name: 'pathfinders.dm',
                error: error,
              );
            });
      wake = _wake.stream.listen((_) => unawaited(refresh()));
      unawaited(refresh());
    };

    out.onCancel = () async {
      debounce?.cancel();
      await wake?.cancel();
      final active = channel;
      channel = null;
      if (active != null) await _client.removeChannel(active);
      await out.close();
    };

    return out.stream;
  }

  Future<List<DmMessage>> _fetch() async {
    developer.log(
      'Fetching all messages for thread $threadId',
      name: 'pathfinders.dm',
    );

    final response = await _client
        .from('direct_messages')
        .select('''
          $_columns,
          reply_to:direct_messages!reply_to_id(
            id, sender_id, kind, body, place_label, attachment_name,
            sender:profiles!direct_messages_sender_id_fkey(display_name)
          )
        ''')
        .eq('thread_id', threadId)
        .order('created_at', ascending: false)
        .limit(200);

    developer.log(
      'Received ${response.length} rows from database',
      name: 'pathfinders.dm',
    );

    final messages = <DmMessage>[];
    for (final row in response) {
      final message = _parseMessage(row);
      if (message != null) messages.add(message);
    }

    if (messages.isNotEmpty) {
      _cursor = messages
          .map((m) => m.createdAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    // Return chronological order (oldest -> newest) for reverse: true ListView.
    messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    developer.log(
      'Parsed ${messages.length} valid messages',
      name: 'pathfinders.dm',
    );

    return messages;
  }

  Future<List<DmMessage>> _fetchSince(List<DmMessage> current) async {
    final cursor = _cursor;
    if (cursor == null) return _fetch();

    final since = cursor.subtract(_cursorOverlap);
    final response = await _client
        .from('direct_messages')
        .select('''
          $_columns,
          reply_to:direct_messages!reply_to_id(
            id, sender_id, kind, body, place_label, attachment_name,
            sender:profiles!direct_messages_sender_id_fkey(display_name)
          )
        ''')
        .eq('thread_id', threadId)
        .gte('created_at', since.toIso8601String())
        .order('created_at', ascending: false)
        .limit(100);

    final fetched = <DmMessage>[];
    for (final row in response) {
      final message = _parseMessage(row);
      if (message != null) fetched.add(message);
    }

    if (fetched.isNotEmpty) {
      _cursor = fetched
          .map((m) => m.createdAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    final combined = [...current, ...fetched];
    final unique = <String, DmMessage>{};
    for (final m in combined) {
      unique[m.id] = m;
    }

    // Keep chronological order (oldest -> newest).
    final result = unique.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    return result;
  }

  DmMessage? _parseMessage(Map<String, dynamic> row) {
    try {
      final sender = row['sender'];
      final senderName = sender is Map<String, dynamic>
          ? (sender['display_name'] as String?) ?? 'Unknown'
          : 'Unknown';
      final senderColor = sender is Map<String, dynamic>
          ? (sender['avatar_color'] as int?) ?? 0xFF6F9E62
          : 0xFF6F9E62;

      ChatMessageReply? replyTo;
      final replyToData = row['reply_to'];
      if (replyToData != null && replyToData is Map<String, dynamic>) {
        final replySender = replyToData['sender'];
        final replySenderName = replySender is Map<String, dynamic>
            ? (replySender['display_name'] as String?) ?? 'Unknown'
            : 'Unknown';
        final replyKind = replyToData['kind'] as String?;
        final replyPlace = replyToData['place_label'] as String?;

        replyTo = ChatMessageReply(
          id: replyToData['id'] as String,
          senderId: replyToData['sender_id'] as String,
          senderName: replySenderName,
          text: switch (replyKind) {
            'text' => replyToData['body'] as String?,
            'file' => replyToData['attachment_name'] as String? ?? 'File',
            _ => null,
          },
          mediaPreview: switch (replyKind) {
            'location_share' =>
              replyPlace == null ? 'Shared a location' : 'Shared $replyPlace',
            'gif' => 'GIF',
            _ => null,
          },
        );
      }

      return DmMessage.fromJson({
        ...row,
        'sender_name': senderName,
        'sender_avatar_color': senderColor,
        'reply_to': ?replyTo,
      });
    } catch (error) {
      developer.log(
        'Failed to parse DM message',
        name: 'pathfinders.dm',
        error: error,
      );
      return null;
    }
  }

  void _dropConfirmed(List<DmMessage> messages) {
    _confirmedIds
      ..clear()
      ..addAll(messages.map((m) => m.id));
    _pending.removeWhere(
      (p) => _confirmedIds.contains(p.confirmedId ?? p.message.id),
    );
  }

  void _confirmPending(String? tempId, String? realId) {
    if (tempId == null) return;
    if (realId == null || _confirmedIds.contains(realId)) {
      _pending.removeWhere((p) => p.tempId == tempId);
      _wake.add(null);
      return;
    }
    for (final p in _pending) {
      if (p.tempId == tempId) {
        p.confirmedId = realId;
        break;
      }
    }
    _wake.add(null);
  }

  void _removePending(String? tempId) {
    if (tempId == null) return;
    _pending.removeWhere((p) => p.tempId == tempId);
    _wake.add(null);
  }

  @override
  Future<void> sendText({
    required String threadId,
    required String senderId,
    required String text,
    DmMessage? replyTo,
    DmSender? localEcho,
  }) async {
    if (threadId != this.threadId) {
      throw DmFailure('Repository initialized for different thread');
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) throw DmFailure('Message cannot be empty');

    String? tempId;
    if (localEcho != null) {
      tempId = _tempId();
      final echo = DmMessage(
        id: tempId,
        threadId: threadId,
        senderId: senderId,
        senderName: localEcho.displayName,
        senderAvatarColor: localEcho.avatarColor,
        kind: ChatMessageKind.text,
        text: trimmed,
        createdAt: DateTime.now(),
        replyTo: replyTo?.toReply(),
      );
      _pending.add(_PendingEcho(tempId, echo));
      _wake.add(null);
    }

    try {
      final inserted = await _client
          .from('direct_messages')
          .insert({
            'thread_id': threadId,
            'sender_id': senderId,
            'kind': 'text',
            'body': trimmed,
            if (replyTo != null) 'reply_to_id': replyTo.id,
          })
          .select('id')
          .single();
      _confirmPending(tempId, inserted['id'] as String?);
    } on sb.PostgrestException catch (e) {
      _removePending(tempId);
      throw DmFailure(e.message);
    } catch (_) {
      _removePending(tempId);
      rethrow;
    }
  }

  @override
  Future<void> shareLocation({
    required String threadId,
    required String senderId,
    required double latitude,
    required double longitude,
    String? placeLabel,
    DmMessage? replyTo,
    DmSender? localEcho,
  }) async {
    if (threadId != this.threadId) {
      throw DmFailure('Repository initialized for different thread');
    }

    String? tempId;
    if (localEcho != null) {
      tempId = _tempId();
      final echo = DmMessage(
        id: tempId,
        threadId: threadId,
        senderId: senderId,
        senderName: localEcho.displayName,
        senderAvatarColor: localEcho.avatarColor,
        kind: ChatMessageKind.locationShare,
        latitude: latitude,
        longitude: longitude,
        placeLabel: placeLabel,
        createdAt: DateTime.now(),
        replyTo: replyTo?.toReply(),
      );
      _pending.add(_PendingEcho(tempId, echo));
      _wake.add(null);
    }

    try {
      final inserted = await _client
          .from('direct_messages')
          .insert({
            'thread_id': threadId,
            'sender_id': senderId,
            'kind': 'location_share',
            'latitude': latitude,
            'longitude': longitude,
            'place_label': ?placeLabel,
            if (replyTo != null) 'reply_to_id': replyTo.id,
          })
          .select('id')
          .single();
      _confirmPending(tempId, inserted['id'] as String?);
    } on sb.PostgrestException catch (e) {
      _removePending(tempId);
      throw DmFailure(e.message);
    } catch (_) {
      _removePending(tempId);
      rethrow;
    }
  }

  @override
  Future<void> sendGif({
    required String threadId,
    required String senderId,
    required String url,
    DmMessage? replyTo,
    DmSender? localEcho,
  }) async {
    if (threadId != this.threadId) {
      throw DmFailure('Repository initialized for different thread');
    }

    String? tempId;
    if (localEcho != null) {
      tempId = _tempId();
      final echo = DmMessage(
        id: tempId,
        threadId: threadId,
        senderId: senderId,
        senderName: localEcho.displayName,
        senderAvatarColor: localEcho.avatarColor,
        kind: ChatMessageKind.gif,
        gifUrl: url,
        createdAt: DateTime.now(),
        replyTo: replyTo?.toReply(),
      );
      _pending.add(_PendingEcho(tempId, echo));
      _wake.add(null);
    }

    try {
      final inserted = await _client
          .from('direct_messages')
          .insert({
            'thread_id': threadId,
            'sender_id': senderId,
            'kind': 'gif',
            'body': url,
            if (replyTo != null) 'reply_to_id': replyTo.id,
          })
          .select('id')
          .single();
      _confirmPending(tempId, inserted['id'] as String?);
    } on sb.PostgrestException catch (e) {
      _removePending(tempId);
      throw DmFailure(e.message);
    } catch (_) {
      _removePending(tempId);
      rethrow;
    }
  }

  @override
  Future<void> sendFile({
    required String threadId,
    required String senderId,
    required Uint8List fileBytes,
    required String fileName,
    required String mimeType,
    DmMessage? replyTo,
    DmSender? localEcho,
  }) async {
    if (threadId != this.threadId) {
      throw DmFailure('Repository initialized for different thread');
    }

    if (fileBytes.length > 15 * 1024 * 1024) {
      throw DmFailure('File is too large (max 15 MB)');
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeName = fileName.replaceAll(RegExp(r'[^\w\s\-\.]'), '_');
    final storagePath = 'dm/$threadId/$senderId/${timestamp}_$safeName';

    String? tempId;
    if (localEcho != null) {
      tempId = _tempId();
      final echo = DmMessage(
        id: tempId,
        threadId: threadId,
        senderId: senderId,
        senderName: localEcho.displayName,
        senderAvatarColor: localEcho.avatarColor,
        kind: ChatMessageKind.file,
        attachmentName: fileName,
        attachmentSize: fileBytes.length,
        attachmentMime: mimeType,
        attachmentPath: storagePath,
        attachmentExpiresAt: DateTime.now().add(const Duration(days: 5)),
        createdAt: DateTime.now(),
        replyTo: replyTo?.toReply(),
      );
      _pending.add(_PendingEcho(tempId, echo));
      _wake.add(null);
    }

    try {
      await _client.storage
          .from('chat-attachments')
          .uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: sb.FileOptions(contentType: mimeType),
          );

      final inserted = await _client
          .from('direct_messages')
          .insert({
            'thread_id': threadId,
            'sender_id': senderId,
            'kind': 'file',
            'attachment_path': storagePath,
            'attachment_name': fileName,
            'attachment_size': fileBytes.length,
            'attachment_mime': mimeType,
            'attachment_expires_at': DateTime.now()
                .add(const Duration(days: 5))
                .toIso8601String(),
            if (replyTo != null) 'reply_to_id': replyTo.id,
          })
          .select('id')
          .single();
      _confirmPending(tempId, inserted['id'] as String?);
    } on sb.StorageException catch (e) {
      _removePending(tempId);
      try {
        await _client.storage.from('chat-attachments').remove([storagePath]);
      } catch (_) {}
      throw DmFailure('Upload failed: ${e.message}');
    } on sb.PostgrestException catch (e) {
      _removePending(tempId);
      try {
        await _client.storage.from('chat-attachments').remove([storagePath]);
      } catch (_) {}
      throw DmFailure(e.message);
    } catch (_) {
      _removePending(tempId);
      rethrow;
    }
  }

  @override
  Future<void> editText({
    required String messageId,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw DmFailure('Message cannot be empty');

    try {
      await _client
          .from('direct_messages')
          .update({'body': trimmed})
          .eq('id', messageId);
    } on sb.PostgrestException catch (e) {
      throw DmFailure(e.message);
    }
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    try {
      await _client.from('direct_messages').delete().eq('id', messageId);
    } on sb.PostgrestException catch (e) {
      throw DmFailure(e.message);
    }
  }

  @override
  Future<void> markThreadRead(String threadId) async {
    try {
      await _client.rpc(
        'mark_direct_thread_read',
        params: {'p_thread_id': threadId},
      );
    } on sb.PostgrestException catch (e) {
      developer.log(
        'Failed to mark thread read',
        name: 'pathfinders.dm',
        error: e,
      );
    }
  }

  @override
  Stream<List<DmThread>> watchThreads() {
    return Stream.value([]);
  }

  @override
  Future<DmThread> getOrCreateThread({
    required String currentUserId,
    required String peerId,
  }) async {
    try {
      final existing = await _client
          .from('direct_threads')
          .select()
          .or(
            'and(user_a.eq.$currentUserId,user_b.eq.$peerId),and(user_a.eq.$peerId,user_b.eq.$currentUserId)',
          )
          .maybeSingle();

      if (existing != null) {
        return DmThread.fromJson(existing);
      }

      final created = await _client
          .from('direct_threads')
          .insert({'user_a': currentUserId, 'user_b': peerId})
          .select()
          .single();

      return DmThread.fromJson(created);
    } on sb.PostgrestException catch (e) {
      throw DmFailure(e.message);
    }
  }

  String _tempId() {
    return 'temp_${DateTime.now().microsecondsSinceEpoch}';
  }
}

class _PendingEcho {
  _PendingEcho(this.tempId, this.message);

  final String tempId;
  final DmMessage message;
  String? confirmedId;
}
