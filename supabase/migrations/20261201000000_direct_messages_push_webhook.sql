-- Push notification trigger for direct messages
-- Mirrors the chat_messages_push trigger but for 1-on-1 DMs

create or replace function private.notify_direct_message_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  secret text;
begin
  select decrypted_secret into secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret';

  -- No secret yet means push is not configured; drop the event quietly.
  if secret is null then
    return new;
  end if;

  perform net.http_post(
    url := 'https://ijqweyrwyfmtkfsscarg.supabase.co/functions/v1/notify-chat',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || secret
    ),
    body := jsonb_build_object(
      'type', 'INSERT',
      'table', 'direct_messages',
      'schema', 'public',
      'record', to_jsonb(new)
    ),
    timeout_milliseconds := 5000
  );

  return new;
end;
$$;

drop trigger if exists direct_messages_push on public.direct_messages;
create trigger direct_messages_push
  after insert on public.direct_messages
  for each row execute function private.notify_direct_message_push();
