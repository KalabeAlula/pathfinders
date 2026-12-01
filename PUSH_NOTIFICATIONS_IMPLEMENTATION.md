# Push Notifications & Tap Routing Implementation

## Overview
Implemented push notifications for direct messages (DM) with full FCM integration, tap routing, and notification grouping. This extends the existing chat notification system to handle 1-on-1 conversations.

## Changes Made

### 1. Database Trigger (`20261201000000_direct_messages_push_webhook.sql`)
- Created `notify_direct_message_push()` function to trigger webhook on direct message inserts
- Mirrors the existing `chat_messages_push` trigger pattern
- Posts to the same `notify-chat` Edge Function with `table: 'direct_messages'`

### 2. Edge Function Updates (`notify-chat/index.ts`)
- Added `DirectMessageRecord` type for DM payloads
- Updated `preview()` function to handle `kind: 'file'` with attachment names
- Branched main handler to support both `chat_messages` and `direct_messages` tables
- `handleDirectMessage()`: Fetches thread, determines recipient, sends FCM with `kind: "dm"`
- `handleChatMessage()`: Refactored existing logic into separate function
- FCM data payload for DMs: `{ kind: "dm", thread_id, peer_id, sender_name, body, title }`

### 3. Flutter Push Handler (`chat_push_handler.dart`)
- Updated `chatPushHandler()` to branch on `kind` field
- Added `_handleDirectMessage()` for DM-specific processing
- Added `_handleChatMessage()` for existing group chat logic
- Both create appropriate `ChatNotification` instances

### 4. Domain Models (`chat_notification.dart`)
- Added optional `threadId` and `peerId` fields to `ChatNotification`
- Added `fromDirectMessagePush()` factory constructor
- Added DM-specific grouping helpers: `groupKeyForDm()` and `summaryIdForDm()`
- Added payload parsing helpers: `dmThreadFromPayload()` and `dmPeerFromPayload()`
- Updated existing factories to maintain compatibility

### 5. Local Notification Rendering (`local_chat_notifier.dart`)
- Updated `show()` to accept nullable `circleName` parameter
- Added `_showDm()` method for DM-specific notification rendering
- DM notifications group by thread_id (not circle_id)
- Summary notification shows sender name as title (not circle name)
- Inbox style shows message bodies without "sender: " prefix for DMs

### 6. Chat Notifier Interface (`chat_notifier.dart`)
- Changed `circleName` parameter from required to nullable in `show()` method
- Maintains backward compatibility with existing group chat code

### 7. Notification Plugin (`notification_plugin.dart`)
- Updated `listenToFcmTaps()` to handle both `kind: "chat"` and `kind: "dm"` payloads
- Updated `takeLaunchPayload()` to check FCM `getInitialMessage()` for cold starts
- Properly constructs JSON payloads for both chat and DM types
- Fixed code style: wrapped single-line if statements in blocks

### 8. DM Notification Providers (`dm_notification_providers.dart`)
- New feature folder: `features/direct_messages/application/`
- `DmNotificationTarget`: Riverpod provider holding pending DM tap target
- `DmNotificationRouter`: Parses DM payloads and routes to DirectChatScreen
- Clears DM notifications when thread is opened
- Mirrors `ChatNotificationRouter` pattern for consistency

### 9. Notification Tap Dispatcher (`notification_taps.dart`)
- Integrated `DmNotificationRouter` into the app-level dispatcher
- Shares `LocalChatNotifier` instance between chat and DM routers
- Routes both cold-start and foreground notification taps

## Notification Flow

### Group Chat (existing)
1. User sends message → `chat_messages` insert
2. Database trigger → `notify_chat_push()` → Edge Function
3. Edge Function posts FCM with `kind: "chat"`, `circle_id`, `message_id`
4. `chatPushHandler()` → `_handleChatMessage()` → `LocalChatNotifier.show()`
5. Notification grouped by circle_id, titled "Sender • CircleName"
6. Tap → `ChatNotificationRouter` → opens circle in ChatTab

### Direct Messages (new)
1. User sends DM → `direct_messages` insert
2. Database trigger → `notify_direct_message_push()` → Edge Function
3. Edge Function:
   - Fetches `direct_threads` row
   - Determines recipient (user_a === sender ? user_b : user_a)
   - Posts FCM with `kind: "dm"`, `thread_id`, `peer_id`
4. `chatPushHandler()` → `_handleDirectMessage()` → `LocalChatNotifier.show()`
5. Notification grouped by thread_id, titled "SenderName"
6. Tap → `DmNotificationRouter` → opens DirectChatScreen with peer

## Payload Structure

### Chat (Group)
```json
{
  "kind": "chat",
  "circle_id": "uuid",
  "circle_name": "Circle Name",
  "message_id": "uuid",
  "sender_name": "John Doe",
  "body": "Message text or preview",
  "title": "John Doe • Circle Name"
}
```

### Direct Message
```json
{
  "kind": "dm",
  "thread_id": "uuid",
  "peer_id": "uuid",
  "sender_name": "Jane Smith",
  "body": "Message text or 📎 filename.pdf",
  "title": "Jane Smith"
}
```

## Testing Checklist

- [ ] Database: Verify `direct_messages_push` trigger fires on insert
- [ ] Edge Function: Test DM branch with mock `direct_threads` row
- [ ] FCM Delivery: Verify push arrives with correct `kind: "dm"` payload
- [ ] Background: Tap DM notification while app backgrounded → opens thread
- [ ] Cold Start: Tap DM notification while app killed → opens thread after auth
- [ ] Foreground: DM arrives while app open → shows grouped notification
- [ ] Grouping: Multiple DMs from same person stack in notification shade
- [ ] Clear: Opening DirectChatScreen clears all notifications for that thread
- [ ] File Attachments: Verify "📎 Sent a file" or "📎 filename.pdf" preview
- [ ] iOS: Test thread grouping and banner presentation

## Next Steps (Part 1 Continuation)

1. Build UI:
   - `CircleTab._MemberRow`: Add inline Message button with unread badge
   - `MemberDetailSheet`: Add Message button in action section
   - `DirectChatScreen`: Create screen with shared chat widgets
2. Unread Tracking:
   - Implement `mark_direct_thread_read()` RPC
   - Add `dmUnreadCountsProvider` for per-peer counts
   - Update unread badge on Member row
3. Routing Integration:
   - Connect `dmNotificationTargetProvider` to navigation
   - Handle push to DirectChatScreen from CircleTab and MemberDetailSheet

## Notes
- All changes maintain backward compatibility with existing group chat
- Shared `LocalChatNotifier` reduces code duplication
- DM notifications use same channel as group chat (unified settings)
- File attachments show name in preview (Edge Function includes `attachment_name`)
