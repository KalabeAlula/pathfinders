# Manual Phase 3 Deployment via Supabase Dashboard

Step-by-step guide to deploy Phase 3 manually using the Supabase web dashboard.

---

## Prerequisites

- Access to Supabase Dashboard: https://supabase.com/dashboard
- Project: `ijqweyrwyfmtkfsscarg`
- Logged in with appropriate permissions

---

## Part 1: Deploy Edge Function

### Step 1: Create Edge Function via Dashboard

1. Go to **Supabase Dashboard** → Your Project → **Edge Functions**
2. Click **"Create a new function"** button
3. Enter function name: `cleanup-expired-attachments`
4. Click **"Create function"**

### Step 2: Add Function Code

1. After creation, you'll see the code editor
2. Replace the default code with this:

```typescript
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

// Cleans up expired chat attachments (5-day TTL).
// Runs daily via pg_cron at 3 AM UTC.
// Processes both group chat (chat_messages) and direct messages (direct_messages).

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BATCH_SIZE = 100;

type ExpiredAttachment = {
  id: string;
  attachment_path: string;
};

function serviceHeaders(): Record<string, string> {
  return {
    apikey: SERVICE_ROLE_KEY,
    Authorization: `Bearer ${SERVICE_ROLE_KEY}`,
    "Content-Type": "application/json",
  };
}

async function readSecret(name: string): Promise<string | null> {
  try {
    const response = await fetch(
      `${SUPABASE_URL}/rest/v1/rpc/read_push_secret`,
      {
        method: "POST",
        headers: serviceHeaders(),
        body: JSON.stringify({ p_name: name }),
      },
    );
    return response.ok ? await response.json() : null;
  } catch (error) {
    console.error(`Failed to read secret ${name}:`, error);
    return null;
  }
}

async function cleanupTable(
  table: string,
): Promise<{ deleted: number; marked: number }> {
  let totalDeleted = 0;
  let totalMarked = 0;

  while (true) {
    // Fetch batch of expired files
    const fetchResponse = await fetch(
      `${SUPABASE_URL}/rest/v1/${table}?select=id,attachment_path&attachment_expired=eq.false&attachment_path=not.is.null&attachment_expires_at=lte.${new Date().toISOString()}&limit=${BATCH_SIZE}`,
      {
        method: "GET",
        headers: serviceHeaders(),
      },
    );

    if (!fetchResponse.ok) {
      console.error(
        `Failed to fetch expired attachments from ${table}:`,
        await fetchResponse.text(),
      );
      break;
    }

    const expired: ExpiredAttachment[] = await fetchResponse.json();

    if (!expired || expired.length === 0) {
      break;
    }

    console.log(`Found ${expired.length} expired attachments in ${table}`);

    // Extract paths for storage deletion
    const paths = expired.map((row) => row.attachment_path);

    // Delete from storage bucket
    try {
      const deleteResponse = await fetch(
        `${SUPABASE_URL}/storage/v1/object/chat-attachments`,
        {
          method: "DELETE",
          headers: serviceHeaders(),
          body: JSON.stringify({ prefixes: paths }),
        },
      );

      if (!deleteResponse.ok) {
        const errorText = await deleteResponse.text();
        console.error(`Storage delete failed for ${table}:`, errorText);
        // Continue anyway - mark rows even if storage delete fails
      } else {
        const result = await deleteResponse.json();
        console.log(
          `Deleted ${paths.length} files from storage (${table}):`,
          result,
        );
        totalDeleted += paths.length;
      }
    } catch (error) {
      console.error(`Storage delete error for ${table}:`, error);
      // Continue anyway
    }

    // Mark rows as expired (clear path to save space)
    const ids = expired.map((row) => row.id);
    const updateResponse = await fetch(
      `${SUPABASE_URL}/rest/v1/${table}?id=in.(${ids.map((id) => `"${id}"`).join(",")})`,
      {
        method: "PATCH",
        headers: serviceHeaders(),
        body: JSON.stringify({
          attachment_expired: true,
          attachment_path: null,
        }),
      },
    );

    if (!updateResponse.ok) {
      console.error(
        `Failed to mark rows as expired in ${table}:`,
        await updateResponse.text(),
      );
    } else {
      console.log(`Marked ${ids.length} rows as expired in ${table}`);
      totalMarked += ids.length;
    }

    // If we got fewer than batch size, we're done
    if (expired.length < BATCH_SIZE) {
      break;
    }
  }

  return { deleted: totalDeleted, marked: totalMarked };
}

Deno.serve(async (req) => {
  // Only allow POST requests
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  // Verify webhook secret for security
  const secret = await readSecret("push_webhook_secret");
  const authHeader = req.headers.get("Authorization");

  if (!secret || authHeader !== `Bearer ${secret}`) {
    console.error("Unauthorized cleanup attempt");
    return Response.json({ error: "Unauthorized" }, { status: 401 });
  }

  console.log("Starting cleanup of expired attachments...");

  try {
    // Cleanup chat_messages
    const chatResult = await cleanupTable("chat_messages");
    console.log(
      `Chat messages cleanup: ${chatResult.deleted} files deleted, ${chatResult.marked} rows marked`,
    );

    // Cleanup direct_messages
    const dmResult = await cleanupTable("direct_messages");
    console.log(
      `Direct messages cleanup: ${dmResult.deleted} files deleted, ${dmResult.marked} rows marked`,
    );

    const totalDeleted = chatResult.deleted + dmResult.deleted;
    const totalMarked = chatResult.marked + dmResult.marked;

    console.log(
      `Cleanup complete: ${totalDeleted} files deleted, ${totalMarked} rows marked as expired`,
    );

    return Response.json({
      success: true,
      files_deleted: totalDeleted,
      rows_marked: totalMarked,
      chat_messages: chatResult,
      direct_messages: dmResult,
      timestamp: new Date().toISOString(),
    });
  } catch (error) {
    console.error("Cleanup failed:", error);
    return Response.json(
      {
        success: false,
        error: error instanceof Error ? error.message : "Unknown error",
      },
      { status: 500 },
    );
  }
});
```

3. Click **"Deploy"** button
4. Wait for deployment to complete (should take 10-30 seconds)
5. You should see a success message with the function URL

---

## Part 2: Enable pg_cron Extension

### Step 1: Open SQL Editor

1. Go to **SQL Editor** in the left sidebar
2. Click **"New query"**

### Step 2: Enable Extensions

Copy and paste this SQL, then click **"Run"**:

```sql
-- Enable pg_cron extension for scheduled jobs
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA extensions;

-- Enable pg_net extension for HTTP requests
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

-- Verify extensions are enabled
SELECT extname, extversion 
FROM pg_extension 
WHERE extname IN ('pg_cron', 'pg_net');
```

**Expected Result**: Should show 2 rows with `pg_cron` and `pg_net`

---

## Part 3: Add OpenDocument MIME Types (Optional)

This step is optional but recommended for better document format support.

### In SQL Editor, run:

```sql
-- Add OpenDocument Format (ODF) MIME types to chat-attachments bucket
UPDATE storage.buckets
SET allowed_mime_types = array_cat(
  allowed_mime_types,
  ARRAY[
    'application/vnd.oasis.opendocument.text',           -- ODT (Writer)
    'application/vnd.oasis.opendocument.spreadsheet'    -- ODS (Calc)
  ]
)
WHERE id = 'chat-attachments'
  AND NOT (
    'application/vnd.oasis.opendocument.text' = ANY(allowed_mime_types)
  );

-- Verify MIME types were added
SELECT 
  id,
  array_length(allowed_mime_types, 1) as mime_count,
  allowed_mime_types
FROM storage.buckets
WHERE id = 'chat-attachments';
```

**Expected Result**: Should show `mime_count = 23` (was 21, now 23)

---

## Part 4: Schedule Cleanup Job

### Step 1: Create Cron Job

In SQL Editor, run this SQL:

```sql
-- Schedule the cleanup job to run daily at 3 AM UTC
SELECT cron.schedule(
  'cleanup-expired-attachments',  -- Job name
  '0 3 * * *',                   -- Cron expression: 3 AM UTC daily
  $$
  SELECT
    extensions.http_post(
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
  $$
);
```

**Expected Result**: Should return a job ID (number)

### Step 2: Verify Job Was Scheduled

```sql
-- Check if the job was scheduled successfully
SELECT 
  jobid, 
  jobname, 
  schedule, 
  command, 
  active
FROM cron.job
WHERE jobname = 'cleanup-expired-attachments';
```

**Expected Result**: 
| jobid | jobname | schedule | active |
|-------|---------|----------|--------|
| (number) | cleanup-expired-attachments | 0 3 * * * | true |

---

## Part 5: Test the Setup

### Step 1: Create Test Data

Create an expired file for testing:

```sql
-- Mark a recent file as expired (for testing only)
UPDATE chat_messages
SET attachment_expires_at = NOW() - INTERVAL '1 hour'
WHERE id = (
  SELECT id 
  FROM chat_messages 
  WHERE attachment_path IS NOT NULL 
  LIMIT 1
);

-- Verify test data
SELECT 
  id,
  attachment_name,
  attachment_expires_at,
  attachment_expired
FROM chat_messages
WHERE attachment_expires_at < NOW()
  AND attachment_expired = false
LIMIT 5;
```

**Expected Result**: Should show at least 1 row with expired file

### Step 2: Manually Trigger Cleanup

```sql
-- Manually trigger the edge function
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

**Expected Result**: Should return a request ID (UUID or number)

### Step 3: Check Edge Function Logs

1. Go to **Edge Functions** → **cleanup-expired-attachments** → **Logs** tab
2. Look for the most recent execution
3. Should see logs like:
   ```
   Starting cleanup of expired attachments...
   Found 1 expired attachments in chat_messages
   Deleted 1 files from storage (chat_messages)
   Marked 1 rows as expired in chat_messages
   Cleanup complete: 1 files deleted, 1 rows marked as expired
   ```

### Step 4: Verify Cleanup Worked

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

**Expected Result**: 
- `attachment_expired = true`
- `attachment_path = NULL`

---

## Part 6: Verify in Flutter App

1. Open the Pathfinders app
2. Navigate to a message with the expired file
3. Should see **"File expired"** placeholder
4. Download button should be hidden or show error

---

## Troubleshooting

### Edge Function Returns 401 Unauthorized

**Check webhook secret exists**:

```sql
SELECT name, description
FROM vault.decrypted_secrets
WHERE name = 'push_webhook_secret';
```

If no rows returned, you need to create the secret in Supabase Dashboard → Project Settings → Vault.

### pg_cron Extension Not Found

**Error**: `relation "cron.job" does not exist`

**Solution**: Make sure you ran the extension creation SQL:
```sql
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA extensions;
```

### Edge Function Not Found

**Error**: 404 when calling the function URL

**Solution**: 
1. Check Edge Functions dashboard - is the function listed?
2. Try redeploying the function
3. Verify the URL matches your project ref

### No Files Being Cleaned Up

**Check for expired files**:
```sql
SELECT COUNT(*) 
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_path IS NOT NULL
  AND attachment_expires_at < NOW();
```

If count is 0, no files need cleanup yet.

---

## Monitoring Queries

Save these queries for regular monitoring:

### Check Cron Job Status

```sql
-- View last 10 runs
SELECT 
  jobid,
  runid,
  status,
  return_message,
  start_time,
  end_time,
  (end_time - start_time) AS duration
FROM cron.job_run_details
WHERE jobid = (
  SELECT jobid 
  FROM cron.job 
  WHERE jobname = 'cleanup-expired-attachments'
)
ORDER BY start_time DESC
LIMIT 10;
```

### Check Pending Cleanups

```sql
-- Count files awaiting cleanup
SELECT 
  'chat_messages' AS table_name,
  COUNT(*) AS expired_count
FROM chat_messages
WHERE attachment_expired = false
  AND attachment_path IS NOT NULL
  AND attachment_expires_at < NOW()

UNION ALL

SELECT 
  'direct_messages' AS table_name,
  COUNT(*) AS expired_count
FROM direct_messages
WHERE attachment_expired = false
  AND attachment_path IS NOT NULL
  AND attachment_expires_at < NOW();
```

### Check Storage Usage

```sql
-- Count active files
SELECT 
  COUNT(*) AS active_files,
  SUM(attachment_size) AS total_bytes,
  pg_size_pretty(SUM(attachment_size)::bigint) AS total_size
FROM chat_messages
WHERE attachment_path IS NOT NULL
  AND attachment_expired = false;
```

---

## Rollback (If Needed)

If you need to stop the cleanup job:

```sql
-- Unschedule the job
SELECT cron.unschedule('cleanup-expired-attachments');

-- Verify it's unscheduled
SELECT * 
FROM cron.job 
WHERE jobname = 'cleanup-expired-attachments';
-- Should return 0 rows
```

**To delete the edge function**:
1. Go to Edge Functions dashboard
2. Click on `cleanup-expired-attachments`
3. Click **"Delete function"**
4. Confirm deletion

---

## Summary Checklist

- [ ] Edge function `cleanup-expired-attachments` created
- [ ] Edge function code pasted and deployed
- [ ] `pg_cron` extension enabled
- [ ] `pg_net` extension enabled
- [ ] OpenDocument MIME types added (optional)
- [ ] Cron job scheduled (runs at 3 AM UTC daily)
- [ ] Manual test successful
- [ ] Edge function logs show success
- [ ] Test file marked as expired in database
- [ ] App shows "File expired" placeholder

---

## Next Steps

After successful deployment:

1. **Monitor for 24 hours**
   - Check cron job runs successfully at 3 AM UTC
   - Verify no errors in edge function logs
   - Ensure pending cleanup count stays low

2. **Document any issues**
   - Note any errors or warnings
   - Track cleanup performance metrics

3. **Set up alerts** (optional)
   - Alert if no successful run in 25 hours
   - Alert if pending cleanup count > 100

---

**Deployment Time**: ~15-20 minutes  
**Status**: Ready to deploy manually via Supabase Dashboard  
**Support**: See PHASE_3_TESTING_GUIDE.md for detailed troubleshooting
