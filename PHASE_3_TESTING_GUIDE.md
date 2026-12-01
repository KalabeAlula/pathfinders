# Phase 3: Automatic Cleanup Testing Guide

This guide provides step-by-step instructions to test the automatic cleanup of expired attachments.

---

## Prerequisites

- Supabase CLI installed
- Edge function deployed
- pg_cron migration applied
- Test files uploaded with expired timestamps

---

## Step 1: Deploy Edge Function

### Deploy to Supabase

```powershell
cd "d:\Project\Flutter\pathfinders"

# Deploy the cleanup function
supabase functions deploy cleanup-expired-attachments --project-ref ijqweyrwyfmtkfsscarg
```

### Verify Deployment

Check the Supabase Dashboard:
1. Go to Edge Functions
2. Verify `cleanup-expired-attachments` appears
3. Check deployment logs for errors

---

## Step 2: Apply Migration

### Apply pg_cron Schedule

```powershell
cd "d:\Project\Flutter\pathfinders"

# Apply the migration
supabase db push
```

### Verify Cron Job

Run this query in Supabase SQL Editor:

```sql
select jobid, jobname, schedule, command, active
from cron.job
where jobname = 'cleanup-expired-attachments';
```

**Expected Result**:
| jobid | jobname | schedule | active |
|-------|---------|----------|--------|
| (number) | cleanup-expired-attachments | 0 3 * * * | true |

---

## Step 3: Create Test Data

### Upload Test Files with Expired Timestamps

**Option A: Modify timestamps in database** (fastest for testing):

```sql
-- Create expired test attachments
update public.chat_messages
set attachment_expires_at = now() - interval '1 day'
where id in (
  select id from public.chat_messages
  where attachment_path is not null
  limit 3
);

-- Verify test data
select
  id,
  attachment_name,
  attachment_expires_at,
  attachment_expired
from public.chat_messages
where attachment_expires_at < now()
  and attachment_expired = false
  and attachment_path is not null;
```

**Option B: Wait for natural expiration**:
- Upload files and wait 5 days (not practical for testing)

---

## Step 4: Manual Test of Edge Function

### Call Edge Function Directly

You can test the edge function manually using curl or the Supabase Dashboard.

**Using curl**:

```powershell
# Get your webhook secret first (from Supabase dashboard > Project Settings > Secrets)
$SECRET = "your-webhook-secret-here"
$PROJECT_REF = "ijqweyrwyfmtkfsscarg"

curl -X POST `
  "https://$PROJECT_REF.supabase.co/functions/v1/cleanup-expired-attachments" `
  -H "Authorization: Bearer $SECRET" `
  -H "Content-Type: application/json" `
  -d "{}"
```

**Using Supabase Dashboard**:
1. Go to Edge Functions > cleanup-expired-attachments
2. Click "Invoke Function"
3. Add header: `Authorization: Bearer <your-secret>`
4. Send request

**Expected Response**:

```json
{
  "success": true,
  "files_deleted": 3,
  "rows_marked": 3,
  "chat_messages": {
    "deleted": 2,
    "marked": 2
  },
  "direct_messages": {
    "deleted": 1,
    "marked": 1
  },
  "timestamp": "2026-12-01T15:30:00.000Z"
}
```

---

## Step 5: Verify Cleanup Results

### Check Database

```sql
-- Verify rows were marked as expired
select
  id,
  attachment_name,
  attachment_path,
  attachment_expired,
  attachment_expires_at
from public.chat_messages
where attachment_expired = true
order by attachment_expires_at desc
limit 10;
```

**Expected**: 
- `attachment_expired = true`
- `attachment_path = null` (cleared to save space)

### Check Storage

```sql
-- Count remaining files in storage
select count(*) as file_count
from storage.objects
where bucket_id = 'chat-attachments';
```

Compare count before and after cleanup - should decrease by number of deleted files.

### Check Edge Function Logs

In Supabase Dashboard:
1. Go to Edge Functions > cleanup-expired-attachments
2. Click "Logs"
3. Look for recent invocations
4. Check for success messages and error logs

**Example logs**:
```
Starting cleanup of expired attachments...
Found 3 expired attachments in chat_messages
Deleted 3 files from storage (chat_messages)
Marked 3 rows as expired in chat_messages
Chat messages cleanup: 3 files deleted, 3 rows marked
Cleanup complete: 3 files deleted, 3 rows marked as expired
```

---

## Step 6: Test Scheduled Cron Job

### Wait for Next Scheduled Run

The job runs daily at 3 AM UTC. To test immediately:

**Option A: Temporarily reschedule for immediate execution**:

```sql
-- Unschedule existing job
select cron.unschedule('cleanup-expired-attachments');

-- Schedule to run every minute for testing
select cron.schedule(
  'test-cleanup-immediate',
  '* * * * *',  -- Every minute
  $$
  select
    extensions.http_post(
      url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'push_webhook_secret'
        )
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 60000
    ) as request_id;
  $$
);

-- Wait 1-2 minutes, then check results

-- Clean up test job
select cron.unschedule('test-cleanup-immediate');

-- Reschedule original job at 3 AM
select cron.schedule(
  'cleanup-expired-attachments',
  '0 3 * * *',
  $$
  select
    extensions.http_post(
      url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'push_webhook_secret'
        )
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 60000
    ) as request_id;
  $$
);
```

### Check Cron Job Run History

```sql
-- View last 10 runs
select
  jobid,
  runid,
  status,
  return_message,
  start_time,
  end_time,
  (end_time - start_time) as duration
from cron.job_run_details
where jobid = (select jobid from cron.job where jobname like '%cleanup%')
order by start_time desc
limit 10;
```

**Expected**:
| status | return_message | duration |
|--------|---------------|----------|
| succeeded | (null or request_id) | ~5-10 seconds |

### Check for Failed Runs

```sql
-- Find any failures
select
  status,
  return_message,
  start_time
from cron.job_run_details
where jobid = (select jobid from cron.job where jobname like '%cleanup%')
  and status = 'failed'
order by start_time desc
limit 10;
```

**Expected**: No rows (no failures)

---

## Step 7: End-to-End Test

### Complete Flow Test

1. **Upload a file** in the Flutter app
2. **Verify upload** in database:
   ```sql
   select attachment_name, attachment_expires_at
   from chat_messages
   where id = 'YOUR_MESSAGE_ID';
   ```
3. **Manually expire it**:
   ```sql
   update chat_messages
   set attachment_expires_at = now() - interval '1 hour'
   where id = 'YOUR_MESSAGE_ID';
   ```
4. **Trigger cleanup** (manual or scheduled)
5. **Verify in app**: File should show "File expired"
6. **Verify in database**: 
   ```sql
   select attachment_expired, attachment_path
   from chat_messages
   where id = 'YOUR_MESSAGE_ID';
   ```
   Should show: `attachment_expired = true`, `attachment_path = null`

---

## Step 8: Performance Testing

### Test with Large Batch

```sql
-- Create many expired attachments for load testing
update public.chat_messages
set attachment_expires_at = now() - interval '1 day'
where attachment_path is not null
limit 150;  -- More than batch size (100)
```

**Trigger cleanup and monitor**:
- Edge function logs should show multiple batches
- Total execution time should be < 30 seconds
- All 150 files should be cleaned up

---

## Step 9: Monitoring Setup

### Set Up Alerts (Optional)

Create a monitoring query to run periodically:

```sql
-- Count attachments that should have been cleaned up
select
  count(*) as overdue_cleanups
from public.chat_messages
where attachment_expired = false
  and attachment_path is not null
  and attachment_expires_at < now() - interval '1 day';
```

If count > 10, the cleanup job may be failing.

### Useful Monitoring Queries

```sql
-- Summary of attachment states
select
  attachment_expired,
  count(*) as count,
  sum(attachment_size) as total_bytes
from public.chat_messages
where attachment_path is not null or attachment_expired = true
group by attachment_expired;

-- Files expiring in next 24 hours
select count(*) as expiring_soon
from public.chat_messages
where attachment_expired = false
  and attachment_path is not null
  and attachment_expires_at between now() and now() + interval '1 day';

-- Storage usage by bucket
select
  bucket_id,
  count(*) as file_count,
  sum((metadata->>'size')::bigint) as total_bytes
from storage.objects
where bucket_id = 'chat-attachments'
group by bucket_id;
```

---

## Troubleshooting

### Issue: Edge function returns 401 Unauthorized

**Solution**: Check that webhook secret is correct:
```sql
select name, description
from vault.decrypted_secrets
where name = 'push_webhook_secret';
```

### Issue: Cron job doesn't run

**Possible causes**:
1. pg_cron not enabled:
   ```sql
   select * from pg_extension where extname = 'pg_cron';
   ```
2. Job not scheduled:
   ```sql
   select * from cron.job where jobname = 'cleanup-expired-attachments';
   ```
3. Database timezone issue - cron uses UTC

**Solution**: Verify job is scheduled and check `cron.job_run_details` for error messages.

### Issue: Files not deleted from storage

**Possible causes**:
1. Storage API error (check edge function logs)
2. Incorrect storage path format
3. RLS preventing deletion (edge function uses service role, so unlikely)

**Solution**: 
- Check edge function logs for storage API errors
- Verify file paths match expected format
- Try manual storage deletion via Supabase dashboard

### Issue: Rows not marked as expired

**Possible causes**:
1. Database update query failed
2. Concurrency issue with other updates

**Solution**: Check edge function logs for database errors.

---

## Rollback Procedure

If cleanup is causing issues:

```sql
-- Stop the cron job immediately
select cron.unschedule('cleanup-expired-attachments');

-- Verify it's unscheduled
select * from cron.job where jobname = 'cleanup-expired-attachments';
-- Should return 0 rows
```

To restore deleted files:
- Files in storage are permanently deleted (no recovery)
- Database rows can be un-marked:
  ```sql
  update chat_messages
  set attachment_expired = false
  where attachment_expired = true
    and attachment_expires_at > now();  -- Only if not actually expired
  ```

---

## Success Criteria

- [ ] Edge function deploys without errors
- [ ] Manual invocation returns success response
- [ ] Expired files deleted from storage
- [ ] Database rows marked as expired
- [ ] `attachment_path` cleared in database
- [ ] Cron job scheduled and active
- [ ] Cron job runs successfully
- [ ] No errors in `cron.job_run_details`
- [ ] Edge function logs show successful execution
- [ ] Batch processing works for >100 files
- [ ] App shows "File expired" for cleaned-up files

---

## Maintenance

### Regular Checks

**Weekly**:
- Check `cron.job_run_details` for failures
- Monitor storage usage growth
- Verify cleanup is running (check logs)

**Monthly**:
- Review edge function performance metrics
- Check for orphaned files (storage objects without DB rows)
- Verify expiration logic is working correctly

---

## Next Steps

After Phase 3 is verified:
1. Set up monitoring dashboard (optional)
2. Configure alerts for cleanup failures
3. Document cleanup schedule for operations team
4. Plan Phase 4 enhancements (if any)

---

**Phase 3 Status**: ✅ Ready for deployment and testing

**Deployment Checklist**:
- [ ] Deploy edge function
- [ ] Apply migration (cron schedule)
- [ ] Test manual cleanup
- [ ] Verify cron job runs
- [ ] Monitor for 24-48 hours
- [ ] Document any issues
