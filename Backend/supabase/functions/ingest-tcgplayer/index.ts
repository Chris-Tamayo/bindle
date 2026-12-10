// TCGplayer catalog (through tcgcsv.com) into our database.
//
//   POST /functions/v1/ingest-tcgplayer?lang=ja&offset=0&limit=10   Japanese sets, cards and prices (backfill a slice)
//   POST ...?lang=ja&recent=5                                        daily: newest 5 Japanese groups
//   POST ...?lang=ja&prices=1&offset=0&limit=25                      prices only, for cards already loaded (nightly slots)
//   POST ...?lang=en&images=1&offset=0&limit=10                      fill missing English images (backfill)
//   POST ...?lang=en&images=1&recent=10                              daily: same, for the newest 10 groups
//                                                                    (also maps each English card to its TCGplayer product id)
//
// Same INGEST_TOKEN bearer auth as ingest-tcgdex.
import {
  type Group, type PriceRow, type ProductCard, processGroups, setIdFor, toJapaneseSetPayload, toPricePayload, USER_AGENT,
} from "../_shared/tcgplayer.ts";
import { intParam, json, rejectUnauthorized, rpc } from "../_shared/server.ts";

const fetchImpl = (url: string) => fetch(url, { headers: { "user-agent": USER_AGENT } });

async function writeJapanese(group: Group, products: ProductCard[], prices: PriceRow[]): Promise<number> {
  const written = await rpc("ingest_tcgplayer_set", toJapaneseSetPayload(group, products));
  if (written > 0 && prices.length > 0) {
    const cardIds = new Set(products.map((p) => p.productId));
    await rpc("ingest_card_prices", toPricePayload("ja", setIdFor(group), prices.filter((p) => cardIds.has(p.productId))));
  }
  return written;
}

async function writePricesOnly(group: Group, _products: ProductCard[], prices: PriceRow[]): Promise<number> {
  if (prices.length === 0) return 0;
  // ingest_card_prices ignores products that aren't loaded cards (sealed product).
  return await rpc("ingest_card_prices", toPricePayload("ja", setIdFor(group), prices));
}

/** Big multi-set groups (Prize Pack Series, World Championship Decks) are matched in slices so each call stays fast. */
const IMAGE_SLICE = 250;

async function writeImages(group: Group, products: ProductCard[]): Promise<number> {
  let filled = 0;
  for (let i = 0; i < products.length; i += IMAGE_SLICE) {
    filled += await rpc("fill_card_images", {
      group: group.groupId,
      products: products.slice(i, i + IMAGE_SLICE)
        .map((p) => ({ productId: p.productId, name: p.name, number: p.number, image: p.imageBase })),
    });
  }
  return filled;
}

Deno.serve(async (req: Request) => {
  const rejected = rejectUnauthorized(req);
  if (rejected) return rejected;

  const params = new URL(req.url).searchParams;
  const language = params.get("lang");
  if (language !== "en" && language !== "ja") return json({ error: "lang must be en or ja" }, 400);
  const images = params.get("images") === "1";
  if (language === "en" && !images) return json({ error: "English uses TCGdex; only images=1 is supported" }, 400);
  if (language === "ja" && images) return json({ error: "images=1 is for English" }, 400);
  const pricesOnly = params.get("prices") === "1";
  if (pricesOnly && language !== "ja") return json({ error: "prices=1 is for Japanese" }, 400);
  const num = (name: string) => intParam(params, name);
  const rotate = num("rotate");
  const today = Math.floor(Date.now() / 86_400_000);

  try {
    return json(await processGroups({
      language,
      offset: rotate ? today * rotate : num("offset"),
      limit: rotate ?? num("limit"),
      recent: num("recent"),
      wrapOffset: Boolean(rotate),
      withPrices: language === "ja" && !pricesOnly,
      pricesOnly,
      fetchImpl,
      write: pricesOnly ? writePricesOnly : language === "ja" ? writeJapanese : writeImages,
    }));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
