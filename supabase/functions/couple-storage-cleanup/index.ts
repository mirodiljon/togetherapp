import { createClient } from "npm:@supabase/supabase-js@2";

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

type StorageApi = Pick<ReturnType<typeof createClient>, "storage">["storage"];

function constantTimeEqual(left: string, right: string): boolean {
  const encoder = new TextEncoder();
  const leftBytes = encoder.encode(left);
  const rightBytes = encoder.encode(right);
  let difference = leftBytes.length ^ rightBytes.length;
  const length = Math.max(leftBytes.length, rightBytes.length);

  for (let index = 0; index < length; index += 1) {
    difference |=
      (leftBytes[index] ?? 0) ^ (rightBytes[index] ?? 0);
  }

  return difference === 0;
}

async function listCoupleFiles(
  storage: StorageApi,
  bucket: string,
  coupleId: string,
): Promise<string[]> {
  const objectNames: string[] = [];
  const pageSize = 100;
  let offset = 0;

  while (true) {
    const { data, error } = await storage.from(bucket).list(coupleId, {
      limit: pageSize,
      offset,
    });

    if (error) {
      throw new Error(`Storage listing failed for bucket ${bucket}.`);
    }

    const files = data
      .filter((entry) => entry.id !== null && entry.name !== ".emptyFolderPlaceholder")
      .map((entry) => `${coupleId}/${entry.name}`);
    objectNames.push(...files);

    if (data.length < pageSize) {
      break;
    }

    offset += data.length;
  }

  return objectNames;
}

async function removeCoupleFiles(
  storage: StorageApi,
  bucket: string,
  coupleId: string,
): Promise<void> {
  const objectNames = await listCoupleFiles(storage, bucket, coupleId);

  for (let offset = 0; offset < objectNames.length; offset += 100) {
    const { error } = await storage
      .from(bucket)
      .remove(objectNames.slice(offset, offset + 100));

    if (error) {
      throw new Error(`Storage deletion failed for bucket ${bucket}.`);
    }
  }
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return new Response("Method not allowed.", { status: 405 });
  }

  const webhookSecret = Deno.env.get("TOGETHER_WEBHOOK_SECRET");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const authorization = request.headers.get("authorization") ?? "";

  if (!webhookSecret || !serviceRoleKey || !supabaseUrl) {
    console.error("Required cleanup environment settings are missing.");
    return new Response("Cleanup worker is not configured.", { status: 503 });
  }

  if (!constantTimeEqual(authorization, `Bearer ${webhookSecret}`)) {
    return new Response("Unauthorized.", { status: 401 });
  }

  let payload: {
    type?: string;
    schema?: string;
    table?: string;
    record?: { id?: string; status?: string };
    old_record?: { status?: string };
  };

  try {
    payload = await request.json();
  } catch {
    return new Response("Invalid JSON payload.", { status: 400 });
  }

  const coupleId = payload.record?.id;
  if (
    payload.type !== "UPDATE" ||
    payload.schema !== "public" ||
    payload.table !== "couples" ||
    payload.old_record?.status !== "active" ||
    payload.record?.status !== "disconnecting" ||
    !coupleId ||
    !uuidPattern.test(coupleId)
  ) {
    return new Response("Unexpected cleanup event.", { status: 400 });
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  try {
    const { data: couple, error: coupleError } = await supabase
      .from("couples")
      .select("status")
      .eq("id", coupleId)
      .maybeSingle();

    if (coupleError) {
      throw new Error("Could not verify the couple cleanup state.");
    }
    if (!couple) {
      return Response.json({ completed: true });
    }
    if (couple.status !== "disconnecting") {
      return new Response("The couple is not awaiting cleanup.", { status: 409 });
    }

    const { data: canFinalize, error: authorizationError } = await supabase.rpc(
      "can_finalize_pair_disconnect",
      { p_couple_id: coupleId },
    );

    if (authorizationError || canFinalize !== true) {
      throw new Error("The couple cleanup is not authorized.");
    }

    await removeCoupleFiles(supabase.storage, "chat-attachments", coupleId);
    await removeCoupleFiles(supabase.storage, "memories", coupleId);

    const { error: finalizeError } = await supabase.rpc(
      "finalize_pair_disconnect",
      { p_couple_id: coupleId },
    );

    if (finalizeError) {
      throw new Error("Database finalization failed after Storage cleanup.");
    }

    return Response.json({ completed: true });
  } catch (error) {
    console.error(
      "Couple Storage cleanup failed.",
      error instanceof Error ? error.message : "Unknown cleanup error.",
    );
    return new Response("Couple cleanup could not be completed.", {
      status: 500,
    });
  }
});
