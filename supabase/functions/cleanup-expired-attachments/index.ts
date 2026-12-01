import "jsr:@supabase/functions-js/edge-runtime.d.ts";

// Cleans up expired chat attachments (5-day TTL).
// Runs daily via pg_cron at 3 AM UTC.
// Processes both group chat (chat_messages) and direct messages (direct_messages).
//
// Flow:
// 1. Fetches expired attachments (attachment_expired = false, expires_at <= now)
// 2. Deletes files from storage (chat-attachments bucket)
// 3. Marks database rows as expired (clears path to save space)
// 4. Processes in batches of 100 to avoid timeouts

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BATCH_SIZE = 100;

type ExpiredAttachment = {
  id: string;
  attachment_path: string;
};

function serviceHeaders(): Record<string, string> {
  return {
    apikey: SERVICE_ROLE_KEY,
    Authorization: `Bearer ${SERVICE_ROLE_KEY}`,
    "Content-Type": "application/json",
  };
}

async function readSecret(name: string): Promise<string | null> {
  try {
    const response = await fetch(
      `${SUPABASE_URL}/rest/v1/rpc/read_push_secret`,
      {
        method: "POST",
        headers: serviceHeaders(),
        body: JSON.stringify({ p_name: name }),
      },
    );
    return response.ok ? await response.json() : null;
  } catch (error) {
    console.error(`Failed to read secret ${name}:`, error);
    return null;
  }
}

async function cleanupTable(
  table: string,
): Promise<{ deleted: number; marked: number }> {
  let totalDeleted = 0;
  let totalMarked = 0;

  while (true) {
    // Fetch batch of expired files
    const fetchResponse = await fetch(
      `${SUPABASE_URL}/rest/v1/${table}?select=id,attachment_path&attachment_expired=eq.false&attachment_path=not.is.null&attachment_expires_at=lte.${new Date().toISOString()}&limit=${BATCH_SIZE}`,
      {
        method: "GET",
        headers: serviceHeaders(),
      },
    );

    if (!fetchResponse.ok) {
      console.error(
        `Failed to fetch expired attachments from ${table}:`,
        await fetchResponse.text(),
      );
      break;
    }

    const expired: ExpiredAttachment[] = await fetchResponse.json();

    if (!expired || expired.length === 0) {
      break;
    }

    console.log(`Found ${expired.length} expired attachments in ${table}`);

    // Extract paths for storage deletion
    const paths = expired.map((row) => row.attachment_path);

    // Delete from storage bucket
    try {
      const deleteResponse = await fetch(
        `${SUPABASE_URL}/storage/v1/object/chat-attachments`,
        {
          method: "DELETE",
          headers: serviceHeaders(),
          body: JSON.stringify({ prefixes: paths }),
        },
      );

      if (!deleteResponse.ok) {
        const errorText = await deleteResponse.text();
        console.error(`Storage delete failed for ${table}:`, errorText);
        // Continue anyway - mark rows even if storage delete fails
      } else {
        const result = await deleteResponse.json();
        console.log(
          `Deleted ${paths.length} files from storage (${table}):`,
          result,
        );
        totalDeleted += paths.length;
      }
    } catch (error) {
      console.error(`Storage delete error for ${table}:`, error);
      // Continue anyway
    }

    // Mark rows as expired (clear path to save space)
    const ids = expired.map((row) => row.id);
    const updateResponse = await fetch(
      `${SUPABASE_URL}/rest/v1/${table}?id=in.(${ids.map((id) => `"${id}"`).join(",")})`,
      {
        method: "PATCH",
        headers: serviceHeaders(),
        body: JSON.stringify({
          attachment_expired: true,
          attachment_path: null,
        }),
      },
    );

    if (!updateResponse.ok) {
      console.error(
        `Failed to mark rows as expired in ${table}:`,
        await updateResponse.text(),
      );
    } else {
      console.log(`Marked ${ids.length} rows as expired in ${table}`);
      totalMarked += ids.length;
    }

    // If we got fewer than batch size, we're done
    if (expired.length < BATCH_SIZE) {
      break;
    }
  }

  return { deleted: totalDeleted, marked: totalMarked };
}

Deno.serve(async (req) => {
  // Only allow POST requests
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  // Verify webhook secret for security
  const secret = await readSecret("push_webhook_secret");
  const authHeader = req.headers.get("Authorization");

  if (!secret || authHeader !== `Bearer ${secret}`) {
    console.error("Unauthorized cleanup attempt");
    return Response.json({ error: "Unauthorized" }, { status: 401 });
  }

  console.log("Starting cleanup of expired attachments...");

  try {
    // Cleanup chat_messages
    const chatResult = await cleanupTable("chat_messages");
    console.log(
      `Chat messages cleanup: ${chatResult.deleted} files deleted, ${chatResult.marked} rows marked`,
    );

    // Cleanup direct_messages
    const dmResult = await cleanupTable("direct_messages");
    console.log(
      `Direct messages cleanup: ${dmResult.deleted} files deleted, ${dmResult.marked} rows marked`,
    );

    const totalDeleted = chatResult.deleted + dmResult.deleted;
    const totalMarked = chatResult.marked + dmResult.marked;

    console.log(
      `Cleanup complete: ${totalDeleted} files deleted, ${totalMarked} rows marked as expired`,
    );

    return Response.json({
      success: true,
      files_deleted: totalDeleted,
      rows_marked: totalMarked,
      chat_messages: chatResult,
      direct_messages: dmResult,
      timestamp: new Date().toISOString(),
    });
  } catch (error) {
    console.error("Cleanup failed:", error);
    return Response.json(
      {
        success: false,
        error: error instanceof Error ? error.message : "Unknown error",
      },
      { status: 500 },
    );
  }
});
