# Direct Messaging Real-time Functionality Verification

## Overview
This document provides a comprehensive checklist for verifying the real-time functionality of the direct messaging feature.

## Architecture Summary

### Real-time Components
1. **Supabase Realtime Channels**: WebSocket-based pub/sub system
2. **Broadcast Events**: INSERT/UPDATE/DELETE notifications
3. **Local Echo**: Optimistic UI updates before server confirmation
4. **Stream-based Architecture**: Reactive data flow with Riverpod

### Key Files
- `supabase_dm_repository.dart`: Real-time message streaming and Supabase integration
- `direct_chat_screen.dart`: UI with message stream subscription
- `dm_providers.dart`: Riverpod providers for state management

---

## Manual Testing Checklist

### Setup Requirements
- [ ] Two test devices or emulators
- [ ] Two different user accounts
- [ ] Active internet connection
- [ ] Supabase project running

### 1. Basic Message Delivery
- [ ] **Test**: User A sends a text message
- [ ] **Expected**: User B receives the message within 1-2 seconds
- [ ] **Expected**: Message appears in correct order (bottom of chat)
- [ ] **Expected**: Timestamp is accurate
- [ ] **Expected**: Sender name and avatar are correct

### 2. Local Echo (Optimistic Updates)
- [ ] **Test**: User A sends a message
- [ ] **Expected**: Message appears immediately in User A's chat (before server confirmation)
- [ ] **Expected**: Message ID starts with "temp_"
- [ ] **Expected**: After 1-2 seconds, temp message is replaced with server message
- [ ] **Expected**: No duplicate messages appear

### 3. Message Types
- [ ] **Text messages**: Plain text delivers correctly
- [ ] **GIF messages**: GIF picker works, GIF displays in real-time for both users
- [ ] **Location sharing**: Location appears on both sides with correct coordinates
- [ ] **File attachments**: Files upload and appear for both users (test various types)

### 4. Reply Threading
- [ ] **Test**: User A sends message, User B replies to it
- [ ] **Expected**: Reply shows quote card with original message
- [ ] **Expected**: Original sender name appears in quote
- [ ] **Expected**: Reply delivers in real-time to both users

### 5. Message Editing
- [ ] **Test**: User A edits their own message
- [ ] **Expected**: User B sees the edited message in real-time
- [ ] **Expected**: "(edited)" indicator appears
- [ ] **Expected**: Original message is not duplicated

### 6. Message Deletion
- [ ] **Test**: User A deletes their message
- [ ] **Expected**: Message disappears for both User A and User B
- [ ] **Expected**: No "deleted message" placeholder appears
- [ ] **Expected**: Chat remains scrolled correctly

### 7. Rapid Message Sending
- [ ] **Test**: User A sends 10 messages rapidly (within 5 seconds)
- [ ] **Expected**: All messages deliver in correct order
- [ ] **Expected**: No messages are lost
- [ ] **Expected**: No duplicate messages appear
- [ ] **Expected**: Local echo works for all messages

### 8. Network Conditions

#### Slow Network
- [ ] **Test**: Throttle network to 3G speed, send message
- [ ] **Expected**: Local echo appears immediately
- [ ] **Expected**: Message eventually confirms (spinner or indicator)
- [ ] **Expected**: Error message if timeout occurs

#### Network Interruption
- [ ] **Test**: Send message, then disable WiFi/data
- [ ] **Expected**: Local echo appears
- [ ] **Test**: Re-enable network after 10 seconds
- [ ] **Expected**: Message sends successfully
- [ ] **Expected**: User B receives the message

#### Offline Send
- [ ] **Test**: Go completely offline, try to send message
- [ ] **Expected**: Error message appears
- [ ] **Expected**: Message text is preserved in input field
- [ ] **Expected**: No phantom/stuck messages

### 9. App State Transitions

#### Background/Foreground
- [ ] **Test**: User B in chat, User A sends message, User B backgrounds app
- [ ] **Expected**: User B receives notification
- [ ] **Test**: User B returns to app
- [ ] **Expected**: Messages load correctly, no duplicates

#### Screen Navigation
- [ ] **Test**: User A in chat, receives message, navigates away and back
- [ ] **Expected**: Messages persist correctly
- [ ] **Expected**: Scroll position reasonable
- [ ] **Expected**: Unread count updates correctly

### 10. Multiple Conversations
- [ ] **Test**: User A has conversations with User B and User C
- [ ] **Test**: User B sends message while User A is in chat with User C
- [ ] **Expected**: User A's thread list updates (unread badge)
- [ ] **Test**: User A switches to chat with User B
- [ ] **Expected**: New message is visible
- [ ] **Expected**: Correct thread loads

### 11. Edge Cases

#### Empty Thread
- [ ] **Test**: Start new DM thread with user (no prior messages)
- [ ] **Expected**: Empty state appears
- [ ] **Test**: Send first message
- [ ] **Expected**: Message appears correctly, empty state dismissed

#### Very Long Messages
- [ ] **Test**: Send message with 1000+ characters
- [ ] **Expected**: Message sends successfully
- [ ] **Expected**: Bubble wraps correctly
- [ ] **Expected**: Receives correctly on other device

#### Special Characters
- [ ] **Test**: Send messages with emojis, unicode, special symbols
- [ ] **Expected**: All characters render correctly on both sides

#### Simultaneous Sends
- [ ] **Test**: User A and User B send messages at exact same time
- [ ] **Expected**: Both messages deliver
- [ ] **Expected**: Messages appear in server timestamp order
- [ ] **Expected**: No race conditions or errors

### 12. Performance

#### Large History
- [ ] **Test**: Thread with 200+ messages
- [ ] **Expected**: Initial load completes within 3 seconds
- [ ] **Expected**: Scroll is smooth (60 fps)
- [ ] **Expected**: New messages still deliver in real-time

#### Memory Usage
- [ ] **Test**: Leave chat open for 30+ minutes with active messaging
- [ ] **Expected**: No memory leaks (monitor with DevTools)
- [ ] **Expected**: App remains responsive

### 13. Error Handling

#### Invalid Message
- [ ] **Test**: Try to send empty message
- [ ] **Expected**: Send button disabled or error shown

#### Server Error
- [ ] **Test**: Simulate server error (if possible)
- [ ] **Expected**: User-friendly error message
- [ ] **Expected**: Retry option available

#### Attachment Failure
- [ ] **Test**: Upload file larger than 15 MB
- [ ] **Expected**: Error message: "File is too large (max 15 MB)"
- [ ] **Test**: Upload while offline
- [ ] **Expected**: Clear error, file not stuck in "uploading" state

---

## Automated Test Execution

Run the automated test suite:

```bash
# Run all real-time tests
flutter test test/features/direct_messages/dm_realtime_test.dart

# Run with coverage
flutter test --coverage test/features/direct_messages/dm_realtime_test.dart

# View coverage report
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

---

## Real-time Metrics to Monitor

### Latency
- **Target**: < 1 second for message delivery
- **Acceptable**: < 3 seconds
- **Poor**: > 5 seconds

### Success Rate
- **Target**: 99.9% message delivery success
- **Monitor**: Failed sends, retries, timeouts

### Connection Stability
- **Monitor**: WebSocket reconnection frequency
- **Target**: < 1 reconnection per hour under normal conditions

---

## Debugging Real-time Issues

### Enable Debug Logging

Add to `supabase_dm_repository.dart`:

```dart
import 'dart:developer' as developer;

// All key events already log to 'pathfinders.dm'
// View in Dart DevTools or use:
developer.log('Custom debug message', name: 'pathfinders.dm');
```

### Check Supabase Dashboard
1. Go to Supabase project dashboard
2. Navigate to Database → Realtime
3. Monitor active channels
4. Check for errors in logs

### Common Issues

#### Messages not appearing in real-time
- Check WebSocket connection status
- Verify Realtime is enabled in Supabase project settings
- Check Row Level Security (RLS) policies on `direct_messages` table
- Verify channel subscription status

#### Duplicate messages
- Check `_dropConfirmed()` logic in repository
- Verify unique message IDs
- Check cursor-based fetching logic

#### Local echo not replaced
- Verify message INSERT triggers broadcast
- Check that server message ID doesn't start with "temp_"
- Verify `_pending` list cleanup logic

---

## Security Verification

### Authentication
- [ ] Cannot access DM threads for other users
- [ ] Cannot send messages as another user
- [ ] Cannot read messages in threads you're not part of

### Authorization (RLS Policies)
- [ ] Verify RLS enabled on `direct_messages` table
- [ ] Test that User A cannot directly query User C + D's messages
- [ ] Verify storage bucket policies prevent unauthorized file access

### Data Privacy
- [ ] Messages encrypted in transit (HTTPS/WSS)
- [ ] File attachments have expiration
- [ ] Deleted messages are truly deleted (not soft-deleted)

---

## Performance Benchmarks

Create a benchmark test:

```dart
void main() {
  test('Benchmark: Time to deliver 100 messages', () async {
    final stopwatch = Stopwatch()..start();
    
    for (var i = 0; i < 100; i++) {
      await repository.sendText(
        threadId: testThreadId,
        senderId: testUserId,
        text: 'Benchmark message $i',
      );
    }
    
    stopwatch.stop();
    print('Time to send 100 messages: ${stopwatch.elapsedMilliseconds}ms');
    
    // Target: < 10 seconds for 100 messages
    expect(stopwatch.elapsedMilliseconds, lessThan(10000));
  });
}
```

---

## Sign-off Checklist

Before considering real-time functionality verified:

- [ ] All manual tests pass on 2+ devices
- [ ] Automated test suite passes
- [ ] No console errors during normal operation
- [ ] Performance metrics meet targets
- [ ] Security verification complete
- [ ] Edge cases handled gracefully
- [ ] Error messages are user-friendly
- [ ] Documentation updated

---

## Notes

- Use Supabase Realtime Inspector to monitor WebSocket traffic
- Test on both iOS and Android if applicable
- Test on various network conditions (WiFi, 4G, 3G)
- Keep Supabase project logs open during testing
- Record any anomalies or unexpected behavior

---

## Contact

For issues with real-time functionality, check:
1. Supabase Realtime documentation: https://supabase.com/docs/guides/realtime
2. Flutter Supabase client: https://pub.dev/packages/supabase_flutter
3. Project-specific DM implementation: `lib/features/direct_messages/`
