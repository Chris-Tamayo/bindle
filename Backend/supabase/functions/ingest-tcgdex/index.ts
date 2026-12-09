// Ingests TCGdex sets and cards into the catalog.
//
//   POST /functions/v1/ingest-tcgdex?lang=en&offset=0&limit=20   backfill a slice
//   POST /functions/v1/ingest-tcgdex?lang=en&recent=3            daily: newest 3 sets
//   POST ...?lang=en&prices=1&recent=3                           prices of the newest 3 sets
//   POST ...?lang=en&prices=1&rotate=3                           prices of a different 3 sets each day
//
// Callers send the INGEST_TOKEN function secret as a bearer token. The
// function itself writes with the project's secret key. See Backend/README.md.
import { ingestBatch, ingestPriceBatch, isLanguage, type PricePayload, type SetPayload } from "../_shared/tcgdex.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const INGEST_TOKEN = Deno.env.get("INGEST_TOKEN") ?? "";

/** New projects expose secret keys as a JSON dictionary; older ones only have the legacy JWT. */
function serverKey(): string {
  try {
    const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}") as Record<string, string>;
    if (keys.default) return keys.default;
  } catch {
    // fall through to the legacy key
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
}

const SERVER_KEY = serverKey();

function headersFor(key: string): Record<string, string> {
  // Secret keys (sb_secret_...) are not JWTs and only go in apikey.
  return key.startsWith("eyJ") ? { apikey: key, authorization: `Bearer ${key}` } : { apikey: key };
}

/** Constant-time comparison so the token can't be guessed byte by byte. */
function sameToken(given: string, expected: string): boolean {
  if (!expected || given.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < given.length; i++) diff |= given.charCodeAt(i) ^ expected.charCodeAt(i);
  return diff === 0;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

async function writeSet(payload: SetPayload): Promise<number> {
  return await rpc("ingest_tcgdex_set", payload);
}

async function writePrices(payload: PricePayload): Promise<number> {
  return await rpc("ingest_card_prices", payload);
}

async function rpc(name: string, payload: unknown): Promise<number> {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      ...headersFor(SERVER_KEY),
      "content-type": "application/json",
    },
    body: JSON.stringify({ payload }),
  });
  if (!response.ok) throw new Error(`${name} ${response.status}: ${await response.text()}`);
  return Number(await response.json());
}

Deno.serve(async (req: Request) => {
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (!sameToken(token, INGEST_TOKEN)) return json({ error: "ingest token required" }, 401);
  if (!SERVER_KEY) return json({ error: "no server key configured" }, 500);

  const params = new URL(req.url).searchParams;
  const language = params.get("lang") ?? "en";
  if (!isLanguage(language)) return json({ error: "lang must be en or ja" }, 400);

  const num = (name: string) => {
    const value = Number(params.get(name));
    return Number.isFinite(value) && value > 0 ? Math.trunc(value) : undefined;
  };

  try {
    const fetchImpl = (url: string) => fetch(url);
    if (params.get("prices") === "1") {
      const rotate = num("rotate");
      const today = Math.floor(Date.now() / 86_400_000);
      return json(await ingestPriceBatch({
        language,
        offset: rotate ? today * rotate : num("offset"),
        limit: rotate ?? num("limit"),
        recent: num("recent"),
        fetchImpl,
        writePrices,
      }));
    }
    const result = await ingestBatch({
      language,
      offset: num("offset"),
      limit: num("limit"),
      recent: num("recent"),
      fetchImpl,
      writeSet,
    });
    return json(result);
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
