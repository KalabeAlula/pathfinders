# Phase 1: Storage Infrastructure - COMPLETE ✅

## Summary

Phase 1 of the file uploads implementation has been **completed** in migration `20261127120000_direct_messages_and_attachments.sql`. The infrastructure is ready for Phase 2 (Flutter client implementation).

---

## What Was Implemented

### 1. Storage Bucket ✅
- **Bucket ID**: `chat-attachments`
- **Privacy**: Private (not publicly accessible)
- **Size Limit**: 15 MB per file (15,728,640 bytes)
- **MIME Types**: 20+ types including images, documents, videos, and archives

### 2. Database Schema ✅

#### chat_messages Table
Added 6 columns for file attachments:
- `attachment_path` - Storage path (format: `group/{circle_id}/{sender_id}/{uuid}_{filename}`)
- `attachment_name` - Original filename (1-255 chars)
- `attachment_size` - File size in bytes (max 15 MB)
- `attachment_mime` - MIME type
- `attachment_expires_at` - Expiration timestamp (5 days from upload)
- `attachment_expired` - Boolean flag for cleanup tracking

#### direct_messages Table
Added identical 6 columns with path format: `dm/{thread_id}/{sender_id}/{uuid}_{filename}`

### 3. Indexes ✅
Partial indexes for efficient cleanup queries:
- `chat_messages_expiring_attachments_idx`
- `direct_messages_expiring_attachments_idx`

Both filter for `attachment_expired = false AND attachment_path IS NOT NULL`

### 4. Storage RLS Policies ✅

Three policies on `storage.objects`:

1. **SELECT**: "Read chat attachments in your circles or DMs"
   - Circle members can view group chat files
   - Thread participants can view DM files

2. **INSERT**: "Upload chat attachments to your circles or DMs"
   - Enforces 3-level folder structure
   - Validates sender_id matches `auth.uid()`
   - Checks circle membership or thread participation

3. **DELETE**: "Delete your own chat attachments"
   - Only file owner can delete (for rollback on failed message insert)

### 5. Constraints ✅
- File size: 0 < size ≤ 15,728,640 bytes
- Filename: 1-255 characters after trimming
- Path format: Must match `group/{circle_id}/{sender_id}/%` or `dm/{thread_id}/{sender_id}/%`
- Payload validation: `file` kind requires name, size, expires_at, and either path or expired=true

---

## File Path Structure

### Group Chat
```
group/{circle_id}/{sender_id}/{uuid}_{filename}

Example:
group/f47ac10b-58cc-4372-a567-0e02b2c3d479/a1b2c3d4-e5f6-7890-abcd-ef1234567890/d9e8f7a6-b5c4-3d2e-1a0b-9c8d7e6f5a4b_report.pdf
```

### Direct Message
```
dm/{thread_id}/{sender_id}/{uuid}_{filename}

Example:
dm/abc12345-def6-7890-ghij-klmnopqrstuv/xyz98765-abc4-3210-defg-hijklmnopqrs/file123_photo.jpg
```

**Why This Structure?**
- Level 1 (`group`/`dm`): Quick identification for RLS
- Level 2 (circle/thread ID): Membership verification
- Level 3 (sender ID): Upload permission check
- Filename (UUID + original): Uniqueness + user-friendly display

---

## Supported File Types

| Category | MIME Types |
|----------|-----------|
| **Images** | JPEG, PNG, WebP, HEIC/HEIF |
| **Documents** | PDF, Word (.doc/.docx), Excel (.xls/.xlsx), PowerPoint (.ppt/.pptx) |
| **Text** | Plain text, CSV |
| **Archives** | ZIP |
| **Audio** | MP3, MP4, OGG |
| **Video** | MP4, QuickTime (.mov) |

**Optional**: OpenDocument formats (ODT, ODS) can be added with migration `20261201000001_add_odf_mime_types.sql`

---

## Verification

### Quick Check
Run the verification script:
```powershell
cd "d:\Project\Flutter\pathfinders"
supabase db execute -f supabase/migrations/20261201000002_phase1_verification.sql --linked
```

### Expected Output
All checks should show ✅:
- Bucket exists and configured
- Schema columns present
- Indexes created
- RLS policies active
- Helper functions available

### Detailed Testing
See **PHASE_1_TESTING_GUIDE.md** for comprehensive testing procedures including:
- Storage RLS policy testing
- Index performance verification
- Constraint validation
- Security testing

---

## Migration Files

| File | Purpose | Status |
|------|---------|--------|
| `20261127120000_direct_messages_and_attachments.sql` | Main Phase 1 implementation | ✅ Complete |
| `20261201000001_add_odf_mime_types.sql` | Optional: Add OpenDocument support | ⚪ Optional |
| `20261201000002_phase1_verification.sql` | Verification script (read-only) | 🔧 Tool |

---

## Security Features

### Authentication Required
- All storage policies require `authenticated` role
- Anonymous users cannot access files

### Path Validation
- Upload path must match `auth.uid()` (can't spoof sender)
- Prevents directory traversal attacks
- Enforces consistent folder structure

### Membership Checks
- Group chat: Must be circle member via `is_circle_member()`
- DM: Must be thread participant via `is_direct_thread_participant()`
- DM participants must still share at least one circle

### File Restrictions
- 15 MB size limit enforced at bucket level
- MIME type whitelist prevents executable uploads
- Filename length limited to 255 chars

### Automatic Cleanup
- Files expire after 5 days (Phase 3 will implement cleanup job)
- Expired files cannot be accessed even if storage file exists
- Partial indexes optimize cleanup queries

---

## Performance Considerations

### Index Strategy
- **Partial indexes** reduce index size by filtering for active attachments only
- Covering index on `attachment_expires_at` for fast expiration queries
- Composite indexes avoided to prevent index bloat

### Query Performance
- Expiration query should use index scan (not seq scan)
- Target: <10ms execution time for 100 expired files
- Batch cleanup in Phase 3 will process 100 files at a time

### Storage Optimization
- UUIDs in filenames prevent collisions
- Original filenames preserved for user experience
- Expired files have `attachment_path` cleared to save space

---

## Known Limitations

### Phase 1 Scope
- ❌ No Flutter client (Phase 2)
- ❌ No automatic cleanup job (Phase 3)
- ❌ No image thumbnails
- ❌ No compression
- ❌ No progress indicators

These will be addressed in subsequent phases.

### Database Constraints
- File metadata stored in both `chat_messages`/`direct_messages` and `storage.objects`
- Potential for inconsistency if cleanup fails partially
- No foreign key between messages and storage (intentional for performance)

### RLS Performance
- Complex RLS policies may impact query performance on large tables
- Storage policies run on every access, consider caching signed URLs (Phase 2)

---

## Next: Phase 2 (Flutter Client)

Ready to implement? See **PART_2_FILE_UPLOADS_PLAN.md** Phase 2 for:

1. Add packages (`file_picker`, `open_filex`, `path_provider`)
2. Create `AttachmentBubble` widget
3. Update `ChatComposer` with attach button
4. Implement upload/download repository methods
5. Wire up UI in chat screens
6. Handle errors and edge cases

**Estimated Time**: 6-8 hours

---

## Support & Troubleshooting

### Common Issues

**Issue**: Bucket not found  
**Solution**: Apply migration with `supabase db push`

**Issue**: RLS blocking uploads  
**Solution**: Verify user is circle member and path format matches

**Issue**: Indexes not used  
**Solution**: Run `ANALYZE` on tables to update query planner statistics

**Issue**: MIME type rejected  
**Solution**: Check file extension maps to allowed MIME type

### Documentation
- **Implementation Status**: `PHASE_1_IMPLEMENTATION_STATUS.md`
- **Testing Guide**: `PHASE_1_TESTING_GUIDE.md`
- **Full Plan**: `PART_2_FILE_UPLOADS_PLAN.md`

### Rollback
If Phase 1 needs to be reverted, see rollback procedure in `PHASE_1_TESTING_GUIDE.md`.

**⚠️ WARNING**: Rollback will delete all uploaded files permanently.

---

## Sign-Off

| Item | Status | Notes |
|------|--------|-------|
| Storage bucket | ✅ Complete | 15 MB, private, MIME whitelist |
| DB schema | ✅ Complete | Both chat_messages and direct_messages |
| Indexes | ✅ Complete | Partial indexes for performance |
| Storage RLS | ✅ Complete | 3 policies (SELECT, INSERT, DELETE) |
| Constraints | ✅ Complete | Size, name, path validation |
| Helper functions | ✅ Complete | Reuses existing membership checks |
| Documentation | ✅ Complete | Status, testing guide, verification script |
| **Phase 1** | **✅ COMPLETE** | **Ready for Phase 2** |

---

**Last Updated**: December 1, 2026  
**Migration**: `20261127120000_direct_messages_and_attachments.sql`  
**Next Phase**: Phase 2 - Flutter Client Implementation
