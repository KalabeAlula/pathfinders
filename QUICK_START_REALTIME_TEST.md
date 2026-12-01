# Quick Start: Testing Real-time Direct Messages

## ⚡ 5-Minute Quick Test

### Setup
1. Open the app on **two devices** (or emulators) 
2. Sign in as **different users** on each device
3. Navigate to a direct message conversation between these two users

### Test
1. **Device A**: Send message "Hello from A"
2. **Device B**: Should see "Hello from A" appear within 1-2 seconds
3. **Device B**: Reply "Hello from B"  
4. **Device A**: Should see reply within 1-2 seconds
5. **Device A**: Send a GIF
6. **Device B**: Should see GIF appear in real-time

### Expected Results
✅ Messages appear on both devices within 1-2 seconds  
✅ Messages appear in correct order  
✅ No duplicate messages  
✅ Sender names and avatars are correct  
✅ Local echo appears instantly on sender's device  

---

## 🔍 Detailed Manual Test (30 minutes)

Follow the comprehensive checklist in:
📄 `test/features/direct_messages/REALTIME_VERIFICATION.md`

This includes 60+ test cases covering:
- Basic message delivery
- Local echo (optimistic updates)
- Different message types (text, GIF, files, location)
- Reply threading
- Message editing and deletion
- Network conditions
- Error handling
- Performance testing

---

## 🤖 Automated Testing

### Setup
1. Update test file with your Supabase credentials:
   ```dart
   // In test/features/direct_messages/dm_realtime_test.dart
   await Supabase.initialize(
     url: 'YOUR_SUPABASE_URL',  // Update this
     anonKey: 'YOUR_SUPABASE_ANON_KEY',  // Update this
   );
   ```

2. Create test users in Supabase Auth dashboard

### Run Tests
```bash
# Run all real-time tests
flutter test test/features/direct_messages/dm_realtime_test.dart

# Run with verbose output
flutter test test/features/direct_messages/dm_realtime_test.dart -v

# Run specific test
flutter test test/features/direct_messages/dm_realtime_test.dart --name "Stream subscription delivers messages"
```

---

## 🛠️ Debug Monitoring (In-App)

### Enable Real-time Monitor Overlay

1. Open `lib/features/direct_messages/presentation/direct_chat_screen.dart`

2. Import the monitor:
   ```dart
   import '../debug/realtime_monitor.dart';
   import 'package:flutter/foundation.dart';
   ```

3. Wrap the screen in a Stack (debug mode only):
   ```dart
   @override
   Widget build(BuildContext context) {
     final chatScreen = Scaffold(
       // ... your existing build code
     );
     
     // In debug mode, add monitoring overlay
     if (kDebugMode && _threadId != null) {
       return Stack(
         children: [
           chatScreen,
           RealtimeMonitorOverlay(threadId: _threadId!),
         ],
       );
     }
     
     return chatScreen;
   }
   ```

4. Run the app - you'll see a small green indicator in the top-right
5. Tap it to expand and see real-time events as they happen

### What You'll See
- 🟢 Green dot = Connected to real-time channel
- 🔴 Red dot = Disconnected
- Event list shows:
  - Channel subscription status
  - Broadcast events received
  - Message inserts
  - Timestamps

---

## 📊 Monitoring in Supabase Dashboard

1. Open your Supabase project: https://supabase.com/dashboard
2. Navigate to: **Database** → **Realtime**
3. You'll see:
   - Active channels (should show `dm:{threadId}` when users are chatting)
   - Connection count
   - Messages per second
   - Errors (if any)

---

## 🐛 Common Issues & Quick Fixes

### Issue: Messages don't appear in real-time

**Quick Check:**
1. Is the WebSocket connected? (green dot in monitor overlay)
2. Is Realtime enabled? (Supabase Dashboard → Database → Realtime → Toggle ON)
3. Check browser/app console for errors (filter: `pathfinders.dm`)

**Fix:**
```dart
// Add logging to see what's happening
developer.log('Watching messages for thread: $threadId', name: 'pathfinders.dm');
```

### Issue: Duplicate messages appear

**Quick Check:**
1. Look at message IDs - are some starting with "temp_"?
2. Check if the same ID appears twice

**Fix:**
- Usually resolves after 1-2 seconds as temp messages are replaced
- If persists, check `_dropConfirmed()` in `supabase_dm_repository.dart`

### Issue: "Local echo" not being replaced

**Quick Check:**
1. Wait 3-5 seconds
2. Check network connection
3. Look for errors in console

**Debug:**
```dart
// In RealtimeMonitor, check for broadcast INSERT events
// Should see: "[timestamp] broadcast: Broadcast received"
```

### Issue: Slow message delivery (> 5 seconds)

**Quick Check:**
1. Test network speed (is WiFi/mobile data working well?)
2. Check Supabase project region (should be close to your location)
3. Monitor CPU usage (is app lagging?)

**Fix:**
- Try on different network
- Check Supabase project health in dashboard
- Profile app performance with DevTools

---

## 📈 Performance Expectations

| Metric | ✅ Good | ⚠️ Acceptable | ❌ Poor |
|--------|---------|---------------|---------|
| Message delivery | < 1s | 1-3s | > 5s |
| Local echo | < 100ms | 100-300ms | > 500ms |
| Load 200 messages | < 2s | 2-5s | > 10s |
| Scroll FPS | 60 | 30-60 | < 30 |

---

## ✅ Sign-off Checklist

Before considering real-time verified:

- [ ] 5-minute quick test passes on 2 devices
- [ ] Messages deliver in < 3 seconds consistently
- [ ] No duplicate messages
- [ ] No console errors
- [ ] Local echo works (message appears instantly on sender device)
- [ ] Works with slow network (3G simulation)
- [ ] Multiple message types work (text, GIF, file, location)
- [ ] Edit/delete syncs in real-time
- [ ] Reply threading works

---

## 🎯 Next: Production Readiness

Once basic real-time is verified:

1. **Load Testing**: Test with 100+ messages in thread
2. **Stress Testing**: Send 20 messages rapidly
3. **Network Testing**: Airplane mode on/off, poor signal
4. **Multi-chat**: Open multiple DM threads, verify correct updates
5. **Background/Foreground**: Test app state transitions

---

## 📞 Need Help?

1. **Check logs**: Console filter `pathfinders.dm`
2. **Use monitor**: `RealtimeMonitorOverlay` shows live events
3. **Review code**: `lib/features/direct_messages/data/supabase_dm_repository.dart`
4. **Supabase docs**: https://supabase.com/docs/guides/realtime

---

## 📚 Documentation Reference

- **Full Testing Guide**: `test/features/direct_messages/REALTIME_VERIFICATION.md`
- **Implementation Summary**: `REALTIME_TESTING_SUMMARY.md`
- **Code**: `lib/features/direct_messages/`

---

✨ **You're ready to test!** Start with the 5-minute quick test above.
