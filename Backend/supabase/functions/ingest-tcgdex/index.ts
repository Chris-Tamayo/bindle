// Ingests TCGdex sets and cards into the catalog.
//
//   POST /functions/v1/ingest-tcgdex?lang=en&offset=0&limit=20   backfill a slice
//   POST /functions/v1/ingest-tcgdex?lang=en&recent=3            daily: newest 3 sets
//   POST ...?lang=en&prices=1&recent=3                           prices of the newest 3 sets
//   POST ...?lang=en&prices=1&rotate=3                           prices of a different 3 sets each day
//
// Japanese cards come from TCGplayer (ingest-tcgplayer), not TCGdex.
// Callers send the INGEST_TOKEN function secret as a bearer token. The
// function itself writes with the project's secret key. See Backend/README.md.
import { ingestBatch, ingestPriceBatch, isLanguage, type PricePayload, type SetPayload } from "../_shared/tcgdex.ts";
import { intParam, json, rejectUnauthorized, rpc } from "../_shared/server.ts";

const writeSet = (payload: SetPayload) => rpc("ingest_tcgdex_set", payload);
const writePrices = (payload: PricePayload) => rpc("ingest_card_prices", payload);

Deno.serve(async (req: Request) => {
  const rejected = rejectUnauthorized(req);
  if (rejected) return rejected;

  const params = new URL(req.url).searchParams;
  const language = params.get("lang") ?? "en";
  if (!isLanguage(language)) return json({ error: "lang must be en or ja" }, 400);
  const num = (name: string) => intParam(params, name);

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
    return json(await ingestBatch({
      language,
      offset: num("offset"),
      limit: num("limit"),
      recent: num("recent"),
      fetchImpl,
      writeSet,
    }));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
