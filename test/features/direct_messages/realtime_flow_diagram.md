# Real-time Direct Messaging Flow Diagram

## High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        Flutter App Layer                         │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌────────────────────────────────────────────────────────┐    │
│  │         DirectChatScreen (Presentation)                 │    │
│  │  - Displays messages                                    │    │
│  │  - Handles user input                                   │    │
│  │  - Shows local echo                                     │    │
│  └────────────────────────────────────────────────────────┘    │
│                            │                                     │
│                            │ watches                             │
│                            ▼                                     │
│  ┌────────────────────────────────────────────────────────┐    │
│  │         dmMessagesProvider (Riverpod)                   │    │
│  │  - Stream<List<DmMessage>>                              │    │
│  │  - Auto-subscribes/unsubscribes                         │    │
│  └────────────────────────────────────────────────────────┘    │
│                            │                                     │
│                            │ calls                               │
│                            ▼                                     │
│  ┌────────────────────────────────────────────────────────┐    │
│  │      SupabaseDmRepository (Data Layer)                  │    │
│  │  - watchMessages(threadId)                              │    │
│  │  - sendText(), sendGif(), etc.                          │    │
│  │  - Local echo management                                │    │
│  │  - Cursor-based fetching                                │    │
│  └────────────────────────────────────────────────────────┘    │
│                            │                                     │
└────────────────────────────┼─────────────────────────────────────┘
                             │
                             │ WebSocket (WSS)
                             │
┌────────────────────────────▼─────────────────────────────────────┐
│                      Supabase Backend                             │
├───────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌────────────────────────────────────────────────────────┐    │
│  │         Realtime Server                                 │    │
│  │  - WebSocket channels                                   │    │
│  │  - Broadcast events                                     │    │
│  │  - Channel: "dm:{threadId}"                             │    │
│  └────────────────────────────────────────────────────────┘    │
│                            │                                     │
│                            │                                     │
│  ┌────────────────────────────────────────────────────────┐    │
│  │         PostgreSQL Database                             │    │
│  │  - direct_messages table                                │    │
│  │  - Row Level Security (RLS)                             │    │
│  │  - Triggers for broadcasts                              │    │
│  └────────────────────────────────────────────────────────┘    │
│                                                                   │
└───────────────────────────────────────────────────────────────────┘
```

---

## Message Sending Flow (Detailed)

```
User A                 Repository              Supabase                User B
  │                        │                       │                      │
  │ 1. Types "Hello"       │                       │                      │
  │ 2. Taps Send           │                       │                      │
  ├───────────────────────>│                       │                      │
  │                        │                       │                      │
  │ 3. Local Echo          │                       │                      │
  │    (shows immediately) │                       │                      │
  │<───────────────────────┤                       │                      │
  │                        │                       │                      │
  │                        │ 4. INSERT query       │                      │
  │                        ├──────────────────────>│                      │
  │                        │   (send message)      │                      │
  │                        │                       │                      │
  │                        │ 5. Database writes    │                      │
  │                        │                       │ 6. Trigger fires     │
  │                        │                       │                      │
  │                        │                       │ 7. Broadcast event   │
  │                        │                       ├─────────────────────>│
  │                        │<──────────────────────┤  (INSERT notification)
  │                        │   (confirmation)      │                      │
  │                        │                       │                      │
  │ 8. Replace local echo  │                       │  8. Receive message  │
  │    with server msg     │                       │                      │
  │<───────────────────────┤                       │<─────────────────────┤
  │                        │                       │                      │
  │   ✅ "Hello"           │                       │     ✅ "Hello"       │
  │   (confirmed)          │                       │     (from User A)    │
  │                        │                       │                      │
```

**Timing:**
- Steps 1-3 (Local echo): < 100ms
- Steps 4-7 (Network + DB): 200-1000ms  
- Step 8 (UI update): < 50ms
- **Total perceived latency for sender**: ~100ms (local echo)
- **Total latency for receiver**: ~300-1200ms

---

## Stream Subscription Flow

```
┌─────────────────────────────────────────────────────────────────┐
│  User opens DirectChatScreen                                     │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  Riverpod: dmMessagesProvider(threadId)                          │
│  - Creates stream if first subscriber                            │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  Repository.watchMessages(threadId)                              │
│  - Create StreamController                                       │
│  - Set up Supabase channel subscription                          │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  Supabase.channel("dm:$threadId")                                │
│  - WebSocket connection                                          │
│  - Subscribe to broadcast events                                 │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
         ┌─────────────────────────┐
         │   Subscription Status   │
         └─────────────────────────┘
                       │
         ┌─────────────┴──────────────┐
         │                             │
         ▼                             ▼
   ✅ SUBSCRIBED               ❌ CHANNEL_ERROR
         │                             │
         │                             └──> Retry logic
         │
         ▼
┌─────────────────────────────────────────────────────────────────┐
│  Initial fetch: Load last 200 messages                           │
│  - Query: SELECT * FROM direct_messages                          │
│           WHERE thread_id = $threadId                            │
│           ORDER BY created_at DESC LIMIT 200                     │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  StreamController emits: List<DmMessage>                         │
│  - Screen receives and displays messages                         │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       │ Now listening...
                       │
                       ▼
         ┌────────────────────────────┐
         │  Real-time Event Received  │
         │  (broadcast INSERT/UPDATE) │
         └────────────┬───────────────┘
                      │
                      ▼
         ┌────────────────────────────┐
         │  Debounce 250ms            │
         │  (batch multiple events)   │
         └────────────┬───────────────┘
                      │
                      ▼
┌─────────────────────────────────────────────────────────────────┐
│  Incremental fetch since cursor                                  │
│  - Query: SELECT * FROM direct_messages                          │
│           WHERE thread_id = $threadId                            │
│             AND created_at >= $cursor - 5s                       │
│           ORDER BY created_at DESC LIMIT 100                     │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  Merge with existing messages                                    │
│  - Deduplicate by ID                                             │
│  - Remove confirmed local echo messages                          │
│  - Sort by created_at                                            │
└──────────────────────┬──────────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────────┐
│  StreamController emits updated: List<DmMessage>                 │
│  - Screen rebuilds with new messages                             │
└──────────────────────────────────────────────────────────────────┘
```

---

## Local Echo Mechanism

```
User sends message
        │
        ▼
┌────────────────────────────────────┐
│  Generate temp ID: "temp_12345"    │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Create DmMessage with temp ID     │
│  - id: "temp_12345"                │
│  - senderId: currentUserId         │
│  - text: "Hello"                   │
│  - createdAt: DateTime.now()       │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Add to _pending list              │
│  _pending.add(echo)                │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Trigger stream update             │
│  _wake.add(null)                   │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  UI shows: [...messages, ...pending]│
│  User sees message immediately ✅   │
└────────────────┬───────────────────┘
                 │
                 │ Meanwhile...
                 │
┌────────────────▼───────────────────┐
│  Send to Supabase                  │
│  INSERT INTO direct_messages...    │
└────────────────┬───────────────────┘
                 │
                 │ 500ms - 2s later
                 │
                 ▼
┌────────────────────────────────────┐
│  Server returns real message       │
│  - id: "uuid-abc-123"              │
│  - Same text, sender, etc.         │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Broadcast event received          │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Fetch includes new server message │
│  messages = [...existing,          │
│              serverMessage]         │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  _dropConfirmed() removes temp     │
│  _pending.removeWhere(              │
│    id in serverMessageIds          │
│  )                                 │
└────────────────┬───────────────────┘
                 │
                 ▼
┌────────────────────────────────────┐
│  Emit updated list                 │
│  out.add([...messages, ..._pending])│
│  (temp message gone, real one shown)│
└────────────────────────────────────┘
```

---

## Error Handling Flow

```
                    ┌─────────────────┐
                    │  User sends msg │
                    └────────┬────────┘
                             │
                             ▼
                    ┌──────────────────┐
                    │ Repository.sendText│
                    └────────┬───────────┘
                             │
              ┌──────────────┴──────────────┐
              │                             │
              ▼                             ▼
     ┌────────────────┐          ┌──────────────────┐
     │ Local echo OK  │          │  Network failure │
     └────────┬───────┘          └────────┬─────────┘
              │                           │
              │                           ▼
              │                  ┌────────────────────┐
              │                  │ catch DmFailure    │
              │                  └────────┬───────────┘
              │                           │
              │                           ▼
              │                  ┌────────────────────┐
              │                  │ Show error message │
              │                  │ Preserve text      │
              │                  │ Remove local echo  │
              │                  └────────────────────┘
              │
              ▼
     ┌────────────────┐
     │ INSERT to DB   │
     └────────┬───────┘
              │
      ┌───────┴────────┐
      │                │
      ▼                ▼
 ✅ Success      ❌ Failure
      │                │
      │                └──> catch PostgrestException
      │                     - Show error
      │                     - Log to console
      │                     - Retry option
      │
      ▼
 Broadcast event
      │
      └──> Real-time delivery
```

---

## Network Resilience

```
┌──────────────────────────────────────────────────────────────┐
│  Scenario: User loses connection while chatting              │
└────────────────────────┬─────────────────────────────────────┘
                         │
                         ▼
              ┌──────────────────┐
              │ WebSocket closes │
              └────────┬─────────┘
                       │
                       ▼
              ┌────────────────────┐
              │ Supabase client    │
              │ detects disconnect │
              └────────┬───────────┘
                       │
                       ▼
              ┌────────────────────┐
              │ Auto-reconnect     │
              │ (exponential       │
              │  backoff)          │
              └────────┬───────────┘
                       │
          ┌────────────┴────────────┐
          │                         │
          ▼                         ▼
  ┌───────────────┐         ┌──────────────┐
  │ Connection    │         │ Connection   │
  │ restored      │         │ failed       │
  └───────┬───────┘         └──────┬───────┘
          │                        │
          ▼                        ▼
  ┌───────────────┐         ┌──────────────┐
  │ forceRefresh()│         │ User manually│
  │ Re-fetch msgs │         │ retries      │
  └───────┬───────┘         └──────────────┘
          │
          ▼
  ┌───────────────┐
  │ Stream emits  │
  │ updated data  │
  └───────────────┘
```

---

## Performance Optimization

### Message Deduplication

```
Incoming messages:
[msg1, msg2, msg3, temp_123, msg4]
         │
         ▼
Fetch new from server:
[msg3, msg4, msg5]  (msg3, msg4 overlap)
         │
         ▼
Merge & deduplicate:
combined = [...current, ...fetched]
unique = Map<id, message>
         │
         ▼
Result:
[msg1, msg2, msg3, temp_123, msg4, msg5]
         │
         ▼
Drop confirmed:
pendingIds = {temp_123}
serverIds = {msg1, msg2, msg3, msg4, msg5}
if temp_123 in serverIds: remove from pending
         │
         ▼
Final:
[msg1, msg2, msg3, msg4, msg5]
(sorted by created_at DESC)
```

### Cursor-based Fetching

```
Initial load:
  │
  ├─> Fetch 200 messages
  │   ORDER BY created_at DESC LIMIT 200
  │
  └─> Set cursor = max(created_at)
      cursor = "2024-01-15T10:30:00Z"

New messages arrive:
  │
  ├─> Fetch since cursor - 5s overlap
  │   WHERE created_at >= "2024-01-15T10:29:55Z"
  │   ORDER BY created_at DESC LIMIT 100
  │
  └─> Update cursor = max(created_at)
      cursor = "2024-01-15T10:35:00Z"

Benefits:
- Only fetch new/recent messages
- 5s overlap handles clock skew
- Reduces data transfer
- Faster queries (indexed on created_at)
```

---

## Testing Strategy Diagram

```
┌──────────────────────────────────────────────────────────────┐
│                     Testing Pyramid                           │
└──────────────────────────────────────────────────────────────┘

                        ┌─────────┐
                        │ Manual  │  ◄── 5-min smoke test
                        │ Testing │      Full checklist (60+ cases)
                        └────┬────┘
                             │
                    ┌────────┴────────┐
                    │  Integration    │  ◄── dm_realtime_test.dart
                    │  Tests          │      7 automated scenarios
                    └────────┬────────┘
                             │
              ┌──────────────┴──────────────┐
              │        Unit Tests            │  ◄── Message parsing
              │   (Repository, Domain)       │      Local echo logic
              └──────────────────────────────┘      Deduplication

Monitoring:
  │
  ├─> Development: RealtimeMonitorOverlay (in-app)
  ├─> Development: Console logs (pathfinders.dm)
  └─> Production: Supabase Dashboard + Analytics
```

---

## Success Criteria

```
┌────────────────────────────────────────────────────────────┐
│  ✅ Real-time Functionality Verified                        │
├────────────────────────────────────────────────────────────┤
│                                                            │
│  □ Messages deliver in < 2 seconds (2 devices)            │
│  □ Local echo works (< 100ms perceived latency)           │
│  □ No duplicate messages                                   │
│  □ Correct message ordering                                │
│  □ All message types work (text, GIF, file, location)     │
│  □ Reply threading syncs in real-time                      │
│  □ Edit/delete syncs in real-time                          │
│  □ Works on slow network (3G simulation)                   │
│  □ Handles network interruption gracefully                 │
│  □ No console errors during normal operation               │
│  □ Memory stable over 30+ minutes                          │
│  □ Automated tests pass                                    │
│                                                            │
└────────────────────────────────────────────────────────────┘
```
