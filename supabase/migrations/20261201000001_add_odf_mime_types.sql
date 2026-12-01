-- Add OpenDocument Format (ODF) MIME types to chat-attachments bucket
-- This is optional but recommended for better document format support

update storage.buckets
set allowed_mime_types = array_cat(
  allowed_mime_types,
  array[
    'application/vnd.oasis.opendocument.text',           -- ODT (Writer)
    'application/vnd.oasis.opendocument.spreadsheet'    -- ODS (Calc)
  ]
)
where id = 'chat-attachments'
  and not (
    'application/vnd.oasis.opendocument.text' = any(allowed_mime_types)
  );
