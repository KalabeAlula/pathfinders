-- Enable pg_cron extension and schedule daily cleanup of expired attachments
-- Runs at 3 AM UTC every day

-- Ensure pg_cron is enabled (it should already be enabled on Supabase)
-- Note: This requires superuser privileges, usually done via Supabase dashboard
select * from pg_extension where extname = 'pg_cron';

-- If not enabled (check will fail), enable via dashboard SQL editor:
-- create extension if not exists pg_cron with schema extensions;
-- create extension if not exists pg_net with schema extensions;

-- Schedule the cleanup job to run daily at 3 AM UTC
-- The job calls the edge function which handles the actual cleanup
-- Note: Replace 'YOUR_PROJECT_REF' with your actual Supabase project reference
-- You can find it in your Supabase project URL: https://YOUR_PROJECT_REF.supabase.co
select cron.schedule(
  'cleanup-expired-attachments',  -- Job name
  '0 3 * * *',                   -- Cron expression: 3 AM UTC daily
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

-- Query to check if the job was scheduled successfully
select jobid, jobname, schedule, command, active
from cron.job
where jobname = 'cleanup-expired-attachments';

-- Helpful queries for monitoring:

-- View job run history (last 10 runs)
-- select jobid, runid, job_pid, database, username, command, status, return_message,
--        start_time, end_time
-- from cron.job_run_details
-- where jobid = (select jobid from cron.job where jobname = 'cleanup-expired-attachments')
-- order by start_time desc
-- limit 10;

-- Check for failed runs
-- select jobid, runid, status, return_message, start_time
-- from cron.job_run_details
-- where jobid = (select jobid from cron.job where jobname = 'cleanup-expired-attachments')
--   and status = 'failed'
-- order by start_time desc
-- limit 10;

-- Count expired attachments that need cleanup (run this to verify cleanup is working)
-- select
--   'chat_messages' as table_name,
--   count(*) as expired_count
-- from public.chat_messages
-- where attachment_expired = false
--   and attachment_path is not null
--   and attachment_expires_at <= now()
-- union all
-- select
--   'direct_messages' as table_name,
--   count(*) as expired_count
-- from public.direct_messages
-- where attachment_expired = false
--   and attachment_path is not null
--   and attachment_expires_at <= now();

-- To manually trigger the cleanup job for testing:
-- select cron.schedule(
--   'test-cleanup-now',
--   '* * * * *',  -- Run once immediately
--   $$
--   select
--     extensions.http_post(
--       url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/cleanup-expired-attachments',
--       headers := jsonb_build_object(
--         'Content-Type', 'application/json',
--         'Authorization', 'Bearer ' || (
--           select decrypted_secret
--           from vault.decrypted_secrets
--           where name = 'push_webhook_secret'
--         )
--       ),
--       body := '{}'::jsonb,
--       timeout_milliseconds := 60000
--     ) as request_id;
--   $$
-- );
-- Then wait 1-2 minutes and unschedule: select cron.unschedule('test-cleanup-now');

-- To unschedule the job (if needed):
-- select cron.unschedule('cleanup-expired-attachments');

-- To reschedule with a different time:
-- select cron.unschedule('cleanup-expired-attachments');
-- Then run the schedule command again with new cron expression
