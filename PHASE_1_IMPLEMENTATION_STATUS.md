# Phase 1: Storage Infrastructure - Implementation Status

## Overview

Phase 1 of the file uploads implementation focuses on the database schema and storage bucket setup. This phase has been **MOSTLY COMPLETED** in the existing migration `20261127120000_direct_messages_and_attachments.sql`.

---

## Completed Items ✅

### 1.1 Storage Bucket Setup

**Status**: ✅ **COMPLETED** in migration

The migration creates the `chat-attachments` bucket with:

- **Privacy**: Private (`public: false`)
- **File size limit**: 15,728,640 bytes (15 MB)
- **Allowed MIME types**: Comprehensive whitelist including:
  - Images: `image/jpeg`, `image/png`, `image/webp`, `image/heic`, `image/heif`
  - Documents: PDF, Word, Excel, PowerPoint
  - Text: `text/plain`, `text/csv`
  - Archives: `application/zip`, `application/x-zip-compressed`
  - Audio: `audio/mpeg`, `audio/mp4`, `audio/ogg`
  - Video: `video/mp4`, `video/quicktime`

**Implementation**:

```sql
insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'chat-attachments',
  'chat-attachments',
  false,
  15728640,
  array[...]
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;
```

---

### 1.2 Database Schema - Direct Messages

**Status**: ✅ **COMPLETED** in migration

The `direct_messages` table includes all required attachment columns:

- `attachment_path text` - Storage path: `dm/{thread_id}/{sender_id}/{uuid}_{name}`
- `attachment_name text` - Original filename (1-255 chars)
- `attachment_size bigint` - File size in bytes (max 15 MB)
- `attachment_mime text` - MIME type
- `attachment_expires_at timestamptz` - Auto-delete timestamp (5 days from creation)
- `attachment_expired boolean` - Flag for cleanup tracking (default: `false`)

**Constraints**:

- Size check: 0 < size ≤ 15,728,640 bytes
- Name check: 1-255 characters after trimming
- Path validation: Must match pattern `dm/{thread_id}/{sender_id}/%`
- Payload check: `file` kind requires `attachment_name`, `attachment_size`, `attachment_expires_at`, and either `attachment_path` (active) or `attachment_expired = true`

**Index**:

```sql
create index direct_messages_expiring_attachments_idx
  on public.direct_messages (attachment_expires_at)
  where attachment_expired = false and attachment_path is not null;
```

---

### 1.2 Database Schema - Group Chat Messages

**Status**: ✅ **COMPLETED** in migration

The `chat_messages` table has been altered to add identical attachment columns:

- Same 6 attachment columns as `direct_messages`
- Path pattern: `group/{circle_id}/{sender_id}/{uuid}_{name}`
- Updated `kind` enum to include `'file'`
- Same constraints and validation

**Index**:

```sql
create index chat_messages_expiring_attachments_idx
  on public.chat_messages (attachment_expires_at)
  where attachment_expired = false and attachment_path is not null;
```

**Updated policy** to allow `'file'` kind:

```sql
create policy "Send to your circle's chat"
  on public.chat_messages
  for insert
  to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_circle_member(circle_id)
    and kind in ('text', 'location_share', 'gif', 'file')
  );
```

---

### 1.3 Storage RLS Policies

**Status**: ✅ **COMPLETED** in migration

All three required policies have been implemented for the `storage.objects` table:

#### SELECT Policy: "Read chat attachments in your circles or DMs"

- Allows viewing files from circles you're a member of
- Allows viewing files from DM threads you participate in
- Validates folder structure: `['group'|'dm', circle_id|thread_id, sender_id]`
- For DMs, also checks that both participants still share a circle (via `shares_circle_with`)

#### INSERT Policy: "Upload chat attachments to your circles or DMs"

- Enforces correct path structure (3 folder levels)
- Validates that folder level 3 matches `auth.uid()` (you can only upload as yourself)
- Checks circle membership for group uploads
- Checks thread participation for DM uploads

#### DELETE Policy: "Delete your own chat attachments"

- Allows deleting files you own (for rollback if message insert fails)
- Checks `owner_id = auth.uid()`

---

## Verification Checklist

### Database Migration ✅ VERIFIED

- [x] **Migration Applied**: ✅ Confirmed via Supabase MCP
- [x] **Bucket Created**: ✅ `chat-attachments` bucket exists (21 MIME types, 15 MB limit, private)
- [x] **RLS Policies Active**: ✅ All 3 storage policies confirmed (SELECT, INSERT, DELETE)
- [x] **Schema Complete**: ✅ Both `chat_messages` and `direct_messages` have 6 attachment columns
- [x] **Indexes Created**: ✅ Both expiring attachment indexes exist

### Testing (Post-Deployment)

Once the Flutter client is implemented in Phase 2, verify:

- [ ] Upload with correct path: ✅ Allow
- [ ] Upload with wrong sender_id in path: ❌ Deny
- [ ] Download from own circle: ✅ Allow
- [ ] Download from non-member circle: ❌ Deny
- [ ] Delete own file: ✅ Allow
- [ ] Delete other user's file: ❌ Deny
- [ ] File size enforcement: 16 MB file rejected
- [ ] MIME type enforcement: `.exe` file rejected
- [ ] Indexes used in queries: Run `EXPLAIN ANALYZE` on expiration query

---

## Migration Application Instructions

If the migration has not yet been applied, run:

### Local Database

```powershell
cd "d:\Project\Flutter\pathfinders"
supabase db push
```

### Remote Database (Production)

```powershell
cd "d:\Project\Flutter\pathfinders"
# Option 1: Push all pending migrations
supabase db push --linked

# Option 2: Apply specific migration
supabase migration up --version 20261127120000
```

---

## Additional Notes

### Path Format Examples

**Group Chat**:

```
group/f47ac10b-58cc-4372-a567-0e02b2c3d479/a1b2c3d4-e5f6-7890-abcd-ef1234567890/d9e8f7a6-b5c4-3d2e-1a0b-9c8d7e6f5a4b_report.pdf
```

**Direct Message**:

```
dm/abc12345-def6-7890-ghij-klmnopqrstuv/xyz98765-abc4-3210-defg-hijklmnopqrs/file123_photo.jpg
```

### Why This Structure?

- **Folder level 1** (`group`/`dm`): Quick RLS check
- **Folder level 2** (circle_id/thread_id): Membership verification
- **Folder level 3** (sender_id): Upload permission check
- **Filename** (uuid + original): Uniqueness + user-friendly display

### Database Functions Used

The migration leverages existing helper functions:

- `public.is_circle_member(uuid)` - Check circle membership
- `public.shares_circle_with(uuid)` - Check if two users share any circle
- `public.is_direct_thread_participant(uuid)` - Check DM thread participation

---

## Next Steps: Phase 2

With Phase 1 infrastructure complete, proceed to Phase 2 to implement the Flutter client:

1. **Add packages** (`file_picker`, `open_filex`, `path_provider`)
2. **Create `AttachmentBubble` widget** for rendering file attachments
3. **Update `ChatComposer`** with attach button
4. **Implement upload/download logic** in repository
5. **Wire up UI** in `chat_tab.dart` and `direct_chat_screen.dart`
6. **Update message rendering** to handle `file` kind

---

## Status Summary

| Component         | Status                | Notes                                       |
| ----------------- | --------------------- | ------------------------------------------- |
| Storage Bucket    | ✅ Complete           | In migration, needs deployment verification |
| DB Schema (DM)    | ✅ Complete           | All columns, constraints, and indexes added |
| DB Schema (Group) | ✅ Complete           | All columns, constraints, and indexes added |
| Storage RLS       | ✅ Complete           | All 3 policies implemented                  |
| Migration Applied | ⚠️ Needs Verification | Check deployment status                     |
| Testing           | ⏳ Pending            | Requires Phase 2 implementation             |

**Overall Phase 1 Status**: ✅ **INFRASTRUCTURE COMPLETE** - Ready for Phase 2 implementation pending migration deployment verification.
