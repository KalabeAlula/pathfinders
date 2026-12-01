-- Direct Messages: Real-time broadcast trigger
--
-- Sends realtime notifications when DM messages are inserted, updated, or deleted.
-- Similar to group chat broadcast, but uses 'dm:{thread_id}' channel pattern.

CREATE OR REPLACE FUNCTION private.broadcast_direct_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY definer
SET search_path = ''
AS $$
BEGIN
  PERFORM pg_notify(
    'dm:' || COALESCE(NEW.thread_id::text, OLD.thread_id::text),
    json_build_object(
      'table', TG_TABLE_NAME,
      'event', TG_OP,
      'id', COALESCE(NEW.id, OLD.id)
    )::text
  );
  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_direct_message() FROM PUBLIC;

DROP TRIGGER IF EXISTS direct_messages_broadcast ON public.direct_messages;
CREATE TRIGGER direct_messages_broadcast
  AFTER INSERT OR UPDATE OR DELETE ON public.direct_messages
  FOR EACH ROW EXECUTE FUNCTION private.broadcast_direct_message();
