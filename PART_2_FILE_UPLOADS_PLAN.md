# Part 2: File Uploads + 5-Day Auto-Cleanup Implementation Plan

## Overview
Implement secure file uploads with automatic 5-day expiration for both group chat and direct messages. Files up to 15 MB, stored in private `chat-attachments` bucket, cleaned up daily via edge function + pg_cron.

---

## Phase 1: Storage Infrastructure (Database + Bucket)

### 1.1 Storage Bucket Setup
**File**: Manual Supabase Console configuration
**Task**: Create and configure private storage bucket

**Steps**:
1. Create bucket `chat-attachments`:
   - Public: `false`
   - File size limit: `15728640` (15 MB)
   - Allowed MIME types (whitelist):
     ```
     application/pdf
     application/msword
     application/vnd.openxmlformats-officedocument.wordprocessingml.document
     application/vnd.ms-excel
     application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
     application/vnd.oasis.opendocument.text
     application/vnd.oasis.opendocument.spreadsheet
     text/plain
     text/csv
     application/zip
     application/x-zip-compressed
     image/jpeg
     image/png
     image/webp
     image/heic
     audio/mpeg
     audio/mp4
     audio/ogg
     video/mp4
     video/quicktime
     ```

**Verification**:
- [ ] Bucket created and private
- [ ] 15 MB limit enforced
- [ ] MIME type whitelist active

---

### 1.2 Database Schema Migration
**File**: `supabase/migrations/20261201000001_chat_attachments.sql`
**Task**: Add attachment columns to `chat_messages` and `direct_messages`

**Schema Changes**:
```sql
-- Add attachment fields to chat_messages (group chat)
alter table public.chat_messages
  add column attachment_path text,
  add column attachment_name text,
  add column attachment_size bigint,
  add column attachment_mime text,
  add column attachment_expires_at timestamptz,
  add column attachment_expired boolean not null default false;

-- Add attachment fields to direct_messages (DMs)
alter table public.direct_messages
  add column attachment_path text,
  add column attachment_name text,
  add column attachment_size bigint,
  add column attachment_mime text,
  add column attachment_expires_at timestamptz,
  add column attachment_expired boolean not null default false;

-- Index for fast cleanup queries
create index chat_messages_attachment_expires_idx
  on public.chat_messages (attachment_expires_at)
  where attachment_expired = false and attachment_path is not null;

create index direct_messages_attachment_expires_idx
  on public.direct_messages (attachment_expires_at)
  where attachment_expired = false and attachment_path is not null;

-- Comments
comment on column public.chat_messages.attachment_path is 
  'Storage path: group/{circle_id}/{sender_id}/{uuid}_{name}';
comment on column public.chat_messages.attachment_expires_at is 
  'Auto-delete timestamp: now() + 5 days';
comment on column public.direct_messages.attachment_path is 
  'Storage path: dm/{thread_id}/{sender_id}/{uuid}_{name}';
```

**Verification**:
- [ ] Columns added to both tables
- [ ] Indexes created successfully
- [ ] Partial indexes working (test query performance)

---

### 1.3 Storage RLS Policies
**File**: `supabase/migrations/20261201000002_chat_attachments_rls.sql`
**Task**: Secure file access with Row Level Security

**Policies**:
```sql
-- SELECT: View files from your circles or DM threads
create policy "View chat attachments"
  on storage.objects for select
  using (
    bucket_id = 'chat-attachments'
    and (
      -- Group chat: member of circle
      (
        (storage.foldername(name))[1] = 'group'
        and public.is_circle_member((storage.foldername(name))[2]::uuid)
      )
      -- DM: participant in thread
      or (
        (storage.foldername(name))[1] = 'dm'
        and exists (
          select 1 from public.direct_threads
          where id::text = (storage.foldername(name))[2]
            and auth.uid() in (user_a, user_b)
        )
      )
    )
  );

-- INSERT: Upload to your circles/threads with correct path
create policy "Upload chat attachments"
  on storage.objects for insert
  with check (
    bucket_id = 'chat-attachments'
    and (storage.foldername(name))[3] = auth.uid()::text
    and (
      -- Group chat: member of circle, correct folder structure
      (
        (storage.foldername(name))[1] = 'group'
        and public.is_circle_member((storage.foldername(name))[2]::uuid)
      )
      -- DM: participant in thread, correct folder structure
      or (
        (storage.foldername(name))[1] = 'dm'
        and exists (
          select 1 from public.direct_threads
          where id::text = (storage.foldername(name))[2]
            and auth.uid() in (user_a, user_b)
        )
      )
    )
  );

-- DELETE: Only delete your own uploads (for rollback if message insert fails)
create policy "Delete own chat attachments"
  on storage.objects for delete
  using (
    bucket_id = 'chat-attachments'
    and owner_id = auth.uid()::text
  );
```

**Verification**:
- [ ] Upload with correct path: ✅ Allow
- [ ] Upload with wrong sender_id: ❌ Deny
- [ ] Download from own circle: ✅ Allow
- [ ] Download from other circle: ❌ Deny
- [ ] Delete own file: ✅ Allow
- [ ] Delete other's file: ❌ Deny

---

## Phase 2: Flutter Client Implementation

### 2.1 Add Required Packages
**File**: `pubspec.yaml`
**Task**: Add file picker and opener packages

**Dependencies**:
```yaml
dependencies:
  file_picker: ^8.0.0  # Cross-platform file picker
  open_filex: ^4.4.0   # Open files with native viewer
  path_provider: ^2.1.0  # Already present, but declare explicitly
  # Optional: flutter_image_compress for >15MB image downscaling
```

**Verification**:
- [ ] `flutter pub get` succeeds
- [ ] No version conflicts

---

### 2.2 Create AttachmentBubble Widget
**File**: `lib/features/chat/presentation/widgets/attachment_bubble.dart`
**Task**: Shared bubble for file attachments (PDF, docs, images, etc.)

**Features**:
- File type icon (by MIME or extension)
- File name + formatted size (e.g., "2.4 MB")
- "Expires in Xd" or "Expires today" label
- "File expired" placeholder if past expiration
- Download button → temp storage → open with native viewer
- Quote/reply support

**Widget Structure**:
```dart
class AttachmentBubble extends StatelessWidget {
  final ChatMessage message;
  final Color bubbleColor;
  final Color textColor;
  final Color mutedColor;
  final Widget? quote;
  final bool isMine;
  
  // Shows icon, name, size, expiry, download button
}

class _FileTypeIcon extends StatelessWidget {
  // Returns icon based on MIME type
  // PDF, Word, Excel, Image, Audio, Video, Archive, Generic
}

class _ExpiredPlaceholder extends StatelessWidget {
  // Muted "File expired" message
}
```

**Verification**:
- [ ] Renders correctly in light/dark mode
- [ ] Download button functional
- [ ] Expired files show placeholder
- [ ] File opens in native viewer after download

---

### 2.3 Update ChatComposer with Attach Button
**File**: `lib/features/chat/presentation/widgets/chat_composer.dart`
**Task**: Add file attachment button to composer

**Changes**:
1. Add `onAttachFile` callback parameter
2. Add `showAttachButton` bool parameter (default: true)
3. Add `_BarAction` for attach button:
   ```dart
   _BarAction(
     icon: Icons.attach_file_rounded,
     tooltip: 'Attach file',
     onPressed: sending || sharing ? null : onAttachFile,
   )
   ```
4. Place between location and GIF buttons
5. Collapse while typing (like GIF/poll)

**Verification**:
- [ ] Button appears in composer
- [ ] Button disabled while sending/sharing
- [ ] Button collapses when text is entered
- [ ] Callback fires on tap

---

### 2.4 Implement File Upload Logic
**File**: `lib/features/chat/domain/chat_repository.dart` (or new `attachment_repository.dart`)
**Task**: Upload file to storage, insert message row

**Flow**:
```dart
Future<String?> uploadAttachment({
  required String circleId,
  required String senderId,
  required Uint8List fileBytes,
  required String fileName,
  required String mimeType,
  bool isDirectMessage = false,
  String? threadId,
}) async {
  // 1. Validate file size (15 MB max)
  if (fileBytes.length > 15 * 1024 * 1024) {
    throw AttachmentTooLargeException();
  }
  
  // 2. Compress images if >15MB or >4MB (optional optimization)
  //    Use flutter_image_compress if MIME is image/*
  
  // 3. Generate UUID + sanitized filename
  final uuid = Uuid().v4();
  final sanitized = _sanitizeFilename(fileName);
  final path = isDirectMessage
    ? 'dm/$threadId/$senderId/${uuid}_$sanitized'
    : 'group/$circleId/$senderId/${uuid}_$sanitized';
  
  // 4. Upload to storage
  await supabase.storage
    .from('chat-attachments')
    .uploadBinary(path, fileBytes);
  
  // 5. Return path for message insert
  return path;
}

// Separate method to insert message with attachment
Future<void> sendFileMessage({
  required String circleId,
  required String senderId,
  required String attachmentPath,
  required String attachmentName,
  required int attachmentSize,
  required String attachmentMime,
  String? replyToId,
}) async {
  await supabase.from('chat_messages').insert({
    'circle_id': circleId,
    'sender_id': senderId,
    'kind': 'file',
    'attachment_path': attachmentPath,
    'attachment_name': attachmentName,
    'attachment_size': attachmentSize,
    'attachment_mime': attachmentMime,
    'attachment_expires_at': DateTime.now().add(Duration(days: 5)).toIso8601String(),
    'reply_to_id': replyToId,
  });
}
```

**Error Handling**:
- File too large → SnackBar error
- Upload failed → Delete storage file (rollback), show error
- Insert failed → Delete storage file (rollback), show error
- Network error → Retry with exponential backoff

**Verification**:
- [ ] Small file uploads successfully
- [ ] 15 MB file uploads successfully
- [ ] 16 MB file rejected with error
- [ ] Image >4MB compressed before upload
- [ ] Failed insert deletes storage file
- [ ] Path format correct (group/circle/sender/uuid_name)

---

### 2.5 Add File Picker UI
**File**: `lib/features/chat/presentation/chat_tab.dart` and `direct_chat_screen.dart`
**Task**: Wire up attach button to file picker

**Implementation**:
```dart
Future<void> _attachFile() async {
  final result = await FilePicker.platform.pickFiles(
    withData: true,  // Load bytes
    withReadStream: false,
  );
  
  if (result == null || result.files.isEmpty) return;
  
  final file = result.files.first;
  final bytes = file.bytes;
  final name = file.name;
  final mime = lookupMimeType(name) ?? 'application/octet-stream';
  
  if (bytes == null) {
    // Show error
    return;
  }
  
  // Validate size
  if (bytes.length > 15 * 1024 * 1024) {
    // Show "File too large (max 15 MB)" error
    return;
  }
  
  setState(() => _sending = true);
  
  try {
    // Upload
    final path = await ref.read(chatRepositoryProvider(circleId))
      .uploadAttachment(
        circleId: circleId,
        senderId: currentUserId,
        fileBytes: bytes,
        fileName: name,
        mimeType: mime,
      );
    
    // Send message
    await ref.read(chatRepositoryProvider(circleId))
      .sendFileMessage(
        circleId: circleId,
        senderId: currentUserId,
        attachmentPath: path,
        attachmentName: name,
        attachmentSize: bytes.length,
        attachmentMime: mime,
        replyToId: _replyTo?.id,
      );
    
    setState(() {
      _sending = false;
      _replyTo = null;
    });
  } catch (e) {
    setState(() => _sending = false);
    // Show error SnackBar
  }
}
```

**Verification**:
- [ ] File picker opens on button tap
- [ ] Selected file uploads and appears in chat
- [ ] Loading indicator shows during upload
- [ ] Error handling works (too large, network failure)
- [ ] Reply-to context preserved

---

### 2.6 Implement File Download & Open
**File**: `lib/features/chat/domain/chat_repository.dart` or new `attachment_service.dart`
**Task**: Download file to temp storage, open with native viewer

**Implementation**:
```dart
Future<void> downloadAndOpenAttachment(ChatMessage message) async {
  final path = message.attachmentPath;
  final name = message.attachmentName;
  if (path == null || name == null) return;
  
  // 1. Check if expired
  if (message.attachmentExpired ||
      (message.attachmentExpiresAt?.isBefore(DateTime.now()) ?? false)) {
    // Show "File expired" error
    return;
  }
  
  // 2. Get temp directory
  final tempDir = await getTemporaryDirectory();
  final localPath = '${tempDir.path}/$name';
  
  // 3. Check if already downloaded
  final localFile = File(localPath);
  if (!await localFile.exists()) {
    // Download with signed URL (5 min expiry)
    final signedUrl = await supabase.storage
      .from('chat-attachments')
      .createSignedUrl(path, 300);  // 5 minutes
    
    // Fetch and save
    final response = await http.get(Uri.parse(signedUrl));
    await localFile.writeAsBytes(response.bodyBytes);
  }
  
  // 4. Open with native viewer
  await OpenFilex.open(localPath);
}
```

**Caching Strategy**:
- Files stay in temp directory until OS clears them
- No manual cache management (rely on OS)
- Re-download if missing (signed URL regenerated)

**Verification**:
- [ ] Tapping file downloads and opens
- [ ] Second tap opens cached file (no re-download)
- [ ] PDF opens in PDF viewer
- [ ] Image opens in gallery
- [ ] Video opens in video player
- [ ] Expired file shows error, doesn't download

---

### 2.7 Update Message Rendering
**File**: `lib/features/chat/presentation/chat_tab.dart`
**Task**: Add `file` kind to message rendering switch

**Changes**:
```dart
final bubble = switch (message.kind) {
  ChatMessageKind.file => AttachmentBubble(
    message: message,
    bubbleColor: bubbleColor,
    textColor: textColor,
    mutedColor: mutedColor,
    quote: quote,
    isMine: isMine,
  ),
  ChatMessageKind.locationShare => LocationBubble(...),
  // ... rest
};
```

**Also Update**:
- `chat_notification_body()` to handle `file` kind (show "📎 Sent a file" or "📎 filename")
- Edge function `preview()` already updated in Part 1

**Verification**:
- [ ] File messages render as AttachmentBubble
- [ ] Notifications show "📎 filename.pdf"
- [ ] Quote preview shows file name

---

## Phase 3: Automatic Cleanup (Edge Function + Cron)

### 3.1 Create Cleanup Edge Function
**File**: `supabase/functions/cleanup-expired-attachments/index.ts`
**Task**: Daily job to delete expired files from storage and mark rows

**Implementation**:
```typescript
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BATCH_SIZE = 100;

serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  // Verify secret
  const secret = await readSecret("push_webhook_secret");
  if (!secret || req.headers.get("Authorization") !== `Bearer ${secret}`) {
    return Response.json({ error: "unauthorized" }, { status: 401 });
  }

  const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);
  
  let totalDeleted = 0;
  let totalMarked = 0;

  // Cleanup chat_messages
  const { chatDeleted, chatMarked } = await cleanupTable(
    supabase,
    "chat_messages"
  );
  totalDeleted += chatDeleted;
  totalMarked += chatMarked;

  // Cleanup direct_messages
  const { dmDeleted, dmMarked } = await cleanupTable(
    supabase,
    "direct_messages"
  );
  totalDeleted += dmDeleted;
  totalMarked += dmMarked;

  return Response.json({
    success: true,
    files_deleted: totalDeleted,
    rows_marked: totalMarked,
  });
});

async function cleanupTable(supabase, table: string) {
  let deleted = 0;
  let marked = 0;

  while (true) {
    // Fetch batch of expired files
    const { data: expired, error } = await supabase
      .from(table)
      .select("id, attachment_path")
      .eq("attachment_expired", false)
      .not("attachment_path", "is", null)
      .lte("attachment_expires_at", new Date().toISOString())
      .limit(BATCH_SIZE);

    if (error || !expired || expired.length === 0) break;

    const paths = expired.map((row) => row.attachment_path);

    // Delete from storage (use remove, NOT SQL DELETE)
    const { error: storageError } = await supabase.storage
      .from("chat-attachments")
      .remove(paths);

    if (storageError) {
      console.error(`Storage delete error: ${storageError.message}`);
    } else {
      deleted += paths.length;
    }

    // Mark rows as expired (clear path to save space)
    const ids = expired.map((row) => row.id);
    const { error: updateError } = await supabase
      .from(table)
      .update({
        attachment_expired: true,
        attachment_path: null,
      })
      .in("id", ids);

    if (updateError) {
      console.error(`Row update error: ${updateError.message}`);
    } else {
      marked += ids.length;
    }

    if (expired.length < BATCH_SIZE) break;
  }

  return { deleted, marked };
}

async function readSecret(name: string): Promise<string | null> {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/read_push_secret`, {
    method: "POST",
    headers: {
      apikey: SERVICE_ROLE_KEY,
      Authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ p_name: name }),
  });
  return response.ok ? await response.json() : null;
}
```

**Error Handling**:
- Storage delete fails → Log error, continue (mark rows anyway)
- Batch query fails → Abort, return error response
- Large batches → Process in chunks of 100

**Verification**:
- [ ] Manual invoke deletes expired files
- [ ] Rows marked as expired after deletion
- [ ] Batch processing works for >100 files
- [ ] Error logging functional

---

### 3.2 Enable pg_cron Extension
**File**: `supabase/migrations/20261201000003_enable_pg_cron.sql`
**Task**: Enable cron extension for scheduled jobs

**Migration**:
```sql
-- Enable pg_cron extension (requires superuser, done via Supabase CLI)
-- This is usually enabled by default on Supabase, but check:
select * from pg_extension where extname = 'pg_cron';

-- If not enabled, run via Supabase dashboard SQL editor with admin:
-- create extension if not exists pg_cron;

-- Verify pg_net is also enabled (for http_post)
select * from pg_extension where extname = 'pg_net';
```

**Verification**:
- [ ] `pg_cron` extension enabled
- [ ] `pg_net` extension enabled
- [ ] Can create cron jobs

---

### 3.3 Schedule Daily Cleanup Job
**File**: `supabase/migrations/20261201000004_schedule_attachment_cleanup.sql`
**Task**: Schedule edge function to run daily at 3 AM UTC

**Migration**:
```sql
-- Schedule daily cleanup at 3 AM UTC
select cron.schedule(
  'cleanup-expired-attachments',  -- Job name
  '0 3 * * *',                   -- Cron expression (3 AM UTC daily)
  $$
  select net.http_post(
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
    timeout_milliseconds := 30000
  );
  $$
);

-- View scheduled jobs
select * from cron.job where jobname = 'cleanup-expired-attachments';

-- View job run history
select * from cron.job_run_details
where jobid = (select jobid from cron.job where jobname = 'cleanup-expired-attachments')
order by start_time desc
limit 10;
```

**Verification**:
- [ ] Job appears in `cron.job` table
- [ ] Manual trigger works: `select cron.schedule('test-cleanup-now', '* * * * *', ...)`
- [ ] Check `cron.job_run_details` for successful runs
- [ ] Edge function logs show execution

---

## Phase 4: Testing & Polish

### 4.1 Integration Testing
**Task**: Verify complete upload → expire → cleanup flow

**Test Scenarios**:
1. **Upload small file (< 1 MB)**:
   - [ ] Uploads successfully
   - [ ] Appears in chat with correct icon/name/size
   - [ ] Download works
   - [ ] Expires in 5 days (check `attachment_expires_at`)

2. **Upload large file (14 MB)**:
   - [ ] Uploads successfully
   - [ ] Loading indicator shows progress
   - [ ] File accessible after upload

3. **Upload too-large file (16 MB)**:
   - [ ] Rejected with clear error message
   - [ ] No storage file created

4. **Upload image > 4 MB**:
   - [ ] Compressed before upload (if implemented)
   - [ ] Still looks good after compression

5. **Expiration flow**:
   - [ ] File shows "Expires in 5d" label
   - [ ] Label updates: "4d", "3d", "2d", "1d", "today"
   - [ ] After expiration, shows "File expired" placeholder
   - [ ] Expired file cannot be downloaded

6. **Cleanup job**:
   - [ ] Run job manually (via SQL or edge function)
   - [ ] Expired files deleted from storage
   - [ ] Database rows marked as expired
   - [ ] Non-expired files untouched

7. **RLS security**:
   - [ ] User A uploads to Circle 1
   - [ ] User B (not in Circle 1) cannot download
   - [ ] User C (in Circle 1) can download
   - [ ] User A can delete own file (if upload fails)
   - [ ] User B cannot delete A's file

8. **Error handling**:
   - [ ] Network error during upload → Clean retry
   - [ ] Storage full → Clear error message
   - [ ] Database insert fails → Storage file deleted

---

### 4.2 UI/UX Polish
**Task**: Improve file attachment experience

**Enhancements**:
1. **Upload progress indicator**:
   - Show percentage during upload
   - Animated progress bar in bubble (if large file)

2. **File type icons**:
   - PDF: `Icons.picture_as_pdf`
   - Word: `Icons.description`
   - Excel: `Icons.table_chart`
   - Image: `Icons.image`
   - Audio: `Icons.audiotrack`
   - Video: `Icons.videocam`
   - Archive: `Icons.folder_zip`
   - Generic: `Icons.insert_drive_file`

3. **Expiry countdown**:
   - Color code: Green (5-3d), Yellow (2-1d), Red (today)
   - Tooltip with exact expiry time

4. **Download cache indicator**:
   - "Downloaded" badge or checkmark if cached
   - Re-download button if needed

5. **Accessibility**:
   - Semantic labels: "Attachment: filename.pdf, 2.4 megabytes, expires in 3 days"
   - VoiceOver support for download button

6. **Image preview**:
   - For image attachments, show thumbnail in bubble
   - Tap to view full-size

---

### 4.3 Performance Optimization
**Task**: Ensure smooth performance with many files

**Optimizations**:
1. **Lazy loading**:
   - Don't fetch file metadata until scrolled into view
   - Use `ListView.builder` with caching

2. **Download queue**:
   - Limit concurrent downloads (3 max)
   - Queue additional requests

3. **Compression**:
   - For images >4 MB, downscale before upload
   - Use `flutter_image_compress` with quality: 85

4. **Cleanup performance**:
   - Batch size: 100 files per iteration
   - Timeout: 30 seconds max
   - Log metrics: files/second deleted

5. **Index usage**:
   - Verify partial indexes used in cleanup queries
   - `EXPLAIN ANALYZE` on expiration query

---

## Phase 5: Documentation & Deployment

### 5.1 Update Domain Models
**File**: `lib/features/chat/domain/chat_message.dart`
**Task**: Add attachment fields to ChatMessage model

**Changes**:
```dart
class ChatMessage {
  // ... existing fields
  
  final String? attachmentPath;
  final String? attachmentName;
  final int? attachmentSize;
  final String? attachmentMime;
  final DateTime? attachmentExpiresAt;
  final bool attachmentExpired;
  
  // ... constructors, fromJson, toJson
  
  // Helper: format file size
  String get attachmentSizeFormatted {
    if (attachmentSize == null) return '';
    final kb = attachmentSize! / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }
  
  // Helper: days until expiration
  int? get daysUntilExpiration {
    if (attachmentExpiresAt == null) return null;
    return attachmentExpiresAt!.difference(DateTime.now()).inDays;
  }
}
```

---

### 5.2 Add ChatMessageKind.file
**File**: `lib/features/chat/domain/chat_message.dart`
**Task**: Add `file` to enum

**Changes**:
```dart
enum ChatMessageKind {
  text,
  locationShare,
  destinationUpdate,
  gif,
  poll,
  file,  // NEW
}
```

---

### 5.3 User Documentation
**File**: `docs/FILE_ATTACHMENTS.md` (new)
**Task**: Document file attachment feature for users/devs

**Content**:
- Supported file types
- 15 MB size limit
- 5-day expiration policy
- How to upload/download
- Security model (RLS)
- Cleanup schedule

---

### 5.4 Deployment Checklist
**Task**: Pre-deployment verification

**Steps**:
1. Database migrations:
   - [ ] All migrations applied
   - [ ] Indexes created
   - [ ] RLS policies active

2. Storage bucket:
   - [ ] `chat-attachments` bucket created
   - [ ] RLS policies applied
   - [ ] MIME whitelist configured

3. Edge functions:
   - [ ] `cleanup-expired-attachments` deployed
   - [ ] Secret configured (`push_webhook_secret`)
   - [ ] Manual test successful

4. Cron job:
   - [ ] Job scheduled (3 AM UTC)
   - [ ] First run logged
   - [ ] Monitoring enabled

5. Flutter app:
   - [ ] Dependencies added (`file_picker`, `open_filex`)
   - [ ] Code tested on iOS + Android
   - [ ] Error handling verified
   - [ ] Upload/download flows working

6. Testing:
   - [ ] Upload → Download → Expire → Cleanup full cycle tested
   - [ ] RLS security verified
   - [ ] Performance acceptable (10 files in view)

---

## Success Metrics

### Functional
- [ ] Files up to 15 MB upload successfully
- [ ] Files auto-expire after 5 days
- [ ] Cleanup job runs daily and deletes expired files
- [ ] RLS prevents unauthorized access
- [ ] Download and open works on iOS + Android

### Performance
- [ ] Upload: < 2s for 1 MB file
- [ ] Download: < 1s for cached file
- [ ] Cleanup: Processes 100 files in < 10s
- [ ] No UI jank when scrolling past file attachments

### Security
- [ ] Only circle members can download group files
- [ ] Only thread participants can download DM files
- [ ] Upload path enforced (sender_id match)
- [ ] Expired files cannot be downloaded
- [ ] MIME type whitelist prevents malicious uploads

---

## Timeline Estimate

| Phase | Tasks | Estimated Time |
|-------|-------|----------------|
| Phase 1: Infrastructure | 1.1-1.3 | 2-3 hours |
| Phase 2: Flutter Client | 2.1-2.7 | 6-8 hours |
| Phase 3: Cleanup | 3.1-3.3 | 2-3 hours |
| Phase 4: Testing | 4.1-4.3 | 3-4 hours |
| Phase 5: Docs & Deploy | 5.1-5.4 | 1-2 hours |
| **Total** | | **14-20 hours** |

---

## Risk Mitigation

### Risk 1: Storage Quota Exceeded
**Impact**: Users cannot upload files
**Mitigation**:
- Monitor storage usage via Supabase dashboard
- Set up alerts at 80% quota
- Aggressive cleanup (reduce to 3 days if needed)

### Risk 2: Cleanup Job Fails
**Impact**: Storage fills with expired files
**Mitigation**:
- Monitor `cron.job_run_details` for failures
- Alert on failed runs
- Manual cleanup procedure documented

### Risk 3: Large File Upload Stalls
**Impact**: Poor UX, timeout errors
**Mitigation**:
- Implement upload progress UI
- Chunk uploads for >10 MB files
- Timeout after 60s, allow retry

### Risk 4: RLS Policy Bugs
**Impact**: Unauthorized file access or upload failures
**Mitigation**:
- Extensive RLS testing before deploy
- Staged rollout (beta users first)
- Quick rollback procedure

---

## Post-Launch Monitoring

### Metrics to Track
1. **Upload success rate**: Target >95%
2. **Download success rate**: Target >98%
3. **Cleanup job success**: Target 100%
4. **Storage usage**: Monitor growth rate
5. **Average file size**: Track trends
6. **Expired files pending cleanup**: Should be near zero

### Alerts to Configure
1. Cleanup job failed
2. Storage >80% full
3. Upload error rate >10%
4. RLS policy violation attempts

---

## Future Enhancements (Out of Scope)

- **Image thumbnails**: Generate and store thumbnails for images
- **Video previews**: Show first frame as preview
- **Longer retention**: Premium users get 30-day retention
- **Bulk download**: Download all files from a thread as ZIP
- **Cloud backup**: Optional backup to user's Google Drive/iCloud
- **File search**: Search messages by filename or file type
- **Storage analytics**: Show user their storage usage

---

## Appendix: File Path Examples

### Group Chat
```
group/{circle_id}/{sender_id}/{uuid}_{filename}
group/f47ac10b-58cc-4372-a567-0e02b2c3d479/a1b2c3d4-e5f6-7890-abcd-ef1234567890/d9e8f7a6-b5c4-3d2e-1a0b-9c8d7e6f5a4b_report.pdf
```

### Direct Message
```
dm/{thread_id}/{sender_id}/{uuid}_{filename}
dm/abc12345-def6-7890-ghij-klmnopqrstuv/xyz98765-abc4-3210-defg-hijklmnopqrs/file123_photo.jpg
```

### Why This Structure?
- **Folder level 1** (`group`/`dm`): Quick RLS check
- **Folder level 2** (circle/thread ID): Membership verification
- **Folder level 3** (sender ID): Upload permission check
- **Filename** (UUID + original): Uniqueness + user-friendly

---

**Status**: 📋 **READY TO IMPLEMENT**

This plan provides a complete roadmap for Part 2. Each phase is broken into actionable tasks with verification steps. Follow the phases in order for smooth implementation.
