# File Uploads Feature - Deployment Checklist

Use this checklist to track deployment progress and ensure nothing is missed.

---

## Pre-Deployment Verification

### Phase 1: Database Infrastructure
- [x] Migration `20261127120000` applied to production
- [x] Storage bucket `chat-attachments` created
- [x] Bucket is private (not public)
- [x] File size limit: 15 MB
- [x] MIME type whitelist configured (21 types)
- [x] 3 storage RLS policies active (SELECT, INSERT, DELETE)
- [x] Partial indexes created on both tables
- [x] Verified via Supabase MCP

### Phase 2: Flutter Client
- [x] Dependencies added (`file_picker`, `open_filex`, `path_provider`, `mime`)
- [x] `ChatMessage` model updated with 6 attachment fields
- [x] `AttachmentService` implemented
- [x] Repository `sendFile()` method added
- [x] `AttachmentBubble` widget created
- [x] `ChatComposer` attach button added
- [x] Chat screen wired up with file picker
- [x] Notifications updated for file kind
- [x] Code compiles without errors
- [x] Tested on physical device (Android/iOS)
- [x] File upload works
- [x] File download works
- [x] Native file viewer opens correctly

### Phase 3: Automatic Cleanup
- [x] Edge function code written
- [x] Migration script created
- [ ] Edge function deployed to Supabase
- [ ] Migration applied to production
- [ ] Manual cleanup test successful
- [ ] Scheduled cron job verified

---

## Phase 3 Deployment Steps

### Step 1: Deploy Edge Function
```powershell
cd "d:\Project\Flutter\pathfinders"
supabase functions deploy cleanup-expired-attachments --project-ref ijqweyrwyfmtkfsscarg
```

**Checklist**:
- [ ] Command runs without errors
- [ ] Function appears in Supabase Dashboard > Edge Functions
- [ ] Function URL is accessible
- [ ] No deployment warnings

**Expected Output**:
```
✓ Function deployed successfully
URL: https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments
```

---

### Step 2: Apply Migration
```powershell
supabase db push
```

**Checklist**:
- [ ] Migration `20261201000003` applied
- [ ] No migration errors
- [ ] Cron job created

**Verify**:
```sql
SELECT jobname, schedule, active FROM cron.job 
WHERE jobname = 'cleanup-expired-attachments';
```
- [ ] Returns 1 row
- [ ] `active = true`
- [ ] `schedule = '0 3 * * *'`

---

### Step 3: Manual Test
```sql
-- Create test data
UPDATE chat_messages
SET attachment_expires_at = NOW() - INTERVAL '1 hour'
WHERE id = (SELECT id FROM chat_messages WHERE attachment_path IS NOT NULL LIMIT 1);

-- Trigger cleanup
SELECT extensions.http_post(
  url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
  headers := jsonb_build_object(
    'Authorization', 'Bearer ' || (
      SELECT decrypted_secret FROM vault.decrypted_secrets 
      WHERE name = 'push_webhook_secret'
    )
  )
);
```

**Checklist**:
- [ ] Edge function returns HTTP 200
- [ ] Response shows `success: true`
- [ ] Response shows `files_deleted > 0`
- [ ] Database row marked as expired
- [ ] `attachment_path` cleared in database
- [ ] File deleted from storage bucket

**Verify in Database**:
```sql
SELECT attachment_expired, attachment_path 
FROM chat_messages WHERE attachment_expired = true LIMIT 1;
```
- [ ] `attachment_expired = true`
- [ ] `attachment_path = NULL`

**Verify in Storage**:
- [ ] File count in bucket decreased
- [ ] Check via Supabase Dashboard > Storage > chat-attachments

---

### Step 4: Check Logs

**Edge Function Logs**:
1. Go to Supabase Dashboard > Edge Functions > cleanup-expired-attachments > Logs
2. Find most recent invocation

**Checklist**:
- [ ] Logs show "Starting cleanup..."
- [ ] Logs show "Found X expired attachments"
- [ ] Logs show "Deleted X files from storage"
- [ ] Logs show "Cleanup complete"
- [ ] No error messages
- [ ] Execution time < 10 seconds

**Cron Job Logs**:
```sql
SELECT status, start_time, end_time, return_message
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments')
ORDER BY start_time DESC
LIMIT 5;
```

**Checklist**:
- [ ] At least 1 successful run (after waiting for scheduled time or manual trigger)
- [ ] `status = 'succeeded'`
- [ ] No failed runs

---

### Step 5: Test in App

**Checklist**:
- [ ] Open message with expired file in app
- [ ] File shows "File expired" placeholder
- [ ] Download button is hidden or disabled
- [ ] Attempting to download shows error message
- [ ] No app crashes
- [ ] UI renders correctly in light mode
- [ ] UI renders correctly in dark mode

---

## Post-Deployment Monitoring (24-48 hours)

### Daily Checks

**Run These Queries**:

```sql
-- Check pending cleanups (should be near 0)
SELECT COUNT(*) as pending_cleanups
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_path IS NOT NULL
  AND attachment_expires_at < NOW();
```
- [ ] Day 1: Pending count: _____
- [ ] Day 2: Pending count: _____

```sql
-- Check last cleanup run (should be < 25 hours ago)
SELECT
  MAX(start_time) as last_run,
  EXTRACT(EPOCH FROM (NOW() - MAX(start_time)))/3600 as hours_ago
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments');
```
- [ ] Day 1: Last run: _____ hours ago
- [ ] Day 2: Last run: _____ hours ago

```sql
-- Check for failed runs
SELECT COUNT(*) as failures
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments')
  AND status = 'failed';
```
- [ ] Day 1: Failures: _____
- [ ] Day 2: Failures: _____

**Edge Function Health**:
- [ ] Day 1: Check logs - no errors
- [ ] Day 2: Check logs - no errors

---

## Rollback Procedure (If Needed)

### If Critical Issue Found

**Stop Cleanup Job**:
```sql
SELECT cron.unschedule('cleanup-expired-attachments');
```

**Checklist**:
- [ ] Job unscheduled
- [ ] Verify: `SELECT * FROM cron.job WHERE jobname = 'cleanup-expired-attachments'` returns 0 rows
- [ ] Document issue encountered
- [ ] Contact development team

**Rollback Notes**:
- Files already deleted cannot be recovered
- Database rows can be un-expired if needed:
  ```sql
  UPDATE chat_messages 
  SET attachment_expired = false 
  WHERE attachment_expires_at > NOW();
  ```

---

## Success Criteria

### Phase 3 is Successful When:

**Deployment**:
- [x] Edge function deployed without errors
- [ ] Migration applied successfully
- [ ] Cron job scheduled and active
- [ ] Manual test passes all checks

**Functionality**:
- [ ] Expired files cleaned up daily
- [ ] Database rows marked correctly
- [ ] Storage space freed
- [ ] App shows correct UI for expired files

**Performance**:
- [ ] Cleanup completes in < 10 seconds (typical)
- [ ] Handles 100+ files in batch
- [ ] No timeouts or errors

**Monitoring**:
- [ ] Can query job run history
- [ ] Can view edge function logs
- [ ] Pending cleanup count stays low (<10)
- [ ] No failed runs in 48 hours

---

## Sign-Off

### Deployment Team

| Phase | Deployed By | Date | Status |
|-------|-------------|------|--------|
| Phase 1 | _________ | _____ | ✅ Complete |
| Phase 2 | _________ | _____ | ✅ Complete |
| Phase 3 | _________ | _____ | ⏳ Pending |

### Testing Team

| Test | Tested By | Date | Result |
|------|-----------|------|--------|
| Upload/Download | _________ | _____ | ✅ Pass |
| Expiration UI | _________ | _____ | ⏳ Pending |
| Manual Cleanup | _________ | _____ | ⏳ Pending |
| Scheduled Cleanup | _________ | _____ | ⏳ Pending |
| 48-Hour Monitoring | _________ | _____ | ⏳ Pending |

### Final Approval

**Production Ready**: ⏳ Pending Phase 3 deployment

**Approved By**: _________________  
**Date**: _________________  
**Notes**: _________________

---

## Quick Reference Commands

### Deploy
```powershell
supabase functions deploy cleanup-expired-attachments
supabase db push
```

### Test
```sql
-- Manual trigger
SELECT extensions.http_post(url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments', ...);
```

### Monitor
```sql
-- Check job status
SELECT * FROM cron.job WHERE jobname = 'cleanup-expired-attachments';

-- Check run history
SELECT * FROM cron.job_run_details WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments') ORDER BY start_time DESC;
```

### Rollback
```sql
SELECT cron.unschedule('cleanup-expired-attachments');
```

---

**Last Updated**: December 1, 2026  
**Version**: 1.0  
**Status**: Ready for Phase 3 Deployment
