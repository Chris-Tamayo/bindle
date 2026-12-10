// Shared plumbing for the ingest edge functions: the INGEST_TOKEN check and
// RPC calls with the project's own secret key. See Backend/README.md.

export const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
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

export const SERVER_KEY = serverKey();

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

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

/** A 401/500 response when the caller or the function isn't set up, otherwise null. */
export function rejectUnauthorized(req: Request): Response | null {
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (!sameToken(token, INGEST_TOKEN)) return json({ error: "ingest token required" }, 401);
  if (!SERVER_KEY) return json({ error: "no server key configured" }, 500);
  return null;
}

export async function rpc(name: string, payload: unknown): Promise<number> {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { ...headersFor(SERVER_KEY), "content-type": "application/json" },
    body: JSON.stringify({ payload }),
  });
  if (!response.ok) throw new Error(`${name} ${response.status}: ${await response.text()}`);
  return Number(await response.json());
}

/** Calls a database function that returns JSON (catalog_health). */
export async function rpcJson(name: string, payload: unknown): Promise<unknown> {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { ...headersFor(SERVER_KEY), "content-type": "application/json" },
    body: JSON.stringify({ payload }),
  });
  if (!response.ok) throw new Error(`${name} ${response.status}: ${await response.text()}`);
  return await response.json();
}

/** Records a set that needed a retry, or failed twice, in ingestion_runs. */
export function reporter(source: string, language: string) {
  return async (set: string, status: "retried" | "error", error: string) => {
    await rpc("record_ingest_run", { source, language, set, status, error: error.slice(0, 2000) });
  };
}

/** Positive integer query parameter, or undefined. */
export function intParam(params: URLSearchParams, name: string): number | undefined {
  const value = Number(params.get(name));
  return Number.isFinite(value) && value > 0 ? Math.trunc(value) : undefined;
}
