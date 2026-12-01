# UI Layout Implementation (_MemberRow, MemberDetailSheet, DirectChatScreen)

## Overview
Implemented the UI changes for direct messaging: added Message buttons to CircleTab member rows and MemberDetailSheet, and created the DirectChatScreen with peer avatar/status display.

## Changes Made

### 1. CircleTab `_MemberRow` Update (`circle_tab.dart`)

#### Before
- Battery badge displayed as separate icon in trailing Column
- Status info (battery %) shown below avatar in vertical layout
- Warmth pill below battery badge

#### After
- **Inline Battery Display**: Moved battery % and charging icon into subtitle row
  - Displays as "75% ⚡" next to status text
  - Separated by · (middle dot)
  - Text-based, no separate icon widget
  
- **Message Button**: Added compact message icon button for non-current users
  - Icon: `Icons.forum_rounded` (matches `ChatBadgeButton`)
  - Size: 18px with 6px padding in circular hitbox
  - Unread badge: Red circular badge (top-right corner)
  - Format: "9+" for counts > 9
  - Positioned between battery info and warmth pill
  - Navigates to `DirectChatScreen` on tap

- **Layout**: Row layout in trailing area
  - Battery % + charging indicator (flexible)
  - Message button (if !isCurrentUser)
  - Warmth pill (if present)
  - All separated by 6px spacing

#### Code Structure
```dart
Expanded(
  child: Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      Flexible(
        child: Row( // Battery % inline
          mainAxisSize: MainAxisSize.min,
          children: [text, charging icon],
        ),
      ),
      if (!isCurrentUser) _MessageButton(member, unreadCount),
      if (warmthEmoji != null) _WarmthPill(...),
    ],
  ),
)
```

#### New Widget: `_MessageButton`
- **Type**: `ConsumerWidget` (needs WidgetRef for navigation)
- **Props**:
  - `member: CircleMember` - Full member object for navigation
  - `unreadCount: int` - Badge count (TODO: wire up unread provider)
- **Styling**: Matches `ChatBadgeButton` design
  - Transparent background, circular ink ripple
  - 18px icon, 8px font for badge
  - Red badge with 1.3px white border
- **Navigation**: Pushes `DirectChatScreen` with `peerId` and `peerMember`

### 2. MemberDetailSheet Update (`member_detail_sheet.dart`)

#### Before
- Single wide warmth button: "Send [Name] a [warmth]"
- Filled tonal button with emoji icon

#### After
- **Two-Button Row**:
  1. **Message Button** (left):
     - `FilledButton.tonalIcon`
     - Icon: `Icons.forum_rounded` (20px)
     - Label: "Message"
     - 52px min height
     - Pops sheet, then pushes `DirectChatScreen`
  
  2. **Warmth Button** (right):
     - Shortened label: just the warmth emoji + label (e.g. "💛 Hug")
     - Same styling as before
     - 52px min height

- **Layout**: Row with 12px gap between buttons
  - Each button: `Expanded` (equal width)
  - Both buttons have same height for visual balance

#### Navigation Flow
```dart
Message button onPressed:
  1. Navigator.pop() (close sheet)
  2. Navigator.push(DirectChatScreen)
```

### 3. DirectChatScreen (`direct_chat_screen.dart`)

#### AppBar
- **Leading**: Back arrow (40px width)
- **Title**: Row with peer avatar + name/status
  - `MemberAvatar` (36px, no animation)
    - Shows online/paused/approximate badges
    - Live status indicator
  - 12px spacing
  - Column:
    - Peer's first name (titleMedium, weight 600)
    - Live status text (bodySmall, 11px)
      - e.g. "Online · 2m ago" or "Offline · 1h ago"
      - Uses `describeMemberStatus(member, now)`
- **Actions**: More menu (3-dot icon)
  - Placeholder for future DM thread options

#### Body
- **Layout**: Column with Expanded center + Composer
  
- **Empty State** (placeholder until messages load):
  - Centered column with:
    - Large peer avatar (72px)
    - Peer's display name (headlineSmall)
    - Explanation text: "Your direct messages with [Name] will appear here."
  - Styled with onSurfaceVariant color
  
- **Composer**: `_PlaceholderComposer`
  - Disabled TextField with hint "Message (coming soon)"
  - Filled background (surfaceContainerHighest)
  - Pill-shaped border (AppRadius.pill)
  - Send button (disabled)
  - TODO: Extract real `_Composer` from `chat_tab.dart`

#### Styling
- Surface background (matches chat screens)
- Top border on composer (outlineVariant, 0.5px)
- SafeArea on composer (top: false)
- Responsive layout with proper padding

#### Props
```dart
const DirectChatScreen({
  required String peerId,
  required CircleMember? peerMember,
})
```
- `peerId`: UUID of the other user
- `peerMember`: Full member object (can be null while loading)

### 4. Files Changed

```
lib/features/circle/presentation/
  circle_tab.dart
    - Refactored _MemberRow trailing layout
    - Added _MessageButton widget
    - Added DirectChatScreen import

  widgets/member_detail_sheet.dart
    - Split action button into Message + Warmth row
    - Added DirectChatScreen navigation
    - Added DirectChatScreen import

lib/features/direct_messages/presentation/
  direct_chat_screen.dart (NEW)
    - Full screen scaffold
    - AppBar with peer avatar/status
    - Empty state placeholder
    - Composer placeholder
```

## Visual Design

### Member Row (CircleTab)
```
┌──────────────────────────────────────────────────┐
│ [Avatar] John Doe                   75% ⚡ 💬 💛 │
│          Online · 2m ago                         │
└──────────────────────────────────────────────────┘
```

### Member Detail Sheet Actions
```
┌──────────────────────────────┐
│ ┌──────────┬──────────────┐  │
│ │ 💬 Message │ 💛 Hug      │  │
│ └──────────┴──────────────┘  │
└──────────────────────────────┘
```

### DirectChatScreen
```
┌──────────────────────────────────────┐
│ ← [Avatar] Jane Smith              ⋮ │
│         Online · Just now            │
├──────────────────────────────────────┤
│                                      │
│            [Avatar 72px]             │
│            Jane Smith                │
│   Your direct messages with Jane    │
│       will appear here.              │
│                                      │
├──────────────────────────────────────┤
│ [Message (coming soon)         ] 📤  │
└──────────────────────────────────────┘
```

## TODO / Next Steps

### High Priority
1. **Unread Tracking**:
   - Create `dmUnreadCountsProvider` (per-peer counts)
   - Wire up `unreadCount` in `_MemberRow` and `_MessageButton`
   - Update unread when viewing thread

2. **Data Layer**:
   - Create `DirectThreadRepository` (fetch/create threads)
   - Create `DirectMessageRepository` (send/receive messages)
   - Add Riverpod providers for thread/message streams
   - Implement `mark_direct_thread_read()` RPC

3. **Composer Integration**:
   - Extract `_Composer` from `chat_tab.dart` to shared location
   - Support text, location, GIF, and file attachments
   - Share swipe-to-reply, quote jump, and bubble widgets
   - Add typing indicators (optional)

4. **DirectChatScreen Polish**:
   - Replace `_PlaceholderComposer` with real composer
   - Add message list (ListView.builder with real data)
   - Add pull-to-load-more
   - Handle keyboard appearance (auto-scroll to bottom)
   - Add message send/receive animations

### Medium Priority
5. **Thread Options Menu**:
   - Mute notifications
   - Clear history
   - Block user (if needed)
   - View shared media

6. **Notification Routing**:
   - Connect `dmNotificationTargetProvider` to navigation
   - Handle cold start + background taps
   - Clear notifications when thread opens

7. **Polish**:
   - Add hero animation from member avatar to chat screen
   - Improve empty state with illustration
   - Add "Start conversation" prompt if no messages yet
   - Show "Typing..." indicator when peer is composing

### Low Priority
8. **Advanced Features**:
   - Read receipts (optional)
   - Message reactions (optional)
   - Voice messages (if planned)
   - Search in DM thread

## Testing Checklist

- [ ] Message button appears on all member rows except current user
- [ ] Message button navigates to DirectChatScreen with correct peer
- [ ] MemberDetailSheet shows Message + Warmth buttons side-by-side
- [ ] DirectChatScreen AppBar displays peer name and live status
- [ ] Back button returns to previous screen
- [ ] Empty state displays correctly with peer avatar
- [ ] Composer appears at bottom (disabled placeholder)
- [ ] Layout respects safe area on notched devices
- [ ] Dark mode colors render correctly
- [ ] Accessibility labels present on all buttons

## Notes

- **BatteryBadge Removed**: Switched to inline text display for cleaner layout
- **ConsumerWidget**: `_MessageButton` needs WidgetRef for navigation context
- **Shared Widgets**: DirectChatScreen designed to reuse chat bubble widgets
- **Empty State**: Placeholder until real message list implemented
- **Navigation**: Standard MaterialPageRoute (can be upgraded to named routes later)
- **Unread Count**: Currently hardcoded to 0, needs provider hookup

## Breaking Changes

None. All changes are additive:
- Existing warmth functionality preserved
- Battery display format changed but data unchanged
- New routes don't affect existing navigation
