-- Phase 1 Verification Script
-- Run this script to verify that all Phase 1 infrastructure is properly set up
-- This is a read-only verification script - it does not modify any data

-- ============================================================================
-- 1. Verify storage bucket exists and is properly configured
-- ============================================================================

do $$
declare
  bucket_record record;
  mime_count int;
begin
  raise notice '';
  raise notice '========================================';
  raise notice 'Phase 1 Verification Script';
  raise notice '========================================';
  raise notice '';
  
  -- Check bucket exists
  raise notice '1. Checking chat-attachments bucket...';
  
  select * into bucket_record
  from storage.buckets
  where id = 'chat-attachments';
  
  if not found then
    raise warning '❌ FAIL: Bucket "chat-attachments" does not exist';
  else
    raise notice '✅ Bucket exists';
    
    -- Check privacy
    if bucket_record.public then
      raise warning '❌ FAIL: Bucket is public (should be private)';
    else
      raise notice '✅ Bucket is private';
    end if;
    
    -- Check file size limit
    if bucket_record.file_size_limit = 15728640 then
      raise notice '✅ File size limit: 15 MB';
    elsif bucket_record.file_size_limit is null then
      raise warning '⚠️  WARN: No file size limit set';
    else
      raise warning '⚠️  WARN: File size limit is % bytes (expected 15728640)', bucket_record.file_size_limit;
    end if;
    
    -- Check MIME types
    select array_length(bucket_record.allowed_mime_types, 1) into mime_count;
    if mime_count is null then
      raise warning '⚠️  WARN: No MIME type whitelist (all types allowed)';
    else
      raise notice '✅ MIME type whitelist: % types', mime_count;
      
      -- Check for key MIME types
      if 'image/jpeg' = any(bucket_record.allowed_mime_types) then
        raise notice '   ✓ Images supported';
      end if;
      if 'application/pdf' = any(bucket_record.allowed_mime_types) then
        raise notice '   ✓ PDF supported';
      end if;
      if 'video/mp4' = any(bucket_record.allowed_mime_types) then
        raise notice '   ✓ Video supported';
      end if;
    end if;
  end if;
end $$;

-- ============================================================================
-- 2. Verify chat_messages schema
-- ============================================================================

do $$
declare
  col_count int;
  idx_exists boolean;
begin
  raise notice '';
  raise notice '2. Checking chat_messages table schema...';
  
  -- Count attachment columns
  select count(*)
  into col_count
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'chat_messages'
    and column_name in (
      'attachment_path',
      'attachment_name',
      'attachment_size',
      'attachment_mime',
      'attachment_expires_at',
      'attachment_expired'
    );
  
  if col_count = 6 then
    raise notice '✅ All 6 attachment columns present';
  else
    raise warning '❌ FAIL: Only % of 6 attachment columns found', col_count;
  end if;
  
  -- Check index exists
  select exists (
    select 1
    from pg_indexes
    where schemaname = 'public'
      and tablename = 'chat_messages'
      and indexname = 'chat_messages_expiring_attachments_idx'
  ) into idx_exists;
  
  if idx_exists then
    raise notice '✅ Expiring attachments index exists';
  else
    raise warning '❌ FAIL: Index chat_messages_expiring_attachments_idx not found';
  end if;
  
  -- Check if 'file' kind is allowed
  if exists (
    select 1
    from information_schema.check_constraints cc
    join information_schema.constraint_column_usage ccu
      on cc.constraint_name = ccu.constraint_name
    where ccu.table_name = 'chat_messages'
      and ccu.column_name = 'kind'
      and cc.check_clause like '%file%'
  ) then
    raise notice '✅ File kind allowed in chat_messages';
  else
    raise warning '⚠️  WARN: Could not verify "file" kind constraint';
  end if;
end $$;

-- ============================================================================
-- 3. Verify direct_messages schema
-- ============================================================================

do $$
declare
  col_count int;
  idx_exists boolean;
begin
  raise notice '';
  raise notice '3. Checking direct_messages table schema...';
  
  -- Count attachment columns
  select count(*)
  into col_count
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'direct_messages'
    and column_name in (
      'attachment_path',
      'attachment_name',
      'attachment_size',
      'attachment_mime',
      'attachment_expires_at',
      'attachment_expired'
    );
  
  if col_count = 6 then
    raise notice '✅ All 6 attachment columns present';
  else
    raise warning '❌ FAIL: Only % of 6 attachment columns found', col_count;
  end if;
  
  -- Check index exists
  select exists (
    select 1
    from pg_indexes
    where schemaname = 'public'
      and tablename = 'direct_messages'
      and indexname = 'direct_messages_expiring_attachments_idx'
  ) into idx_exists;
  
  if idx_exists then
    raise notice '✅ Expiring attachments index exists';
  else
    raise warning '❌ FAIL: Index direct_messages_expiring_attachments_idx not found';
  end if;
end $$;

-- ============================================================================
-- 4. Verify Storage RLS policies
-- ============================================================================

do $$
declare
  policy_count int;
begin
  raise notice '';
  raise notice '4. Checking Storage RLS policies...';
  
  -- Count policies on storage.objects for chat-attachments
  select count(*)
  into policy_count
  from pg_policies
  where schemaname = 'storage'
    and tablename = 'objects'
    and policyname in (
      'Read chat attachments in your circles or DMs',
      'Upload chat attachments to your circles or DMs',
      'Delete your own chat attachments'
    );
  
  if policy_count = 3 then
    raise notice '✅ All 3 storage policies present';
  else
    raise warning '❌ FAIL: Only % of 3 storage policies found', policy_count;
  end if;
  
  -- List policies
  for policy_count in
    select policyname, cmd
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and (
        policyname like '%chat attachment%'
        or policyname like '%chat-attachment%'
      )
    order by cmd, policyname
  loop
    raise notice '   ✓ Policy: % (% command)', 
      (select policyname from pg_policies 
       where schemaname = 'storage' 
         and tablename = 'objects' 
       limit 1 offset policy_count - 1),
      (select cmd from pg_policies 
       where schemaname = 'storage' 
         and tablename = 'objects' 
       limit 1 offset policy_count - 1);
  end loop;
end $$;

-- ============================================================================
-- 5. Verify helper functions exist
-- ============================================================================

do $$
declare
  func_exists boolean;
begin
  raise notice '';
  raise notice '5. Checking helper functions...';
  
  -- Check is_circle_member
  select exists (
    select 1
    from pg_proc p
    join pg_namespace n on p.pronamespace = n.oid
    where n.nspname = 'public'
      and p.proname = 'is_circle_member'
  ) into func_exists;
  
  if func_exists then
    raise notice '✅ Function public.is_circle_member exists';
  else
    raise warning '❌ FAIL: Function public.is_circle_member not found';
  end if;
  
  -- Check shares_circle_with
  select exists (
    select 1
    from pg_proc p
    join pg_namespace n on p.pronamespace = n.oid
    where n.nspname = 'public'
      and p.proname = 'shares_circle_with'
  ) into func_exists;
  
  if func_exists then
    raise notice '✅ Function public.shares_circle_with exists';
  else
    raise warning '❌ FAIL: Function public.shares_circle_with not found';
  end if;
  
  -- Check is_direct_thread_participant
  select exists (
    select 1
    from pg_proc p
    join pg_namespace n on p.pronamespace = n.oid
    where n.nspname = 'public'
      and p.proname = 'is_direct_thread_participant'
  ) into func_exists;
  
  if func_exists then
    raise notice '✅ Function public.is_direct_thread_participant exists';
  else
    raise warning '❌ FAIL: Function public.is_direct_thread_participant not found';
  end if;
end $$;

-- ============================================================================
-- Summary
-- ============================================================================

do $$
begin
  raise notice '';
  raise notice '========================================';
  raise notice 'Verification Complete';
  raise notice '========================================';
  raise notice '';
  raise notice 'If you see any ❌ FAIL messages above, Phase 1 is not fully deployed.';
  raise notice 'Review the missing components and ensure the migration has been applied.';
  raise notice '';
  raise notice '⚠️  WARN messages indicate optional or cosmetic issues.';
  raise notice '';
end $$;
