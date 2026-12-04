import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../chat/data/local_chat_notifier.dart';

part 'dm_notification_providers.g.dart';

/// The DM thread a notification tap asked to open. The shell consumes it once.
@Riverpod(keepAlive: true)
class DmNotificationTarget extends _$DmNotificationTarget {
  @override
  ({String threadId, String peerId})? build() => null;

  void open(String threadId, String peerId) {
    state = (threadId: threadId, peerId: peerId);
  }

  void clear() => state = null;
}

/// Turns DM notification taps into a pending target.
///
/// Owned by the app-level tap dispatcher.
class DmNotificationRouter {
  DmNotificationRouter(this._target, this._notifier);

  final DmNotificationTarget _target;
  final LocalChatNotifier _notifier;

  void handlePayload(String payload) {
    final (threadId, peerId) = _parseDmPayload(payload);
    if (threadId == null || peerId == null) return;
    debugPrint(
      '[DmNotificationRouter] tap → threadId=$threadId peerId=$peerId',
    );
    _target.open(threadId, peerId);
    unawaited(_notifier.clearDm(threadId));
  }

  (String?, String?) _parseDmPayload(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic> &&
          (decoded['kind'] == 'dm' || decoded['type'] == 'dm')) {
        final threadId = decoded['thread_id'];
        final peerId = decoded['peer_id'] ?? decoded['sender_id'];
        if (threadId is String &&
            threadId.isNotEmpty &&
            peerId is String &&
            peerId.isNotEmpty) {
          return (threadId, peerId);
        }
      }
    } on FormatException {
      // Invalid JSON
    }
    return (null, null);
  }
}
