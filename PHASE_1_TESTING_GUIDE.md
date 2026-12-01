# Phase 1: Storage Infrastructure Testing Guide

This guide provides step-by-step instructions to verify that Phase 1 of the file uploads implementation is working correctly.

---

## Prerequisites

- Supabase CLI installed
- Access to Supabase project (local or remote)
- Database migrations applied

---

## Step 1: Run Verification Script

### Local Database

```powershell
cd "d:\Project\Flutter\pathfinders"

# Start local Supabase
supabase start

# Run verification script
supabase db execute -f supabase/migrations/20261201000002_phase1_verification.sql --local
```

### Remote Database

```powershell
cd "d:\Project\Flutter\pathfinders"

# Run against linked project
supabase db execute -f supabase/migrations/20261201000002_phase1_verification.sql --linked
```

### Expected Output

You should see output like:
```
========================================
Phase 1 Verification Script
========================================

1. Checking chat-attachments bucket...
✅ Bucket exists
✅ Bucket is private
✅ File size limit: 15 MB
✅ MIME type whitelist: 20 types
   ✓ Images supported
   ✓ PDF supported
   ✓ Video supported

2. Checking chat_messages table schema...
✅ All 6 attachment columns present
✅ Expiring attachments index exists
✅ File kind allowed in chat_messages

3. Checking direct_messages table schema...
✅ All 6 attachment columns present
✅ Expiring attachments index exists

4. Checking Storage RLS policies...
✅ All 3 storage policies present
   ✓ Policy: Read chat attachments in your circles or DMs (SELECT command)
   ✓ Policy: Upload chat attachments to your circles or DMs (INSERT command)
   ✓ Policy: Delete your own chat attachments (DELETE command)

5. Checking helper functions...
✅ Function public.is_circle_member exists
✅ Function public.shares_circle_with exists
✅ Function public.is_direct_thread_participant exists

========================================
Verification Complete
========================================
```

---

## Step 2: Manual Database Checks

### Check Bucket Configuration

```sql
-- View bucket details
select
  id,
  name,
  public,
  file_size_limit,
  array_length(allowed_mime_types, 1) as mime_count
from storage.buckets
where id = 'chat-attachments';
```

**Expected Result**:
| id | name | public | file_size_limit | mime_count |
|----|------|--------|----------------|-----------|
| chat-attachments | chat-attachments | false | 15728640 | 20-23 |

### Check MIME Types

```sql
-- View allowed MIME types
select unnest(allowed_mime_types) as mime_type
from storage.buckets
where id = 'chat-attachments'
order by mime_type;
```

**Expected Results** (should include):
- `application/pdf`
- `application/zip`
- `image/jpeg`
- `image/png`
- `image/webp`
- `video/mp4`
- And 14-17 more types

### Check chat_messages Schema

```sql
-- View attachment columns
select
  column_name,
  data_type,
  is_nullable,
  column_default
from information_schema.columns
where table_name = 'chat_messages'
  and column_name like 'attachment%'
order by ordinal_position;
```

**Expected Results**:
| column_name | data_type | is_nullable | column_default |
|-------------|-----------|-------------|----------------|
| attachment_path | text | YES | NULL |
| attachment_name | text | YES | NULL |
| attachment_size | bigint | YES | NULL |
| attachment_mime | text | YES | NULL |
| attachment_expires_at | timestamp with time zone | YES | NULL |
| attachment_expired | boolean | NO | false |

### Check Indexes

```sql
-- View attachment indexes
select
  schemaname,
  tablename,
  indexname,
  indexdef
from pg_indexes
where indexname like '%attachment%'
order by tablename, indexname;
```

**Expected Results**:
- `chat_messages_expiring_attachments_idx` on `chat_messages`
- `direct_messages_expiring_attachments_idx` on `direct_messages`

Both should be **partial indexes** with WHERE clause filtering for expired attachments.

### Check Storage Policies

```sql
-- View storage policies
select
  policyname,
  cmd as command,
  roles,
  qual as using_expression,
  with_check as check_expression
from pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and policyname like '%chat attachment%'
order by cmd, policyname;
```

**Expected Results**: 3 policies
- SELECT: "Read chat attachments in your circles or DMs"
- INSERT: "Upload chat attachments to your circles or DMs"
- DELETE: "Delete your own chat attachments"

---

## Step 3: Test Storage RLS (Requires Test Data)

This step requires at least two test users and one circle. If you don't have test data, skip to Phase 2.

### Setup Test Data

```sql
-- Create two test users (run as superuser or use Supabase Auth)
-- User A: in Circle 1
-- User B: in Circle 1
-- User C: not in Circle 1

-- Example circle_id: 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
-- Example user_a_id: 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
-- Example user_b_id: 'cccccccc-cccc-cccc-cccc-cccccccccccc'
-- Example user_c_id: 'dddddddd-dddd-dddd-dddd-dddddddddddd'
```

### Test Upload Permission (Positive Case)

**Goal**: User A should be able to upload to their own circle with correct path

```sql
-- Set session to User A
set local role authenticated;
set local request.jwt.claims.sub to 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

-- Try to insert a storage object
-- Path: group/{circle_id}/{user_a_id}/{uuid}_{filename}
insert into storage.objects (
  bucket_id,
  name,
  owner_id,
  metadata
)
values (
  'chat-attachments',
  'group/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/test_file.pdf',
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
  jsonb_build_object('mimetype', 'application/pdf', 'size', 1024)
);
```

**Expected**: ✅ Success (1 row inserted)

### Test Upload Permission (Negative Case - Wrong Sender)

**Goal**: User A should NOT be able to upload with User B's sender_id in path

```sql
-- Set session to User A
set local role authenticated;
set local request.jwt.claims.sub to 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

-- Try to insert with wrong sender_id
insert into storage.objects (
  bucket_id,
  name,
  owner_id,
  metadata
)
values (
  'chat-attachments',
  'group/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/cccccccc-cccc-cccc-cccc-cccccccccccc/fake_file.pdf',
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
  jsonb_build_object('mimetype', 'application/pdf', 'size', 1024)
);
```

**Expected**: ❌ Fail with RLS policy violation

### Test Read Permission (Positive Case)

**Goal**: User B (in same circle) should be able to view User A's file

```sql
-- Set session to User B
set local role authenticated;
set local request.jwt.claims.sub to 'cccccccc-cccc-cccc-cccc-cccccccccccc';

-- Try to select User A's file
select id, name, bucket_id, owner_id
from storage.objects
where bucket_id = 'chat-attachments'
  and name like 'group/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/%';
```

**Expected**: ✅ Success (shows User A's uploaded file)

### Test Read Permission (Negative Case)

**Goal**: User C (not in circle) should NOT see files from Circle 1

```sql
-- Set session to User C
set local role authenticated;
set local request.jwt.claims.sub to 'dddddddd-dddd-dddd-dddd-dddddddddddd';

-- Try to select files from Circle 1
select id, name, bucket_id, owner_id
from storage.objects
where bucket_id = 'chat-attachments'
  and name like 'group/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/%';
```

**Expected**: ✅ Success but returns 0 rows (RLS filters out)

### Test Delete Permission

**Goal**: Only owner can delete their own files

```sql
-- User A can delete own file
set local role authenticated;
set local request.jwt.claims.sub to 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

delete from storage.objects
where bucket_id = 'chat-attachments'
  and name = 'group/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/test_file.pdf';
-- Expected: ✅ Success (1 row deleted)

-- User B cannot delete User A's file
set local role authenticated;
set local request.jwt.claims.sub to 'cccccccc-cccc-cccc-cccc-cccccccccccc';

delete from storage.objects
where bucket_id = 'chat-attachments'
  and owner_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
-- Expected: ❌ Fail or 0 rows affected (RLS prevents)
```

---

## Step 4: Test Index Performance

### Test Expiration Query Performance

```sql
-- Enable query timing
\timing on

-- Test expiration query (used by cleanup job)
explain analyze
select id, attachment_path
from public.chat_messages
where attachment_expired = false
  and attachment_path is not null
  and attachment_expires_at <= now()
limit 100;
```

**Expected**: Query plan should show **Index Scan** using `chat_messages_expiring_attachments_idx` (not Seq Scan)

**Example Good Output**:
```
Index Scan using chat_messages_expiring_attachments_idx on chat_messages
  Filter: (attachment_expires_at <= now())
  Rows Removed by Filter: 0
Planning Time: 0.123 ms
Execution Time: 0.456 ms
```

### Test with Mock Data

If the table is empty, create mock expired attachments:

```sql
-- Insert test messages with expired attachments
insert into public.chat_messages (
  circle_id,
  sender_id,
  kind,
  attachment_path,
  attachment_name,
  attachment_size,
  attachment_mime,
  attachment_expires_at,
  attachment_expired
)
select
  (select id from public.circles limit 1),
  (select id from public.profiles limit 1),
  'file',
  'group/test-circle/test-user/' || gen_random_uuid()::text || '_test.pdf',
  'test_file_' || generate_series || '.pdf',
  1024,
  'application/pdf',
  now() - interval '1 day' * generate_series,
  false
from generate_series(1, 100);

-- Now test the query again
explain analyze
select id, attachment_path
from public.chat_messages
where attachment_expired = false
  and attachment_path is not null
  and attachment_expires_at <= now()
limit 100;

-- Clean up test data
delete from public.chat_messages
where attachment_name like 'test_file_%';
```

---

## Step 5: Verify Constraints

### Test File Size Constraint

```sql
-- Try to insert message with file > 15 MB (should fail)
insert into public.chat_messages (
  circle_id,
  sender_id,
  kind,
  attachment_path,
  attachment_name,
  attachment_size,
  attachment_mime,
  attachment_expires_at
)
values (
  (select id from public.circles limit 1),
  (select id from public.profiles limit 1),
  'file',
  'group/test-circle/test-user/test_large.pdf',
  'large_file.pdf',
  16777216,  -- 16 MB (exceeds limit)
  'application/pdf',
  now() + interval '5 days'
);
```

**Expected**: ❌ Error: `new row for relation "chat_messages" violates check constraint "chat_messages_attachment_size_check"`

### Test Filename Length Constraint

```sql
-- Try to insert message with file name > 255 chars (should fail)
insert into public.chat_messages (
  circle_id,
  sender_id,
  kind,
  attachment_path,
  attachment_name,
  attachment_size,
  attachment_mime,
  attachment_expires_at
)
values (
  (select id from public.circles limit 1),
  (select id from public.profiles limit 1),
  'file',
  'group/test-circle/test-user/test.pdf',
  repeat('a', 256) || '.pdf',  -- 260 chars (exceeds limit)
  1024,
  'application/pdf',
  now() + interval '5 days'
);
```

**Expected**: ❌ Error: `new row for relation "chat_messages" violates check constraint "chat_messages_attachment_name_check"`

### Test Path Format Constraint

```sql
-- Try to insert message with wrong path format (should fail)
insert into public.chat_messages (
  circle_id,
  sender_id,
  kind,
  attachment_path,
  attachment_name,
  attachment_size,
  attachment_mime,
  attachment_expires_at
)
values (
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid,
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid,
  'file',
  'wrong-path/format/test.pdf',  -- Invalid path
  'test.pdf',
  1024,
  'application/pdf',
  now() + interval '5 days'
);
```

**Expected**: ❌ Error: `new row for relation "chat_messages" violates check constraint "chat_messages_attachment_path_check"`

---

## Step 6: Checklist Summary

After completing all tests, verify these items:

### Infrastructure
- [ ] ✅ `chat-attachments` bucket exists
- [ ] ✅ Bucket is private (`public: false`)
- [ ] ✅ File size limit is 15 MB (15728640 bytes)
- [ ] ✅ MIME type whitelist configured (20+ types)

### Database Schema
- [ ] ✅ `chat_messages` has 6 attachment columns
- [ ] ✅ `direct_messages` has 6 attachment columns
- [ ] ✅ Both tables have expiring attachments indexes
- [ ] ✅ `file` kind allowed in both tables

### Storage RLS
- [ ] ✅ SELECT policy allows circle members to view files
- [ ] ✅ INSERT policy enforces correct path structure
- [ ] ✅ INSERT policy validates sender_id match
- [ ] ✅ DELETE policy allows owners to delete own files

### Constraints
- [ ] ✅ File size constraint enforces 15 MB limit
- [ ] ✅ Filename length constraint enforces 255 chars max
- [ ] ✅ Path format constraint validates structure
- [ ] ✅ Payload constraint requires all file fields

### Performance
- [ ] ✅ Expiration queries use index (not seq scan)
- [ ] ✅ Query execution time < 10ms for 100 rows

---

## Common Issues & Troubleshooting

### Issue: Bucket not found
**Solution**: Ensure migration `20261127120000_direct_messages_and_attachments.sql` has been applied:
```powershell
supabase db push
```

### Issue: RLS policies blocking legitimate uploads
**Solution**: Check that:
1. User is authenticated (not anonymous)
2. User is a member of the circle (check `circle_members` table)
3. Path matches format: `group/{circle_id}/{auth.uid()}/{filename}`

### Issue: Indexes not being used
**Solution**: 
1. Run `ANALYZE chat_messages;` to update statistics
2. Check that `attachment_expired = false` filter is included
3. Ensure PostgreSQL version supports partial indexes

### Issue: Verification script fails to run
**Solution**: Check that you have execute permissions:
```sql
grant usage on schema public to authenticated;
grant execute on all functions in schema public to authenticated;
```

---

## Next Steps

Once all Phase 1 tests pass, proceed to **Phase 2: Flutter Client Implementation**.

Phase 2 will include:
- File picker integration
- Upload/download logic
- UI components (AttachmentBubble, composer attach button)
- Error handling and progress indicators

---

## Rollback Procedure

If Phase 1 needs to be rolled back:

```sql
-- Remove storage policies
drop policy if exists "Read chat attachments in your circles or DMs" on storage.objects;
drop policy if exists "Upload chat attachments to your circles or DMs" on storage.objects;
drop policy if exists "Delete your own chat attachments" on storage.objects;

-- Remove bucket (WARNING: deletes all files)
delete from storage.buckets where id = 'chat-attachments';

-- Remove indexes
drop index if exists public.chat_messages_expiring_attachments_idx;
drop index if exists public.direct_messages_expiring_attachments_idx;

-- Remove columns from chat_messages
alter table public.chat_messages
  drop column if exists attachment_path,
  drop column if exists attachment_name,
  drop column if exists attachment_size,
  drop column if exists attachment_mime,
  drop column if exists attachment_expires_at,
  drop column if exists attachment_expired;

-- Remove columns from direct_messages
alter table public.direct_messages
  drop column if exists attachment_path,
  drop column if exists attachment_name,
  drop column if exists attachment_size,
  drop column if exists attachment_mime,
  drop column if exists attachment_expires_at,
  drop column if exists attachment_expired;

-- Revert chat_messages kind check
alter table public.chat_messages
  drop constraint if exists chat_messages_kind_check,
  add constraint chat_messages_kind_check
    check (kind in ('text', 'location_share', 'destination_update', 'gif', 'poll'));
```

**⚠️ WARNING**: This will permanently delete all uploaded files and remove attachment data from messages.
