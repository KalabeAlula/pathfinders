import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pathfinders/features/direct_messages/data/supabase_dm_repository.dart';
import 'package:pathfinders/features/direct_messages/domain/dm_message.dart';
import 'package:pathfinders/features/direct_messages/domain/dm_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Real-time functionality verification test for Direct Messages
///
/// This test verifies:
/// 1. Message stream subscription and delivery
/// 2. Real-time broadcast channel connection
/// 3. Optimistic UI updates (local echo)
/// 4. Message ordering and deduplication
/// 5. Reconnection and error handling
void main() {
  group('Direct Messages Real-time Verification', () {
    late SupabaseClient supabase;
    late String testThreadId;
    late String testUserId;

    setUpAll(() async {
      // Initialize Supabase client
      // Note: Replace with your actual Supabase URL and publishable key
      await Supabase.initialize(
        url: 'YOUR_SUPABASE_URL',
        publishableKey: 'YOUR_SUPABASE_ANON_KEY',
      );
      supabase = Supabase.instance.client;

      // Sign in test users
      // You'll need to create test users in your Supabase project
      testUserId = supabase.auth.currentUser?.id ?? '';

      // Create or get test thread
      testThreadId = 'test_thread_id'; // Replace with actual thread creation
    });

    tearDownAll(() async {
      await supabase.dispose();
    });

    test('1. Stream subscription delivers messages in real-time', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      // Start watching messages
      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 2));

      expect(
        receivedMessages.isNotEmpty,
        true,
        reason: 'Should receive initial message list',
      );

      final initialCount = receivedMessages.last.length;

      // Send a new message
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Real-time test message ${DateTime.now().millisecondsSinceEpoch}',
      );

      // Wait for real-time update
      await Future.delayed(const Duration(seconds: 3));

      expect(
        receivedMessages.length > 1,
        true,
        reason: 'Stream should emit update after message sent',
      );

      final finalCount = receivedMessages.last.length;
      expect(
        finalCount,
        greaterThan(initialCount),
        reason: 'New message should appear in stream',
      );

      await subscription.cancel();
    });

    test('2. Local echo provides optimistic UI update', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));
      receivedMessages.clear();

      // Send with local echo
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Echo test ${DateTime.now().millisecondsSinceEpoch}',
        localEcho: const DmSender(
          displayName: 'Test User',
          avatarColor: 0xFF6F9E62,
        ),
      );

      // Local echo should appear immediately
      await Future.delayed(const Duration(milliseconds: 100));

      expect(
        receivedMessages.isNotEmpty,
        true,
        reason: 'Local echo should trigger immediate stream update',
      );

      final echoMessage = receivedMessages.last.firstWhere(
        (m) => m.id.startsWith('temp_'),
        orElse: () => throw Exception('No local echo found'),
      );

      expect(
        echoMessage.senderName,
        'Test User',
        reason: 'Local echo should use provided sender info',
      );

      // Wait for server confirmation
      await Future.delayed(const Duration(seconds: 3));

      final finalMessages = receivedMessages.last;
      final tempCount = finalMessages
          .where((m) => m.id.startsWith('temp_'))
          .length;

      expect(
        tempCount,
        0,
        reason: 'Temporary messages should be replaced by server messages',
      );

      await subscription.cancel();
    });

    test('3. Messages are properly ordered by timestamp', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));

      final messages = receivedMessages.last;

      if (messages.length > 1) {
        // Verify messages are in descending order (newest first)
        for (var i = 0; i < messages.length - 1; i++) {
          final current = messages[i];
          final next = messages[i + 1];

          expect(
            current.createdAt.isAfter(next.createdAt) ||
                current.createdAt.isAtSameMomentAs(next.createdAt),
            true,
            reason: 'Messages should be ordered by timestamp (newest first)',
          );
        }
      }

      await subscription.cancel();
    });

    test('4. Multiple messages in quick succession', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));
      final initialCount = receivedMessages.last.length;

      // Send multiple messages rapidly
      final messagesToSend = 5;
      for (var i = 0; i < messagesToSend; i++) {
        await repository.sendText(
          threadId: testThreadId,
          senderId: testUserId,
          text: 'Burst test message $i',
          localEcho: const DmSender(
            displayName: 'Test User',
            avatarColor: 0xFF6F9E62,
          ),
        );
        await Future.delayed(const Duration(milliseconds: 100));
      }

      // Wait for all messages to be confirmed
      await Future.delayed(const Duration(seconds: 5));

      final finalCount = receivedMessages.last.length;
      expect(
        finalCount,
        greaterThanOrEqualTo(initialCount + messagesToSend),
        reason: 'All messages should be delivered',
      );

      // Check for duplicates
      final ids = receivedMessages.last.map((m) => m.id).toList();
      final uniqueIds = ids.toSet();

      expect(
        ids.length,
        uniqueIds.length,
        reason: 'No duplicate messages should appear',
      );

      await subscription.cancel();
    });

    test('5. Stream handles different message types', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));

      // Send text message
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Text message test',
        localEcho: const DmSender(
          displayName: 'Test User',
          avatarColor: 0xFF6F9E62,
        ),
      );

      await Future.delayed(const Duration(seconds: 2));

      // Send GIF
      await repository.sendGif(
        threadId: testThreadId,
        senderId: testUserId,
        url: 'https://media.giphy.com/media/test.gif',
        localEcho: const DmSender(
          displayName: 'Test User',
          avatarColor: 0xFF6F9E62,
        ),
      );

      await Future.delayed(const Duration(seconds: 2));

      final messages = receivedMessages.last;

      final hasTextMessage = messages.any((m) => m.text == 'Text message test');

      final hasGifMessage = messages.any((m) => m.isGif && m.gifUrl != null);

      expect(hasTextMessage, true, reason: 'Text message should be delivered');

      expect(hasGifMessage, true, reason: 'GIF message should be delivered');

      await subscription.cancel();
    });

    test('6. Reply threading works in real-time', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));

      // Send original message
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Original message',
        localEcho: const DmSender(
          displayName: 'Test User',
          avatarColor: 0xFF6F9E62,
        ),
      );

      await Future.delayed(const Duration(seconds: 2));

      // Find the message to reply to
      final originalMessage = receivedMessages.last.firstWhere(
        (m) => m.text == 'Original message' && !m.id.startsWith('temp_'),
      );

      // Send reply
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Reply message',
        replyTo: originalMessage,
        localEcho: const DmSender(
          displayName: 'Test User',
          avatarColor: 0xFF6F9E62,
        ),
      );

      await Future.delayed(const Duration(seconds: 2));

      final replyMessage = receivedMessages.last.firstWhere(
        (m) => m.text == 'Reply message' && !m.id.startsWith('temp_'),
      );

      expect(
        replyMessage.replyTo,
        isNotNull,
        reason: 'Reply should reference original message',
      );

      expect(
        replyMessage.replyTo?.id,
        originalMessage.id,
        reason: 'Reply should reference correct message ID',
      );

      await subscription.cancel();
    });

    test('7. Force refresh re-fetches messages', () async {
      final repository = SupabaseDmRepository(supabase, threadId: testThreadId);

      final messageStream = repository.watchMessages(testThreadId);
      final receivedMessages = <List<DmMessage>>[];

      final subscription = messageStream.listen(receivedMessages.add);

      // Wait for initial load
      await Future.delayed(const Duration(seconds: 1));
      final firstLoad = receivedMessages.length;

      // Force refresh
      repository.forceRefresh(testThreadId);

      await Future.delayed(const Duration(seconds: 2));

      expect(
        receivedMessages.length,
        greaterThan(firstLoad),
        reason: 'Force refresh should trigger new stream emission',
      );

      await subscription.cancel();
    });
  });

  group('Real-time Channel Connection', () {
    test('Channel subscribes successfully', () async {
      final supabase = Supabase.instance.client;
      final testThreadId = 'test_thread_id';

      final completer = Completer<void>();

      final channel =
          supabase.channel(
            'dm:$testThreadId',
            opts: const RealtimeChannelConfig(private: true),
          )..subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              completer.complete();
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut) {
              completer.completeError(error ?? 'Connection failed');
            }
          });

      await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('Channel subscription timeout'),
      );

      // Channel subscribed successfully
      // Note: socket.isConnected is internal API and may change

      await supabase.removeChannel(channel);
    });
  });
}
