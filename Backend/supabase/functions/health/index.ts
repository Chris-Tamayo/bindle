// Health check: confirms the edge runtime is deployed for an environment and
// reports the card catalog's completeness (catalog_health), so a set that
// lost cards, pictures or links, or an ingest that keeps failing, shows up
// the next day.
// GET /functions/v1/health -> { "status": "ok" | "degraded", "environment", "time", "catalog": {...} }
import { rpcJson, SERVER_KEY } from "../_shared/server.ts";

Deno.serve(async (_req: Request) => {
  let catalog: Record<string, unknown> | { error: string } | undefined;
  if (SERVER_KEY) {
    try {
      catalog = (await rpcJson("catalog_health", {})) as Record<string, unknown>;
    } catch (error) {
      catalog = { error: error instanceof Error ? error.message : String(error) };
    }
  }
  const healthy = !catalog || (!("error" in catalog) && catalog.ok === true);
  const body = {
    status: healthy ? "ok" : "degraded",
    environment: Deno.env.get("BINDLE_ENVIRONMENT") ?? "development",
    time: new Date().toISOString(),
    ...(catalog ? { catalog } : {}),
  };
  return new Response(JSON.stringify(body), {
    headers: { "content-type": "application/json" },
  });
});
