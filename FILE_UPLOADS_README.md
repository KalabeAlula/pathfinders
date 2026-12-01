# File Uploads Feature - README

Complete implementation of file attachments for Pathfinders chat with automatic 5-day expiration.

---

## Quick Start

### For Users
1. Open any circle chat
2. Tap the 📎 attach button
3. Select a file (up to 15 MB)
4. File appears in chat
5. Recipients can download and open files
6. Files expire after 5 days

### For Developers

**Deploy All Phases**:
```powershell
cd "d:\Project\Flutter\pathfinders"

# Phase 1 & 2 already deployed and tested
# Deploy Phase 3:
supabase functions deploy cleanup-expired-attachments
supabase db push
```

**Quick Test**:
```sql
-- Verify deployment
SELECT jobname, active FROM cron.job WHERE jobname = 'cleanup-expired-attachments';
```

---

## Documentation Map

### Implementation Guides
- **📋 PART_2_FILE_UPLOADS_PLAN.md** - Original detailed implementation plan
- **📊 FILE_UPLOADS_COMPLETE_SUMMARY.md** - Complete feature overview

### Phase 1 (Database Infrastructure)
- **✅ PHASE_1_COMPLETE.md** - Reference guide
- **🔍 PHASE_1_VERIFICATION_RESULTS.md** - MCP verification results  
- **🧪 PHASE_1_TESTING_GUIDE.md** - Manual testing procedures

### Phase 2 (Flutter Client)
- **📱 PHASE_2_IMPLEMENTATION_SUMMARY.md** - Implementation details
- **Status**: ✅ Deployed and tested on device

### Phase 3 (Automatic Cleanup)
- **🤖 PHASE_3_IMPLEMENTATION_SUMMARY.md** - Implementation details
- **🧪 PHASE_3_TESTING_GUIDE.md** - Testing procedures
- **🚀 DEPLOY_PHASE_3.md** - Quick deployment guide
- **Status**: ⏳ Ready to deploy

---

## Feature Specifications

### File Types (21 Supported)
- **Documents**: PDF, Word, Excel, PowerPoint
- **Images**: JPEG, PNG, WebP, HEIC/HEIF  
- **Videos**: MP4, QuickTime
- **Audio**: MP3, M4A, OGG
- **Other**: Text, CSV, ZIP

### Limits
- **Max Size**: 15 MB per file
- **Retention**: 5 days from upload
- **Storage**: Private (circle members only)

### Security
- ✅ Row-level security (RLS)
- ✅ Path validation
- ✅ MIME type whitelist
- ✅ Circle membership required

---

## Architecture

```
┌─────────────┐
│ Flutter App │
└──────┬──────┘
       │ Upload File
       ↓
┌──────────────────────┐
│ Supabase Storage     │ ← RLS: Check membership
│ chat-attachments     │   Path: group/{circle}/{user}/{uuid}_{name}
└──────┬───────────────┘
       │ Insert metadata
       ↓
┌──────────────────────┐
│ Database             │ ← attachment_expires_at = now() + 5 days
│ chat_messages        │   attachment_expired = false
└──────┬───────────────┘
       │ Daily 3 AM UTC
       ↓
┌──────────────────────┐
│ Edge Function        │ ← Finds expired files
│ cleanup-expired      │   Deletes from storage
│ -attachments         │   Marks DB rows
└──────────────────────┘
```

---

## Code Locations

### Flutter (Phase 2)
```
lib/features/chat/
├── data/
│   ├── attachment_service.dart          [NEW]
│   └── supabase_chat_repository.dart    [UPDATED]
├── domain/
│   ├── chat_message.dart                [UPDATED]
│   ├── chat_repository.dart             [UPDATED]
│   └── chat_notification.dart           [UPDATED]
└── presentation/
    ├── chat_tab.dart                    [UPDATED]
    └── widgets/
        ├── attachment_bubble.dart       [NEW]
        └── chat_composer.dart           [UPDATED]
```

### Supabase (Phases 1 & 3)
```
supabase/
├── migrations/
│   ├── 20261127120000_direct_messages_and_attachments.sql     [Phase 1]
│   ├── 20261201000001_add_odf_mime_types.sql                 [Optional]
│   └── 20261201000003_schedule_attachment_cleanup.sql        [Phase 3]
└── functions/
    └── cleanup-expired-attachments/
        └── index.ts                                          [Phase 3]
```

---

## Deployment Status

| Phase | Component | Status | Deployed |
|-------|-----------|--------|----------|
| **Phase 1** | Database schema | ✅ Complete | ✅ Yes |
| **Phase 1** | Storage bucket | ✅ Complete | ✅ Yes |
| **Phase 1** | RLS policies | ✅ Complete | ✅ Yes |
| **Phase 2** | Flutter client | ✅ Complete | ✅ Yes |
| **Phase 2** | UI components | ✅ Complete | ✅ Yes |
| **Phase 2** | Repository | ✅ Complete | ✅ Yes |
| **Phase 3** | Edge function | ✅ Complete | ⏳ Ready |
| **Phase 3** | Cron schedule | ✅ Complete | ⏳ Ready |

**Overall**: ✅ 90% Complete (Phase 3 pending deployment)

---

## Testing Checklist

### Manual Testing
- [x] Upload small file (<1 MB)
- [x] Upload large file (14 MB)
- [x] Download and open file
- [x] Reply to file message
- [x] File picker on Android
- [x] Native viewer integration
- [ ] Cleanup job runs successfully (pending Phase 3)
- [ ] Expired file shows placeholder (pending Phase 3)

### Automated Testing
- [ ] Unit tests for AttachmentService
- [ ] Widget tests for AttachmentBubble
- [ ] Integration tests for upload flow
- [ ] Mock tests for edge function

---

## Monitoring

### Key Queries

**Storage Usage**:
```sql
SELECT COUNT(*), SUM(attachment_size) 
FROM chat_messages 
WHERE attachment_path IS NOT NULL;
```

**Pending Cleanups**:
```sql
SELECT COUNT(*) 
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_expires_at < NOW();
```

**Cleanup History**:
```sql
SELECT status, start_time, end_time
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments')
ORDER BY start_time DESC
LIMIT 10;
```

---

## Common Operations

### Manually Clean Up Files

```sql
-- Find expired files
SELECT id, attachment_name, attachment_expires_at
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_expires_at < NOW();

-- Trigger cleanup
SELECT extensions.http_post(
  url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
  headers := jsonb_build_object(
    'Authorization', 'Bearer ' || (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'push_webhook_secret')
  )
);
```

### Change Cleanup Schedule

```sql
-- Unschedule current job
SELECT cron.unschedule('cleanup-expired-attachments');

-- Schedule new time (e.g., 2 AM instead of 3 AM)
SELECT cron.schedule(
  'cleanup-expired-attachments',
  '0 2 * * *',  -- 2 AM UTC
  $$ ... $$  -- Same command as before
);
```

### Extend File Retention

```sql
-- Extend retention for specific file
UPDATE chat_messages
SET attachment_expires_at = NOW() + INTERVAL '10 days'
WHERE id = 'message-id';
```

---

## Troubleshooting

### File Upload Fails

**Check**:
1. File size < 15 MB?
2. MIME type supported?
3. User is circle member?
4. Network connection stable?

**Debug**:
```dart
// In Flutter logs
flutter: AttachmentService - Upload failed: ...
```

### File Download Fails

**Check**:
1. File not expired?
2. User is circle member?
3. Storage bucket accessible?

**Debug**:
```sql
SELECT attachment_expired, attachment_expires_at
FROM chat_messages
WHERE id = 'message-id';
```

### Cleanup Job Not Running

**Check**:
```sql
-- Is job scheduled?
SELECT * FROM cron.job WHERE jobname = 'cleanup-expired-attachments';

-- Check run history
SELECT status, return_message, start_time
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments')
ORDER BY start_time DESC
LIMIT 5;
```

---

## Performance Tips

### Optimize Upload
- Validate file size before uploading
- Show progress indicator for large files
- Implement retry logic for network failures

### Optimize Download
- Cache files in temp directory (OS managed)
- Use signed URLs (5 min expiry)
- Download only when user taps

### Optimize Cleanup
- Runs at 3 AM UTC (low traffic time)
- Batch size of 100 files prevents timeouts
- Logs all actions for debugging

---

## Security Best Practices

1. **Never expose storage paths** to users
2. **Always validate file size** client-side before upload
3. **Check expiration** before generating signed URLs
4. **Monitor cleanup failures** (indicates potential storage leaks)
5. **Review RLS policies** periodically for vulnerabilities

---

## Future Enhancements

Potential improvements (not currently planned):

- [ ] Image compression (>4 MB)
- [ ] Video thumbnails
- [ ] Upload progress bar
- [ ] Configurable retention (premium users)
- [ ] Bulk download as ZIP
- [ ] File search/filter
- [ ] Storage analytics dashboard

---

## Support

### Documentation
- See individual phase guides for detailed information
- Check testing guides for verification procedures
- Review troubleshooting sections in phase summaries

### Deployment Help
- See `DEPLOY_PHASE_3.md` for step-by-step deployment
- Check Supabase Dashboard logs for edge function issues
- Review `cron.job_run_details` for scheduled job problems

---

## Credits

**Implementation**: Kiro AI  
**Date**: December 1, 2026  
**Project**: Pathfinders Mobile App  
**Version**: 1.0.0

---

## License

Internal project - all rights reserved.

---

**Last Updated**: December 1, 2026  
**Status**: ✅ Ready for Production (after Phase 3 deployment)
