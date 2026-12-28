// TCGplayer catalog (through tcgcsv.com) into our database.
//
//   POST /functions/v1/ingest-tcgplayer?lang=ja&offset=0&limit=10   Japanese sets, cards and prices (backfill a slice)
//   POST ...?lang=ja&recent=5                                        daily: newest 5 Japanese groups
//   POST ...?lang=ja&prices=1&offset=0&limit=25                      prices only, for cards already loaded (nightly slots)
//   POST ...?lang=en&images=1&offset=0&limit=10                      fill missing English images (backfill)
//   POST ...?lang=en&images=1&recent=10                              daily: same, for the newest 10 groups
//                                                                    (also maps each English card to its TCGplayer product id)
//   POST ...?lang=ja&rotate=10&parts=2&part=0..1                    nightly: a different 20 groups a day over 2 calls
//   POST ...?lang=en&images=1&rotate=10                              nightly: a different 10 English picture groups a day
//                                                                    (every group is re-read every 3-4 weeks)
//   POST ...?lang=en&images=1&groups=24837,1938                     just these groups (re-run ones that failed)
//   POST ...?lang=en&extras=1                                        English cards TCGdex lists none of (ENGLISH_EXTRA_GROUPS)
//   POST ...?lang=en&linked=1                                        prices for the added reprint sets (LINKED_PRICE_GROUPS)
//
// Same INGEST_TOKEN bearer auth as ingest-tcgdex.
import {
  ENGLISH_EXTRA_GROUPS, type Group, LINKED_PRICE_GROUPS, markReprints, parseGroupIds, parseProducts, type PriceRow, type ProductCard, processGroups, setIdFor,
  sendInSlices, toEnglishExtraPayload, toJapaneseSetPayload, toPricePayload, USER_AGENT,
} from "../_shared/tcgplayer.ts";
import { intParam, json, rejectUnauthorized, reporter, rpc } from "../_shared/server.ts";
import { rotationOffset } from "../_shared/rotation.ts";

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
const LINKED_PRICE_SLICE = 500;

async function fillImages(group: Group, products: ProductCard[], exactOnly: boolean): Promise<number> {
  const reprints = markReprints(products);
  return await sendInSlices(products, (slice) => rpc("fill_card_images", {
    group: group.groupId,
    ...(exactOnly ? { exactOnly: true } : {}),
    products: slice.map((p) => ({ productId: p.productId, name: p.name, number: p.number, image: p.imageBase, ...(reprints.has(p.productId) ? { reprint: true } : {}) })),
  }), IMAGE_SLICE);
}

/** Prices for cards linked to a product by provider_ids (the added sets). */
async function writeLinkedPrices(group: Group, _products: ProductCard[], prices: PriceRow[]): Promise<number> {
  const payload = toPricePayload("en", setIdFor(group), prices);
  return await sendInSlices(payload.cards, (cards) => rpc("ingest_linked_prices", { ...payload, cards }), LINKED_PRICE_SLICE);
}

const writeImages = (group: Group, products: ProductCard[]) => fillImages(group, products, false);

const extraFor = (group: Group) => ENGLISH_EXTRA_GROUPS.find((g) => g.groupId === group.groupId)!;

/**
 * Adds the cards TCGdex lacks, then gives the set's TCGdex cards the pictures
 * of the products TCGdex links them to. Only exact links: name + number
 * guessing would match jumbo and kit printings to the regular cards.
 */
async function writeExtras(group: Group, products: ProductCard[], prices: PriceRow[]): Promise<number> {
  const added = await rpc("ingest_tcgplayer_extras", toEnglishExtraPayload(group, extraFor(group), products));
  await fillImages(group, products, true);
  // TCGdex prices its own cards; the ones that came from here are only priced here.
  const cardIds = new Set(products.map((p) => p.productId));
  const cardPrices = prices.filter((p) => cardIds.has(p.productId));
  if (cardPrices.length > 0) await rpc("ingest_card_prices", toPricePayload("en", setIdFor(group), cardPrices));
  return added;
}

Deno.serve(async (req: Request) => {
  const rejected = rejectUnauthorized(req);
  if (rejected) return rejected;

  const params = new URL(req.url).searchParams;
  const language = params.get("lang");
  if (language !== "en" && language !== "ja") return json({ error: "lang must be en or ja" }, 400);
  const images = params.get("images") === "1";
  const extras = params.get("extras") === "1";
  const linked = params.get("linked") === "1";
  if (language === "en" && !images && !extras && !linked) {
    return json({ error: "English uses TCGdex; only images=1, extras=1 or linked=1" }, 400);
  }
  if (language === "ja" && linked) return json({ error: "linked=1 is for English" }, 400);
  if (language === "ja" && extras) return json({ error: "extras=1 is for English" }, 400);
  if (language === "ja" && images) return json({ error: "images=1 is for English" }, 400);
  const pricesOnly = params.get("prices") === "1";
  if (pricesOnly && language !== "ja") return json({ error: "prices=1 is for Japanese" }, 400);
  const num = (name: string) => intParam(params, name);
  const rotate = num("rotate");

  try {
    if (extras) {
      return json(await processGroups({
        language,
        groupIds: ENGLISH_EXTRA_GROUPS.map((g) => g.groupId),
        parse: (group, body) => parseProducts(body, extraFor(group)),
        withPrices: true,
        fetchImpl,
        write: writeExtras,
        report: reporter("tcgplayer-extras", language),
      }));
    }
    if (linked) {
      return json(await processGroups({
        language,
        groupIds: LINKED_PRICE_GROUPS,
        pricesOnly: true,
        fetchImpl,
        write: writeLinkedPrices,
        report: reporter("tcgplayer-prices", language),
      }));
    }
    return json(await processGroups({
      language,
      // The extras groups are read by extras=1 (exact links only); guessing by name and
      // number would match jumbo and kit printings to the regular cards.
      skipGroupIds: images ? ENGLISH_EXTRA_GROUPS.map((g) => g.groupId) : undefined,
      // groups=1938,24837 re-runs just those groups (one that failed in a full pass).
      groupIds: parseGroupIds(params.get("groups")).length ? parseGroupIds(params.get("groups")) : undefined,
      offset: rotate ? rotationOffset(params, rotate) : num("offset"),
      limit: rotate ?? num("limit"),
      recent: num("recent"),
      wrapOffset: Boolean(rotate),
      withPrices: language === "ja" && !pricesOnly,
      pricesOnly,
      fetchImpl,
      write: pricesOnly ? writePricesOnly : language === "ja" ? writeJapanese : writeImages,
      report: reporter(pricesOnly ? "tcgplayer-prices" : images ? "tcgplayer-images" : "tcgplayer", language),
    }));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
