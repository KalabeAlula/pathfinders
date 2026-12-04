import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, DELETE, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function removeStoragePaths(
  supabaseAdmin: ReturnType<typeof createClient>,
  bucket: string,
  paths: string[],
): Promise<void> {
  if (paths.length === 0) return;
  const unique = [...new Set(paths.filter((p) => p.length > 0))];
  for (let i = 0; i < unique.length; i += 100) {
    const batch = unique.slice(i, i + 100);
    const { error } = await supabaseAdmin.storage.from(bucket).remove(batch);
    if (error) {
      console.error(`Storage cleanup failed for ${bucket}:`, error.message);
    }
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST" && req.method !== "DELETE") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return jsonResponse({ error: "Missing authorization header" }, 401);
  }
  const jwt = authHeader.slice("Bearer ".length).trim();

  // Verify the caller's JWT using the user-scoped client.
  const supabaseUser = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false },
  });

  const {
    data: { user },
    error: authError,
  } = await supabaseUser.auth.getUser(jwt);

  if (authError || !user) {
    return jsonResponse({ error: "Invalid or expired session" }, 401);
  }

  const userId = user.id;
  const supabaseAdmin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false },
  });

  try {
    // 1. Collect & delete user-uploaded storage files (memories + chat-attachments).
    const { data: memoryRows } = await supabaseAdmin
      .from("memories")
      .select("photo_path")
      .eq("author_id", userId)
      .not("photo_path", "is", null);

    const memoryPaths = (memoryRows ?? [])
      .map((r: { photo_path: string | null }) => r.photo_path)
      .filter((p): p is string => typeof p === "string" && p.length > 0);
    await removeStoragePaths(supabaseAdmin, "memories", memoryPaths);

    const [{ data: groupAttachRows }, { data: dmAttachRows }] =
      await Promise.all([
        supabaseAdmin
          .from("chat_messages")
          .select("attachment_path")
          .eq("sender_id", userId)
          .eq("attachment_expired", false)
          .not("attachment_path", "is", null),
        supabaseAdmin
          .from("direct_messages")
          .select("attachment_path")
          .eq("sender_id", userId)
          .eq("attachment_expired", false)
          .not("attachment_path", "is", null),
      ]);

    const attachmentPaths = [
      ...(groupAttachRows ?? []),
      ...(dmAttachRows ?? []),
    ]
      .map((r: { attachment_path: string | null }) => r.attachment_path)
      .filter((p): p is string => typeof p === "string" && p.length > 0);
    await removeStoragePaths(supabaseAdmin, "chat-attachments", attachmentPaths);

    // 2. Transfer ownership of any circles created by this user (or delete empty circles).
    const { data: createdCircles } = await supabaseAdmin
      .from("circles")
      .select("id")
      .eq("created_by", userId);

    for (const circle of createdCircles ?? []) {
      const { data: nextMembers } = await supabaseAdmin
        .from("circle_members")
        .select("user_id")
        .eq("circle_id", circle.id)
        .neq("user_id", userId)
        .order("joined_at", { ascending: true })
        .limit(1);

      const nextOwner = nextMembers?.[0]?.user_id;
      if (nextOwner) {
        await supabaseAdmin
          .from("circles")
          .update({ created_by: nextOwner })
          .eq("id", circle.id);
        await supabaseAdmin
          .from("circle_members")
          .update({ role: "owner" })
          .eq("circle_id", circle.id)
          .eq("user_id", nextOwner);
      } else {
        await supabaseAdmin.from("circles").delete().eq("id", circle.id);
      }
    }

    // 3. Explicitly clean up personal tables before deleting the auth user.
    await supabaseAdmin
      .from("device_push_tokens")
      .delete()
      .eq("user_id", userId);
    await supabaseAdmin.from("member_status").delete().eq("user_id", userId);
    await supabaseAdmin
      .from("direct_messages")
      .delete()
      .eq("sender_id", userId);
    await supabaseAdmin
      .from("dm_threads")
      .delete()
      .or(`user_a.eq.${userId},user_b.eq.${userId}`);
    await supabaseAdmin
      .from("circle_members")
      .delete()
      .eq("user_id", userId);
    await supabaseAdmin.from("profiles").delete().eq("id", userId);

    // 4. Delete the auth user (cascades any remaining foreign keys).
    const { error: deleteError } =
      await supabaseAdmin.auth.admin.deleteUser(userId);
    if (deleteError) {
      console.error("auth.admin.deleteUser failed:", deleteError.message);
      return jsonResponse(
        { error: `Could not delete account: ${deleteError.message}` },
        500,
      );
    }

    return jsonResponse({ deleted: true });
  } catch (error) {
    console.error("delete-account error:", error);
    return jsonResponse(
      { error: "Unexpected error while deleting account" },
      500,
    );
  }
});
