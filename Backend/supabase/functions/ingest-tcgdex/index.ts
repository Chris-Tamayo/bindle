// Ingests TCGdex sets and cards into the catalog.
//
//   POST /functions/v1/ingest-tcgdex?lang=en&offset=0&limit=20   backfill a slice
//   POST /functions/v1/ingest-tcgdex?lang=en&recent=3            daily: newest 3 sets
//   POST /functions/v1/ingest-tcgdex?lang=en&rotate=3&parts=3&part=0..2
//                                                                nightly: a different 9 sets a day over 3 calls, so
//                                                                every set is re-read about every 3 weeks
//   POST ...?lang=en&prices=1&recent=3                           prices of the newest 3 sets
//   POST ...?lang=en&prices=1&rotate=3                           prices of a different 3 sets each day
//   POST ...?lang=en&prices=1&slot=7&limit=3                     nightly: sets 21-23; past the end does nothing
//
// Japanese cards come from TCGplayer (ingest-tcgplayer), not TCGdex.
// Callers send the INGEST_TOKEN function secret as a bearer token. The
// function itself writes with the project's secret key. See Backend/README.md.
import { ingestBatch, ingestPriceBatch, isLanguage, type PricePayload, type SetImagesPayload, type SetPayload } from "../_shared/tcgdex.ts";
import { intParam, json, rejectUnauthorized, reporter, rpc } from "../_shared/server.ts";
import { rotationOffset } from "../_shared/rotation.ts";

const writeSet = (payload: SetPayload) => rpc("ingest_tcgdex_set", payload);
const writePrices = (payload: PricePayload) => rpc("ingest_card_prices", payload);
const writeSetImages = (payload: SetImagesPayload) => rpc("ingest_set_images", payload);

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
      // Slot 0 is valid, so not intParam (which treats 0 as missing).
      const slotValue = Number(params.get("slot"));
      const slot = params.has("slot") && Number.isFinite(slotValue) && slotValue >= 0 ? Math.trunc(slotValue) : undefined;
      const limit = num("limit");
      const today = Math.floor(Date.now() / 86_400_000);
      return json(await ingestPriceBatch({
        language,
        offset: rotate ? today * rotate : slot !== undefined ? slot * (limit ?? 3) : num("offset"),
        limit: rotate ?? limit,
        recent: num("recent"),
        stopAtEnd: slot !== undefined,
        fetchImpl,
        writePrices,
        writeSetImages,
      }));
    }
    const rotate = num("rotate");
    return json(await ingestBatch({
      language,
      offset: rotate ? rotationOffset(params, rotate) : num("offset"),
      limit: rotate ?? num("limit"),
      recent: num("recent"),
      wrapOffset: Boolean(rotate),
      fetchImpl,
      writeSet,
      report: reporter("tcgdex", language),
    }));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
