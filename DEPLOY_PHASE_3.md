# Phase 3 Deployment - Quick Reference

## Prerequisites ✅
- Phase 1 deployed and verified
- Phase 2 tested on device (upload/download working)
- Supabase CLI installed and configured

---

## Deployment Steps

### 1. Deploy Edge Function

```powershell
cd "d:\Project\Flutter\pathfinders"

# Deploy the cleanup function
supabase functions deploy cleanup-expired-attachments --project-ref ijqweyrwyfmtkfsscarg
```

**Expected Output**:
```
Deploying function cleanup-expired-attachments...
✓ Function deployed successfully
URL: https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments
```

---

### 2. Apply Database Migration

```powershell
# Apply the cron schedule migration
supabase db push
```

**Expected Output**:
```
Applying migration 20261201000003_schedule_attachment_cleanup.sql...
✓ Migration applied successfully
```

---

### 3. Verify Deployment

#### Check Cron Job

Run this in Supabase SQL Editor:

```sql
SELECT jobname, schedule, active, command
FROM cron.job
WHERE jobname = 'cleanup-expired-attachments';
```

**Expected Result**:
| jobname | schedule | active | command |
|---------|----------|--------|---------|
| cleanup-expired-attachments | 0 3 * * * | true | (SQL with http_post) |

✅ **Success**: Job appears with active = true

---

### 4. Manual Test

#### Create Test Data

```sql
-- Mark a recent file as expired (for testing)
UPDATE chat_messages
SET attachment_expires_at = NOW() - INTERVAL '1 hour'
WHERE id = (
  SELECT id FROM chat_messages
  WHERE attachment_path IS NOT NULL
  LIMIT 1
);
```

#### Trigger Cleanup Manually

```sql
-- Call the edge function directly
SELECT extensions.http_post(
  url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'Authorization', 'Bearer ' || (
      SELECT decrypted_secret
      FROM vault.decrypted_secrets
      WHERE name = 'push_webhook_secret'
    )
  ),
  body := '{}'::jsonb,
  timeout_milliseconds := 60000
) AS request_id;
```

#### Verify Cleanup Worked

```sql
-- Check if file was marked as expired
SELECT
  id,
  attachment_name,
  attachment_expired,
  attachment_path
FROM chat_messages
WHERE attachment_expired = true
ORDER BY created_at DESC
LIMIT 5;
```

**Expected**: File should show `attachment_expired = true`, `attachment_path = null`

---

### 5. Check Edge Function Logs

1. Go to Supabase Dashboard
2. Navigate to: **Edge Functions** > **cleanup-expired-attachments**
3. Click **Logs** tab
4. Look for recent invocation

**Expected Logs**:
```
Starting cleanup of expired attachments...
Found 1 expired attachments in chat_messages
Deleted 1 files from storage (chat_messages)
Marked 1 rows as expired in chat_messages
Cleanup complete: 1 files deleted, 1 rows marked as expired
```

---

### 6. Test in App

1. Open Pathfinders app
2. Navigate to the message with the expired file
3. Verify it shows **"File expired"** placeholder
4. Try to download → Should show error message

✅ **Success**: Expired files are blocked from download

---

## Monitoring Setup

### Add Monitoring Query

Save this query in Supabase SQL Editor for regular checks:

```sql
-- Cleanup status dashboard
SELECT
  'Pending Cleanups' as metric,
  COUNT(*) as value
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_path IS NOT NULL
  AND attachment_expires_at < NOW()

UNION ALL

SELECT
  'Total Active Files' as metric,
  COUNT(*) as value
FROM chat_messages
WHERE attachment_path IS NOT NULL
  AND attachment_expired = false

UNION ALL

SELECT
  'Total Expired Files' as metric,
  COUNT(*) as value
FROM chat_messages
WHERE attachment_expired = true

UNION ALL

SELECT
  'Last Cleanup Run' as metric,
  EXTRACT(EPOCH FROM (NOW() - MAX(start_time)))/3600 as value
FROM cron.job_run_details
WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-expired-attachments');
```

---

## Troubleshooting

### Edge Function Returns 401

**Problem**: Authentication failed

**Solution**:
```sql
-- Verify webhook secret exists
SELECT name FROM vault.decrypted_secrets WHERE name = 'push_webhook_secret';
```

If no rows returned, the secret needs to be created in Supabase dashboard.

---

### Cron Job Not Scheduled

**Problem**: Migration didn't apply

**Solution**:
```sql
-- Check if cron job exists
SELECT * FROM cron.job WHERE jobname = 'cleanup-expired-attachments';
```

If no rows, re-run migration:
```powershell
supabase db push --include-all
```

---

### Edge Function Logs Show Errors

**Problem**: Storage API or database errors

**Solution**:
1. Check error message in logs
2. Verify storage bucket exists: Supabase Dashboard > Storage > chat-attachments
3. Verify service role key has permissions
4. Check database schema matches expectations

---

## Rollback (If Needed)

```sql
-- Stop the cleanup job
SELECT cron.unschedule('cleanup-expired-attachments');

-- Verify it's stopped
SELECT * FROM cron.job WHERE jobname = 'cleanup-expired-attachments';
-- Should return 0 rows
```

**Note**: Files already deleted cannot be recovered.

---

## Post-Deployment Checklist

- [ ] Edge function deployed successfully
- [ ] Migration applied successfully  
- [ ] Cron job appears in `cron.job` table
- [ ] Manual test successful (file cleaned up)
- [ ] Edge function logs show successful execution
- [ ] App shows "File expired" for cleaned files
- [ ] Monitoring query runs without errors
- [ ] No errors in `cron.job_run_details`

---

## Schedule Information

**Job Name**: `cleanup-expired-attachments`

**Schedule**: Daily at 3:00 AM UTC
- **PST**: 7:00 PM (previous day)
- **PDT**: 8:00 PM (previous day)
- **EST**: 10:00 PM (previous day)
- **EDT**: 11:00 PM (previous day)

**First Run**: Tonight at 3:00 AM UTC (if deployed before then)

---

## Success Criteria

✅ Phase 3 is successfully deployed when:

1. Edge function deploys without errors
2. Migration applies successfully
3. Cron job is scheduled and active
4. Manual test completes successfully
5. Edge function logs show successful cleanup
6. App correctly shows expired file UI
7. No errors in monitoring queries

---

## Next Steps

After successful deployment:

1. **Monitor for 24 hours**
   - Check `cron.job_run_details` after 3 AM UTC
   - Verify cleanup ran successfully
   - Check edge function logs

2. **Verify Storage Usage**
   - Monitor storage bucket size
   - Ensure files are being deleted

3. **Test Edge Cases**
   - Upload large file (14 MB)
   - Wait for expiration
   - Verify cleanup works

4. **Document Results**
   - Update `PHASE_3_IMPLEMENTATION_SUMMARY.md` with actual metrics
   - Record any issues encountered

---

## Support

For issues during deployment:
- Review `PHASE_3_TESTING_GUIDE.md` for detailed troubleshooting
- Check Supabase Dashboard logs
- Verify all Phase 1 and Phase 2 components are working

---

**Deployment Time**: ~15 minutes  
**Testing Time**: ~30 minutes  
**Total**: ~45 minutes

**Status**: ✅ Ready to Deploy

**Command Summary**:
```powershell
# 1. Deploy edge function
supabase functions deploy cleanup-expired-attachments

# 2. Apply migration
supabase db push

# 3. Verify
# Run SQL queries from Step 3 above
```

Good luck! 🚀
