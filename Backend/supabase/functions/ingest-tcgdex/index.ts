// Ingests TCGdex sets and cards into the catalog.
//
//   POST /functions/v1/ingest-tcgdex?lang=en&offset=0&limit=20   backfill a slice
//   POST /functions/v1/ingest-tcgdex?lang=en&recent=10           daily: newest 10 sets
//
// Only callable with the service role key. See Backend/README.md.
import { ingestBatch, isLanguage, type SetPayload } from "../_shared/tcgdex.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

async function writeSet(payload: SetPayload): Promise<number> {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/ingest_tcgdex_set`, {
    method: "POST",
    headers: {
      apikey: SERVICE_ROLE_KEY,
      authorization: `Bearer ${SERVICE_ROLE_KEY}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ payload }),
  });
  if (!response.ok) throw new Error(`ingest_tcgdex_set ${response.status}: ${await response.text()}`);
  return Number(await response.json());
}

Deno.serve(async (req: Request) => {
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (!SERVICE_ROLE_KEY || token !== SERVICE_ROLE_KEY) {
    return json({ error: "service role required" }, 401);
  }

  const params = new URL(req.url).searchParams;
  const language = params.get("lang") ?? "en";
  if (!isLanguage(language)) return json({ error: "lang must be en or ja" }, 400);

  const num = (name: string) => {
    const value = Number(params.get(name));
    return Number.isFinite(value) && value > 0 ? Math.trunc(value) : undefined;
  };

  try {
    const result = await ingestBatch({
      language,
      offset: num("offset"),
      limit: num("limit"),
      recent: num("recent"),
      fetchImpl: (url) => fetch(url),
      writeSet,
    });
    return json(result);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
