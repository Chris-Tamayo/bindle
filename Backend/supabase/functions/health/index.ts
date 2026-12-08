// Phase 0 health check: confirms the edge runtime is deployed for an environment.
// GET /functions/v1/health -> { "status": "ok", "environment": "...", "time": "..." }
Deno.serve((_req: Request) => {
  const body = {
    status: "ok",
    environment: Deno.env.get("BINDLE_ENVIRONMENT") ?? "development",
    time: new Date().toISOString(),
  };
  return new Response(JSON.stringify(body), {
    headers: { "content-type": "application/json" },
  });
});
