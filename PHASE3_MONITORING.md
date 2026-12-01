# Phase 3 Monitoring Guide

## Daily Monitoring Queries

### 1. Check Cron Job Execution History
```sql
-- View last 10 cron job runs
SELECT 
  runid,
  jobid,
  job_pid,
  database,
  username,
  command,
  status,
  return_message,
  start_time,
  end_time
FROM cron.job_run_details 
WHERE jobid = 2 
ORDER BY runid DESC 
LIMIT 10;
```

**Expected Result:**
- `status`: 'succeeded'
- `return_message`: Should show HTTP response from edge function
- Runs daily at 03:00:00 UTC

### 2. View Expired Attachments
```sql
-- See all expired attachments
SELECT 
  id,
  chat_id,
  file_name,
  file_size,
  mime_type,
  storage_path,
  created_at,
  is_expired,
  expired_at,
  NOW() - created_at AS age
FROM chat_attachments 
WHERE is_expired = true 
ORDER BY expired_at DESC;
```

### 3. Check Upcoming Expirations
```sql
-- Files that will expire in next 24 hours
SELECT 
  id,
  chat_id,
  file_name,
  file_size,
  created_at,
  NOW() - created_at AS current_age,
  INTERVAL '5 days' - (NOW() - created_at) AS time_until_expiry
FROM chat_attachments 
WHERE is_expired = false
  AND created_at < NOW() - INTERVAL '4 days'
ORDER BY created_at ASC;
```

### 4. Verify Cron Job Configuration
```sql
-- Check job is still active and scheduled correctly
SELECT 
  jobid,
  schedule,
  command,
  nodename,
  nodeport,
  database,
  username,
  active,
  jobname
FROM cron.job
WHERE jobid = 2;
```

**Expected:**
- `active`: true
- `schedule`: '0 3 * * *'
- `jobname`: 'cleanup-expired-attachments'

## Edge Function Monitoring

### View Recent Function Invocations
In Supabase Dashboard:
1. Go to **Edge Functions** → **cleanup-expired-attachments**
2. Click **Logs** tab
3. Check for:
   - Daily invocations at ~3 AM UTC
   - Response status 200
   - Log message: "Cleanup completed: X files marked as expired"

### Manual Test Trigger
```sql
-- Test the cleanup function manually
SELECT net.http_post(
  url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
  body := '{}'::jsonb,
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'Authorization', 'Bearer ' || (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'push_webhook_secret')
  ),
  timeout_milliseconds := 60000
);
```

## Testing Expiration Flow

### Create Test Expired File
```sql
-- Insert a fake expired attachment (created 6 days ago)
INSERT INTO chat_attachments (
  chat_id,
  file_name,
  file_size,
  mime_type,
  storage_path,
  created_at,
  is_expired
) VALUES (
  (SELECT id FROM chats LIMIT 1), -- Use any existing chat
  'test-expired-file.txt',
  1024,
  'text/plain',
  'test-expired-file.txt',
  NOW() - INTERVAL '6 days',
  false
);

-- Get the ID of the test record
SELECT id, file_name, created_at, is_expired 
FROM chat_attachments 
WHERE file_name = 'test-expired-file.txt';
```

### Run Manual Cleanup
```sql
-- Trigger cleanup via cron job
SELECT net.http_post(
  url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
  body := '{}'::jsonb,
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'Authorization', 'Bearer ' || (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'push_webhook_secret')
  ),
  timeout_milliseconds := 60000
);
```

### Verify Test Record Was Marked
```sql
-- Check if test file was marked as expired
SELECT id, file_name, created_at, is_expired, expired_at 
FROM chat_attachments 
WHERE file_name = 'test-expired-file.txt';
```

**Expected:** `is_expired = true`, `expired_at` should be set

### Cleanup Test Record
```sql
-- Remove test record
DELETE FROM chat_attachments 
WHERE file_name = 'test-expired-file.txt';
```

## Troubleshooting

### Cron Job Not Running
```sql
-- Check if pg_cron extension is enabled
SELECT * FROM pg_extension WHERE extname = 'pg_cron';

-- Check if job is active
SELECT jobid, active, schedule FROM cron.job WHERE jobid = 2;

-- If inactive, reactivate:
SELECT cron.alter_job(2, active := true);
```

### Edge Function Errors
```sql
-- Check pg_net is installed
SELECT * FROM pg_extension WHERE extname = 'pg_net';

-- Verify function signature
\df net.http_post

-- Check vault secret exists
SELECT name FROM vault.decrypted_secrets WHERE name = 'push_webhook_secret';
```

### Storage Files Not Deleted
In Supabase Dashboard:
1. Go to **Storage** → **chat-attachments**
2. Manually check if old files still exist
3. Cross-reference with database:
```sql
-- Files marked expired but might still be in storage
SELECT storage_path, expired_at 
FROM chat_attachments 
WHERE is_expired = true 
ORDER BY expired_at DESC 
LIMIT 20;
```

## Health Check Summary

Run this comprehensive health check weekly:

```sql
-- Phase 3 Health Check
SELECT 
  'Total Attachments' AS metric,
  COUNT(*)::text AS value
FROM chat_attachments
UNION ALL
SELECT 
  'Active Attachments',
  COUNT(*)::text
FROM chat_attachments WHERE is_expired = false
UNION ALL
SELECT 
  'Expired Attachments',
  COUNT(*)::text
FROM chat_attachments WHERE is_expired = true
UNION ALL
SELECT 
  'Cron Job Status',
  CASE WHEN active THEN 'Active' ELSE 'Inactive' END
FROM cron.job WHERE jobid = 2
UNION ALL
SELECT 
  'Last Cron Run',
  TO_CHAR(MAX(start_time), 'YYYY-MM-DD HH24:MI:SS')
FROM cron.job_run_details WHERE jobid = 2
UNION ALL
SELECT 
  'Last Successful Run',
  TO_CHAR(MAX(start_time), 'YYYY-MM-DD HH24:MI:SS')
FROM cron.job_run_details WHERE jobid = 2 AND status = 'succeeded';
```

## Next Steps After 24 Hours

1. Run the health check query above
2. Verify at least one cron job execution in `cron.job_run_details`
3. Check edge function logs show successful invocation
4. If no attachments are 5+ days old yet, create a test expired record
5. Document any issues in GitHub/project tracker

---

**Last Updated:** 2024-12-01  
**Cron Job ID:** 2  
**Schedule:** Daily at 3 AM UTC (0 3 * * *)  
**Edge Function:** cleanup-expired-attachments  
**Project:** ijqweyrwyfmtkfsscarg
