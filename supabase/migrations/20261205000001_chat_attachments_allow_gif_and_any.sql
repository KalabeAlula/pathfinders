-- Allow image/gif, image/webp, and general file types (FileType.any) in the
-- chat-attachments bucket by clearing the restrictive allowed_mime_types list.
update storage.buckets
set allowed_mime_types = null
where id = 'chat-attachments';
