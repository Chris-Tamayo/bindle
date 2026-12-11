// Run with: node --experimental-strip-types --test Backend/tests/tcgdex.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  SET_LIST_QUERY, ingestBatch, ingestPriceBatch, mapLimit, selectSlice, parseCardPrices, parseCardVariants, parseTcgplayerIds, parseSetList, toSetPayload,
  type Fetch, type PricePayload, type SetPayload,
} from "../supabase/functions/_shared/tcgdex.ts";

const neo3 = {
  id: "neo3",
  name: "Neo Revelation",
  serie: { id: "neo", name: "Neo" },
  releaseDate: "2001-09-21",
  cardCount: { total: 66, official: 64 },
  cards: [
    { id: "neo3-6", localId: "6", name: "Entei", image: "https://assets.tcgdex.net/en/neo/neo3/6" },
    { id: "neo3-x", localId: "x" },
    { id: "neo3-7", localId: "7", name: "Ho-Oh" },
  ],
};

function fakeFetch(routes: Record<string, unknown>): Fetch {
  return async (url) => {
    const key = url.replace("https://api.tcgdex.net/v2", "");
    if (!(key in routes)) return { ok: false, status: 404, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => routes[key] };
  };
}

test("parseSetList drops malformed entries", () => {
  assert.deepEqual(parseSetList([{ id: "a", name: "A" }, { id: "b" }, null, { name: "c" }]), [{ id: "a", name: "A" }]);
  assert.deepEqual(parseSetList({ not: "a list" }), []);
});

test("toSetPayload keeps valid cards and set metadata", () => {
  const payload = toSetPayload("en", neo3)!;
  assert.equal(payload.set.id, "neo3");
  assert.equal(payload.set.serie?.name, "Neo");
  assert.equal(payload.set.releaseDate, "2001-09-21");
  assert.deepEqual(payload.set.cardCount, { total: 66, official: 64 });
  assert.deepEqual(payload.cards.map((c) => c.id), ["neo3-6", "neo3-7"]);
  assert.equal(payload.cards[1].image, undefined, "missing image stays missing");
});

test("toSetPayload rejects sets without id or name and bad dates", () => {
  assert.equal(toSetPayload("en", { id: "x" }), null);
  assert.equal(toSetPayload("en", null), null);
  assert.equal(toSetPayload("ja", { id: "x", name: "X", releaseDate: "soon" })!.set.releaseDate, undefined);
});

test("ingestBatch pages through sets and isolates failures", async () => {
  const written: SetPayload[] = [];
  const fetchImpl = fakeFetch({
    [`/en/sets${SET_LIST_QUERY}`]: [{ id: "neo3", name: "Neo Revelation" }, { id: "broken", name: "Broken" }, { id: "neo4", name: "Neo Destiny" }],
    "/en/sets/neo3": neo3,
    "/en/sets/neo4": { id: "neo4", name: "Neo Destiny", cards: [{ id: "neo4-1", localId: "1", name: "Dark Gengar" }] },
  });
  const writeSet = async (payload: SetPayload) => {
    written.push(payload);
    return payload.cards.length;
  };

  const first = await ingestBatch({ language: "en", offset: 0, limit: 2, fetchImpl, writeSet });
  assert.equal(first.totalSets, 3);
  assert.equal(first.nextOffset, 2);
  assert.deepEqual(first.processed.map((p) => [p.set, p.cards, Boolean(p.error)]), [["neo3", 2, false], ["broken", 0, true]]);

  const second = await ingestBatch({ language: "en", offset: first.nextOffset!, limit: 2, fetchImpl, writeSet });
  assert.equal(second.nextOffset, null);
  assert.deepEqual(written.map((p) => p.set.id), ["neo3", "neo4"]);
});

test("ingestBatch recent mode takes the newest sets", async () => {
  const fetchImpl = fakeFetch({
    [`/ja/sets${SET_LIST_QUERY}`]: [{ id: "old", name: "Old" }, { id: "SV2a", name: "151" }],
    "/ja/sets/SV2a": { id: "SV2a", name: "ポケモンカード151", cards: [{ id: "SV2a-025", localId: "025", name: "ピカチュウ" }] },
  });
  const result = await ingestBatch({ language: "ja", recent: 1, fetchImpl, writeSet: async (p) => p.cards.length });
  assert.deepEqual(result.processed, [{ set: "SV2a", cards: 1 }]);
  assert.equal(result.nextOffset, null);
});

test("ingestBatch asks TCGdex for the set list in release order", async () => {
  const requested: string[] = [];
  const fetchImpl: Fetch = async (url) => {
    requested.push(url);
    return { ok: true, status: 200, json: async () => [] };
  };
  await ingestBatch({ language: "ja", recent: 5, fetchImpl, writeSet: async () => 0 });
  assert.deepEqual(requested, ["https://api.tcgdex.net/v2/ja/sets?sort:field=releaseDate&sort:order=ASC"]);
});

test("ingestBatch surfaces a failed set list", async () => {
  await assert.rejects(ingestBatch({ language: "en", fetchImpl: fakeFetch({}), writeSet: async () => 0 }), /TCGdex 404/);
});

const enteiCard = {
  id: "neo3-6",
  name: "Entei",
  rarity: "Rare Holo",
  pricing: {
    tcgplayer: {
      updated: "2026-12-08T20:07:54.000Z",
      unit: "USD",
      holofoil: { lowPrice: 40, midPrice: 55.5, highPrice: 120, marketPrice: 52.349, directLowPrice: null },
      "1stEditionHolofoil": { lowPrice: 300, midPrice: 410, marketPrice: null },
      reverse: { lowPrice: null, midPrice: null, marketPrice: null },
    },
    cardmarket: { updated: "2026-12-08T00:42:15.000Z", unit: "EUR", avg: 30, low: 20, trend: 31.2, "trend-holo": 0, "avg-holo": null },
  },
};

test("parseCardPrices reads TCGplayer variants and Cardmarket, skipping missing prices", () => {
  const parsed = parseCardPrices(enteiCard)!;
  assert.equal(parsed.tcgdexId, "neo3-6");
  assert.equal(parsed.rarity, "Rare Holo");
  const tcg = parsed.prices.filter((p) => p.source === "tcgplayer");
  assert.deepEqual(tcg.map((p) => [p.variant, p.market]), [["holofoil", 52.35], ["1stEditionHolofoil", 410]],
    "market price, falling back to mid; a variant with no prices is left out");
  assert.equal(tcg[0].currency, "USD");
  assert.equal(tcg[0].updated, "2026-12-08T20:07:54.000Z");
  const cm = parsed.prices.filter((p) => p.source === "cardmarket");
  assert.deepEqual(cm.map((p) => [p.variant, p.market, p.currency]), [["normal", 31.2, "EUR"]], "zero is not a price");
});

test("parseCardPrices handles cards without pricing", () => {
  assert.deepEqual(parseCardPrices({ id: "sv1-1", name: "X" }), { tcgdexId: "sv1-1", prices: [] });
  assert.equal(parseCardPrices({ name: "no id" }), null);
});

test("mapLimit keeps order and limits concurrency", async () => {
  let inFlight = 0;
  let peak = 0;
  const out = await mapLimit([1, 2, 3, 4, 5], 2, async (n) => {
    inFlight++;
    peak = Math.max(peak, inFlight);
    await new Promise((r) => setTimeout(r, 5));
    inFlight--;
    return n * 10;
  });
  assert.deepEqual(out, [10, 20, 30, 40, 50]);
  assert.equal(peak, 2);
});

test("ingestPriceBatch fetches each card and skips ones that fail", async () => {
  const written: PricePayload[] = [];
  const fetchImpl = fakeFetch({
    [`/en/sets${SET_LIST_QUERY}`]: [{ id: "neo2", name: "Neo Discovery" }, { id: "neo3", name: "Neo Revelation" }],
    "/en/sets/neo3": neo3,
    "/en/cards/neo3-6": enteiCard,
    // neo3-7 is missing: 404
  });
  const result = await ingestPriceBatch({
    language: "en", offset: 3, limit: 1, fetchImpl,
    writePrices: async (payload) => { written.push(payload); return payload.cards.length; },
  });
  assert.deepEqual(result.processed, [{ set: "neo3", cards: 1 }], "offset wraps around the set list");
  assert.equal(written[0].set, "neo3");
  assert.deepEqual(written[0].cards.map((c) => c.tcgdexId), ["neo3-6"]);
});

test("ingestPriceBatch stores the set logo and symbol", async () => {
  const images: unknown[] = [];
  const fetchImpl = fakeFetch({
    [`/en/sets${SET_LIST_QUERY}`]: [{ id: "neo3", name: "Neo Revelation" }],
    "/en/sets/neo3": { ...(neo3 as object), logo: "https://assets.tcgdex.net/en/neo/neo3/logo", symbol: "https://assets.tcgdex.net/univ/neo/neo3/symbol" },
    "/en/cards/neo3-6": enteiCard,
  });
  const result = await ingestPriceBatch({
    language: "en", limit: 1, fetchImpl,
    writePrices: async (payload) => payload.cards.length,
    writeSetImages: async (payload) => { images.push(payload); throw new Error("ignored"); },
  });
  assert.deepEqual(images, [{
    language: "en", set: "neo3",
    logo: "https://assets.tcgdex.net/en/neo/neo3/logo", symbol: "https://assets.tcgdex.net/univ/neo/neo3/symbol",
  }]);
  assert.deepEqual(result.processed, [{ set: "neo3", cards: 1 }], "a failed image write doesn't fail the set");
});

test("toSetPayload keeps the logo and symbol", () => {
  const set = toSetPayload("en", { id: "sv03.5", name: "151", logo: "https://assets.tcgdex.net/en/sv/sv03.5/logo", cards: [] });
  assert.equal(set?.set.logo, "https://assets.tcgdex.net/en/sv/sv03.5/logo");
  assert.equal(set?.set.symbol, undefined);
});

// Real TCGdex responses, fetched 2026-12-09.
function fixture(id: string): unknown {
  return JSON.parse(readFileSync(new URL(`./fixtures/tcgdex/${id}.json`, import.meta.url), "utf8"));
}

test("parseCardVariants names printings from variants_detailed", () => {
  assert.deepEqual(parseCardVariants(fixture("base1-4")),
    ["first-edition", "holo", "holo-1999-2000-copyright", "holo-shadowless"]);
  assert.deepEqual(parseCardVariants(fixture("sv03.5-001")), ["normal", "normal-stamp-set-logo", "reverse", "reverse-cosmos"]);
  assert.deepEqual(parseCardVariants(fixture("sv03.5-006")), ["holo"]);
  assert.deepEqual(parseCardVariants(fixture("sv08-001")), ["normal", "reverse"]);
  assert.deepEqual(parseCardVariants(fixture("SV2a-001")), ["normal", "reverse-masterball", "reverse-pokeball"]);
});

test("parseTcgplayerIds links each printing to its TCGplayer product", () => {
  const ids = parseTcgplayerIds(fixture("sv03.5-001"));
  assert.equal(ids.normal, 502552);
  assert.equal(parseCardPrices(fixture("sv03.5-001"))!.tcgplayerIds?.normal, 502552);
  assert.deepEqual(parseTcgplayerIds({ id: "x" }), {});
  assert.equal(parseCardPrices(enteiCard)!.tcgplayerIds, undefined);
});

test("parseCardVariants falls back to the variants flags", () => {
  assert.deepEqual(
    parseCardVariants({ variants: { normal: true, reverse: true, holo: false, firstEdition: true, wPromo: true } }),
    ["first-edition", "normal", "reverse", "w-promo"],
  );
  assert.deepEqual(parseCardVariants({ id: "x" }), []);
});

test("parseCardPrices carries printings for the price job to store", () => {
  const parsed = parseCardPrices(fixture("swsh12.5-001"))!;
  assert.deepEqual(parsed.variants, ["normal", "reverse"]);
  assert.equal(parseCardPrices(enteiCard)!.variants, undefined, "no printing data, no key");
});

test("TCG Pocket sets are never ingested", async () => {
  assert.deepEqual(
    parseSetList([{ id: "A1", name: "Genetic Apex" }, { id: "A4a", name: "Secluded Springs" }, { id: "B2a", name: "Paldean Wonders" },
      { id: "P-A", name: "Promos-A" }, { id: "sv04", name: "Paradox Rift" }]).map((s) => s.id),
    ["sv04"],
  );
  assert.deepEqual(parseSetList([{ id: "A1", name: "Japanese set with a Pocket-like id" }], "ja").map((s) => s.id), ["A1"],
    "ids are only matched for English");
  assert.equal(toSetPayload("en", { id: "Z9", name: "Future Pocket", serie: { id: "tcgp", name: "Pokémon TCG Pocket" }, cards: [] }), null,
    "a Pocket set with an unexpected id is still caught by its series");
  assert.deepEqual(toSetPayload("en", neo3)!.set.serie, { id: "neo", name: "Neo" });

  const written: string[] = [];
  const fetchImpl = fakeFetch({
    [`/en/sets${SET_LIST_QUERY}`]: [{ id: "neo3", name: "Neo Revelation" }, { id: "B2", name: "Fantastical Parade" }, { id: "B2a", name: "Paldean Wonders" }],
    "/en/sets/neo3": neo3,
  });
  const result = await ingestBatch({ language: "en", recent: 1, fetchImpl, writeSet: async (p) => { written.push(p.set.id); return p.cards.length; } });
  assert.equal(result.totalSets, 1);
  assert.deepEqual(written, ["neo3"], "the daily job's newest set is the newest physical set");
});

test("ingestPriceBatch with stopAtEnd does nothing past the last set", async () => {
  const fetchImpl = fakeFetch({
    [`/en/sets${SET_LIST_QUERY}`]: [{ id: "neo3", name: "Neo Revelation" }],
    "/en/sets/neo3": neo3,
    "/en/cards/neo3-6": enteiCard,
  });
  let writes = 0;
  const writePrices = async (payload: PricePayload) => { writes++; return payload.cards.length; };
  const past = await ingestPriceBatch({ language: "en", offset: 3, limit: 3, stopAtEnd: true, fetchImpl, writePrices });
  assert.deepEqual(past.processed, [], "slot past the end is a no-op, not a wrap-around");
  assert.equal(past.nextOffset, null);
  assert.equal(writes, 0);
  const first = await ingestPriceBatch({ language: "en", offset: 0, limit: 3, stopAtEnd: true, fetchImpl, writePrices });
  assert.deepEqual(first.processed, [{ set: "neo3", cards: 1 }]);
});

test("selectSlice wraps the nightly rotation around the set list", () => {
  const sets = ["a", "b", "c", "d", "e"];
  assert.deepEqual(selectSlice(sets, { offset: 4, limit: 3, wrapOffset: true }), ["e", "a", "b"]);
  assert.deepEqual(selectSlice(sets, { offset: 12, limit: 2, wrapOffset: true }), ["c", "d"]);
  assert.deepEqual(selectSlice(sets, { offset: 0, limit: 9, wrapOffset: true }), sets, "never repeats a set in one call");
  assert.deepEqual(selectSlice(sets, { offset: 4, limit: 3 }), ["e"]);
  assert.deepEqual(selectSlice(sets, { limit: 3, recent: 2 }), ["d", "e"]);
  assert.deepEqual(selectSlice([], { offset: 3, limit: 3, wrapOffset: true }), []);
});

test("ingestBatch retries a failed set once and reports it", async () => {
  let calls = 0;
  const fetchImpl: Fetch = async (url) => {
    if (url.includes("/sets?")) return { ok: true, status: 200, json: async () => [{ id: "base1", name: "Base Set" }, { id: "gone", name: "Gone" }] };
    if (url.endsWith("/gone")) return { ok: false, status: 500, json: async () => ({}) };
    calls += 1;
    if (calls === 1) return { ok: false, status: 502, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => ({ id: "base1", name: "Base Set", cards: [{ id: "base1-1", localId: "1", name: "Alakazam" }] }) };
  };
  const reports: string[] = [];
  const result = await ingestBatch({
    language: "en", fetchImpl, writeSet: async (p) => p.cards.length, retryDelayMs: 0,
    report: async (set, status) => { reports.push(`${set} ${status}`); },
  });
  assert.deepEqual(result.processed.map((p) => [p.set, p.cards, Boolean(p.retried), Boolean(p.error)]),
    [["base1", 1, true, false], ["gone", 0, true, true]]);
  assert.deepEqual(reports, ["base1 retried", "gone error"]);
});

test("ingestBatch rotation wraps and has no next offset", async () => {
  const list = ["s1", "s2", "s3"].map((id) => ({ id, name: id }));
  const fetchImpl: Fetch = async (url) => {
    if (url.includes("/sets?")) return { ok: true, status: 200, json: async () => list };
    const id = url.split("/").pop()!;
    return { ok: true, status: 200, json: async () => ({ id, name: id, cards: [] }) };
  };
  const result = await ingestBatch({ language: "en", offset: 5, limit: 2, wrapOffset: true, fetchImpl, writeSet: async () => 0 });
  assert.deepEqual(result.processed.map((p) => p.set), ["s3", "s1"]);
  assert.equal(result.nextOffset, null);
});
