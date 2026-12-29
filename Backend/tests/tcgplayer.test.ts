// Run with: node --experimental-strip-types --test Backend/tests/tcgplayer.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  cleanCardName, ENGLISH_EXTRA_GROUPS, japaneseSeries, LINKED_PRICE_GROUPS, markReprints, numberlessOrder, splitCardName, parseGroups, parsePrices, parseProducts,
  parseGroupIds, processGroups, sendInSlices, toEnglishExtraPayload, toJapaneseSetPayload, toPricePayload, uniqueLetterNumbers, variantName, withRetry, type Fetch,
} from "../supabase/functions/_shared/tcgplayer.ts";
import { rotationOffset } from "../supabase/functions/_shared/rotation.ts";

const number = (value: string) => ({ name: "Number", displayName: "Card Number", value });
const rarity = (value: string) => ({ name: "Rarity", displayName: "Rarity", value });
const cardType = (value: string) => ({ name: "CardType", displayName: "Card Type", value });
const hp = (value: string) => ({ name: "HP", displayName: "HP", value });

const m7Products = {
  success: true,
  results: [
    { productId: 735176, name: "Accelgor", imageUrl: "https://tcgplayer-cdn.tcgplayer.com/product/735176_200w.jpg", extendedData: [number("011/078"), rarity("Uncommon")] },
    { productId: 735178, name: "Ninetales - 013/078", imageCount: 1, extendedData: [rarity("Uncommon"), number("013/078")] },
    { productId: 735999, name: "M7: Aura Seeker Booster Box", extendedData: [] },
    { productId: "bad", name: "Broken", extendedData: [number("1")] },
  ],
};

test("parseGroups keeps id, name and publish date", () => {
  assert.deepEqual(parseGroups({ results: [
    { groupId: 24567, name: "M7: Aura Seeker", abbreviation: "M7", publishedOn: "2026-11-28T00:00:00" },
    { groupId: "x", name: "Bad" },
    { groupId: 3, name: "" },
  ] }), [{ groupId: 24567, name: "M7: Aura Seeker", abbreviation: "M7", publishedOn: "2026-11-28" }]);
  assert.deepEqual(parseGroups(null), []);
});

test("parseProducts keeps single cards with English names, numbers and images", () => {
  assert.deepEqual(parseProducts(m7Products), [
    { productId: 735176, name: "Accelgor", number: "011", total: "78", rarity: "Uncommon", imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/735176" },
    { productId: 735178, name: "Ninetales", number: "013", total: "78", rarity: "Uncommon", imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/735178" },
  ]);
});

test("cleanCardName strips the number suffix only", () => {
  assert.equal(cleanCardName("Pikachu ex - 132/106", "132/106"), "Pikachu ex");
  assert.equal(cleanCardName("Rowlet - SV001/SV122", "SV001/SV122"), "Rowlet");
  assert.equal(cleanCardName("Braixen - TG01", "TG01/TG30"), "Braixen");
  assert.equal(cleanCardName("Professor's Research (Professor Sada)", "240/198"), "Professor's Research (Professor Sada)");
  assert.equal(cleanCardName("Porygon-Z", "1"), "Porygon-Z");
  assert.deepEqual(splitCardName("Watchog - 071/086 (Poke Ball Pattern)", "071/086"), { name: "Watchog (Poke Ball Pattern)", variant: "Poke Ball Pattern" });
  assert.deepEqual(splitCardName("Blissey (Mirror Holofoil)", "011/050"), { name: "Blissey (Mirror Holofoil)", variant: "Mirror Holofoil" });
  assert.equal(cleanCardName("Mega Heatran ex - 165/M-P (GYM)", "165"), "Mega Heatran ex (GYM)");
  assert.deepEqual(splitCardName("Professor's Research (Professor Sada)", "240/198"), { name: "Professor's Research (Professor Sada)" });
});

test("a printing without a picture borrows the plain printing's", () => {
  const products = parseProducts({ results: [
    { productId: 1, name: "Farfetch'd - 083/165", imageCount: 1, extendedData: [number("083/165")] },
    { productId: 2, name: "Farfetch'd - 083/165 (Poke Ball Pattern)", imageCount: 0, extendedData: [number("083/165")] },
    { productId: 3, name: "Cascoon (Mirror Holofoil)", imageCount: 0, extendedData: [number("010/165")] },
  ] });
  const cards = toJapaneseSetPayload({ groupId: 9, name: "SV2a: Pokemon Card 151" }, products).cards;
  assert.equal(cards[1].image, "https://tcgplayer-cdn.tcgplayer.com/product/1");
  assert.equal(cards[2].image, undefined, "nothing to borrow");
});

test("products without a TCGplayer picture get no image, and rarity None is dropped", () => {
  const [card] = parseProducts({ results: [
    { productId: 90001, name: "Pikachu", imageCount: 0, imageUrl: "https://tcgplayer-cdn.tcgplayer.com/product/90001_200w.jpg",
      extendedData: [number("5/30"), rarity("None")] },
  ] });
  assert.equal(card.imageBase, undefined);
  assert.equal(card.rarity, undefined);
  const payload = toJapaneseSetPayload({ groupId: 1, name: "Silver Deck Kit" }, [card]);
  assert.equal("image" in payload.cards[0], false);
});

test("japaneseSeries reads the era from the group code", () => {
  const series = (name: string) => japaneseSeries({ groupId: 1, name });
  assert.equal(series("M7: Aura Seeker"), "Mega Evolution");
  assert.equal(series("SV2a: Pokemon Card 151"), "Scarlet & Violet");
  assert.equal(series("S12a: VSTAR Universe"), "Sword & Shield");
  assert.equal(series("SM12a: Tag All Stars"), "Sun & Moon");
  assert.equal(series("Pt1: Galactic's Conquest"), "Platinum");
  assert.equal(series("Japanese Promos"), "Promos");
  // No set code: the era is looked up, not guessed from the first letters.
  assert.equal(series("Silver Deck Kit"), undefined);
  assert.equal(series("Magma VS Aqua: Two Ambitions"), undefined);
  assert.equal(series("Movie Commemoration VS Pack: Sea's Manaphy"), undefined);
  assert.equal(series("SNP: Raichu BREAK Evolution Pack"), undefined);
});

test("toJapaneseSetPayload uses TCGplayer ids so they never collide with TCGdex ids", () => {
  const payload = toJapaneseSetPayload({ groupId: 24567, name: "M7: Aura Seeker", publishedOn: "2026-11-28" }, parseProducts(m7Products));
  assert.equal(payload.set.id, "tcgplayer-24567");
  assert.equal(payload.set.name, "M7: Aura Seeker");
  assert.deepEqual(payload.set.serie, { name: "Mega Evolution" });
  assert.equal(payload.set.releaseDate, "2026-11-28");
  assert.deepEqual(payload.set.cardCount, { total: 2 });
  assert.deepEqual(payload.cards[0], {
    id: "tcgplayer-735176", localId: "011", name: "Accelgor", rarity: "Uncommon",
    image: "https://tcgplayer-cdn.tcgplayer.com/product/735176", tcgplayerId: 735176,
  });
});

test("prices are grouped per card with provider-style variant names", () => {
  const prices = parsePrices({ results: [
    { productId: 735176, subTypeName: "Normal", lowPrice: 0.1, midPrice: 0.25, highPrice: 2, marketPrice: 0.18 },
    { productId: 735176, subTypeName: "Reverse Holofoil", marketPrice: null, midPrice: 0.5 },
    { productId: 735178, subTypeName: "Holofoil", marketPrice: 0 },
  ] });
  assert.deepEqual(prices.map((p) => [p.productId, p.variant, p.market]), [[735176, "Normal", 0.18], [735176, "Reverse Holofoil", 0.5]]);
  const payload = toPricePayload("ja", "tcgplayer-24567", prices);
  assert.equal(payload.cards.length, 1);
  assert.deepEqual(payload.cards[0].prices.map((p) => [p.variant, p.currency, p.source]),
    [["normal", "USD", "tcgplayer"], ["reverse-holofoil", "USD", "tcgplayer"]]);
  assert.equal(variantName("1st Edition Holofoil"), "1st-edition-holofoil");
});

function fakeFetch(routes: Record<string, unknown>, requested: string[] = []): Fetch {
  return async (url) => {
    requested.push(url);
    const key = url.replace("https://tcgcsv.com/tcgplayer", "");
    if (!(key in routes)) return { ok: false, status: 404, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => routes[key] };
  };
}

test("processGroups walks groups oldest first and isolates failures", async () => {
  const requested: string[] = [];
  const fetchImpl = fakeFetch({
    "/85/groups": { results: [
      { groupId: 3, name: "M7: Aura Seeker", publishedOn: "2026-11-28T00:00:00" },
      { groupId: 1, name: "SV1S: Scarlet ex", publishedOn: "2023-01-20T00:00:00" },
      { groupId: 2, name: "Broken", publishedOn: "2024-01-01T00:00:00" },
    ] },
    "/85/1/products": m7Products,
    "/85/1/prices": { results: [] },
    "/85/3/products": m7Products,
    "/85/3/prices": { results: [{ productId: 735176, subTypeName: "Normal", marketPrice: 0.18 }] },
  }, requested);
  const writes: [number, number, number][] = [];
  const write = async (g: { groupId: number }, products: unknown[], prices: unknown[]) => {
    writes.push([g.groupId, products.length, prices.length]);
    return products.length;
  };

  const first = await processGroups({ language: "ja", limit: 2, fetchImpl, write, withPrices: true, delayMs: 0 });
  assert.equal(first.totalGroups, 3);
  assert.equal(first.nextOffset, 2);
  assert.deepEqual(first.processed.map((p) => [p.group, p.cards, Boolean(p.error)]), [[1, 2, false], [2, 0, true]]);

  const recent = await processGroups({ language: "ja", recent: 1, fetchImpl, write, withPrices: true, delayMs: 0 });
  assert.deepEqual(recent.processed, [{ group: 3, name: "M7: Aura Seeker", cards: 2 }]);
  assert.deepEqual(writes, [[1, 2, 0], [3, 2, 1]]);

  const rotated = await processGroups({ language: "ja", offset: 7, limit: 1, wrapOffset: true, fetchImpl, write, delayMs: 0 });
  assert.equal(rotated.processed[0].group, 2, "offset 7 wraps to index 1 of [1, 2, 3]");
  assert.equal(rotated.nextOffset, null);
});

test("pricesOnly fetches only /prices", async () => {
  const requested: string[] = [];
  const fetchImpl = fakeFetch({
    "/85/groups": { results: [{ groupId: 3, name: "M7: Aura Seeker", publishedOn: "2026-11-28T00:00:00" }] },
    "/85/3/prices": { results: [{ productId: 735176, subTypeName: "Normal", marketPrice: 0.18 }] },
  }, requested);
  const seen: [number, number][] = [];
  const result = await processGroups({
    language: "ja", offset: 0, limit: 25, pricesOnly: true, fetchImpl, delayMs: 0,
    write: async (_g, products, prices) => { seen.push([products.length, prices.length]); return prices.length; },
  });
  assert.deepEqual(result.processed, [{ group: 3, name: "M7: Aura Seeker", cards: 1 }]);
  assert.deepEqual(seen, [[0, 1]]);
  assert.ok(!requested.some((u) => u.endsWith("/products")));
});

// Catalog completeness (audit 2026-12-10) ----------------------------------

// Pokemon Jungle (Japanese, 1996): no card has a printed number.
const jungle = { results: [
  { productId: 576620, name: "Weedle", imageCount: 1, extendedData: [rarity("Common"), cardType("Grass"), hp("40")] },
  { productId: 576610, name: "Bellsprout", imageCount: 1, extendedData: [rarity("Common"), cardType("Grass"), hp("50")] },
  { productId: 576630, name: "Potion", imageCount: 1, extendedData: [rarity("Common"), cardType("Trainer")] },
  { productId: 576640, name: "Psychic Energy", imageCount: 1, extendedData: [cardType("Energy")] },
  { productId: 576611, name: "Bellsprout (Holo)", imageCount: 0, extendedData: [rarity("Holo Rare"), cardType("Grass")] },
  { productId: 576699, name: "Pokemon Jungle Booster Box", imageCount: 1, extendedData: [] },
] };

test("cards printed without a number are kept; sealed products are not", () => {
  const cards = parseProducts(jungle);
  assert.deepEqual(cards.map((c) => [c.productId, c.number]), [
    [576620, ""], [576610, ""], [576630, ""], [576640, ""], [576611, ""],
  ]);
  assert.equal(cards.find((c) => c.productId === 576630)?.cardType, "Trainer");
  // A product with a number is still a card even with no other fields.
  assert.equal(parseProducts({ results: [{ productId: 5, name: "Pikachu", extendedData: [number("5/30")] }] }).length, 1);
});

test("numberless sets run Pokemon by name, then Trainers, then Energy", () => {
  const payload = toJapaneseSetPayload({ groupId: 23722, name: "Pokemon Jungle" }, parseProducts(jungle));
  const order = payload.cards.slice().sort((a, b) => a.sortOrder! - b.sortOrder!).map((c) => c.name);
  assert.deepEqual(order, ["Bellsprout", "Bellsprout (Holo)", "Weedle", "Potion", "Psychic Energy"]);
  assert.equal(payload.cards.find((c) => c.tcgplayerId === 576620)?.localId, "");
  // The holo printing has no picture of its own and borrows its twin's (same name, no number).
  assert.equal(payload.cards.find((c) => c.tcgplayerId === 576611)?.image, "https://tcgplayer-cdn.tcgplayer.com/product/576610");
  // Numbered cards get no sortOrder: the number orders them.
  assert.equal("sortOrder" in toJapaneseSetPayload({ groupId: 1, name: "M7" }, parseProducts(m7Products)).cards[0], false);
});

test("numberlessOrder is stable: same names fall back to product id", () => {
  const cards = [
    { productId: 9, name: "Pikachu", number: "" }, { productId: 3, name: "Pikachu", number: "" },
    { productId: 4, name: "Grass Energy", number: "" }, { productId: 5, name: "Abra", number: "7" },
  ];
  assert.deepEqual([...numberlessOrder(cards)], [[3, 1], [9, 2], [4, 3]]);
});

test("promos printed with a code and no digits each get their own number", () => {
  const promo = (productId: number, name: string, printed: string) =>
    ({ productId, name, imageCount: 1, extendedData: [number(printed), rarity("Promo")] });
  const cards = parseProducts({ results: [
    promo(700030, "Victory Symbol (Championship League 2027 Aichi) [3rd Place]", "M-P"),
    promo(700010, "Victory Symbol (Championship League 2027 Aichi) [1st Place]", "M-P"),
    promo(700020, "Victory Symbol (Championship League 2027 Aichi) [2nd Place]", "M-P"),
    promo(700040, "Pikachu", "001/M-P"),
    promo(700050, "Mew", "S-P"),
  ] });
  assert.deepEqual(cards.map((c) => [c.productId, c.number]), [
    [700030, "M-P 3"], [700010, "M-P 1"], [700020, "M-P 2"], [700040, "001"], [700050, "S-P"],
  ]);
  // Energy codes repeat within a deck group the same way.
  assert.deepEqual(uniqueLetterNumbers([
    { productId: 2, name: "Psychic Energy", number: "PSY" }, { productId: 1, name: "Psychic Energy", number: "PSY" },
  ]).map((c) => c.number), ["PSY 2", "PSY 1"]);
});

test("withRetry retries once and reports what happened", async () => {
  const reports: string[] = [];
  const report = async (set: string, status: string, error: string) => { reports.push(`${set} ${status} ${error}`); };
  let calls = 0;
  const flaky = await withRetry("tcgplayer-1", async () => { if (calls++ === 0) throw new Error("502"); return 7; }, report, 0);
  assert.deepEqual(flaky, { value: 7, retried: true });
  const broken = await withRetry("tcgplayer-2", async () => { throw new Error("404"); }, report, 0);
  assert.deepEqual(broken, { retried: true, error: "404" });
  const fine = await withRetry("tcgplayer-3", async () => 1, report, 0);
  assert.deepEqual(fine, { value: 1, retried: false });
  assert.deepEqual(reports, ["tcgplayer-1 retried 502", "tcgplayer-2 error 404"]);
  // A reporter that fails (database down) never stops the batch.
  const quiet = await withRetry("x", async () => { throw new Error("boom"); }, async () => { throw new Error("db"); }, 0);
  assert.equal(quiet.error, "boom");
});

test("processGroups retries a failed group once before giving up", async () => {
  let attempts = 0;
  const fetchImpl: Fetch = async (url) => {
    if (url.endsWith("/groups")) return { ok: true, status: 200, json: async () => ({ results: [{ groupId: 1, name: "A" }] }) };
    attempts += 1;
    if (attempts === 1) return { ok: false, status: 503, json: async () => ({}) };
    return { ok: true, status: 200, json: async () => m7Products };
  };
  const reported: string[] = [];
  const result = await processGroups({
    language: "ja", fetchImpl, delayMs: 0, write: async (_g, products) => products.length,
    report: async (set, status) => { reported.push(`${set} ${status}`); },
  });
  assert.deepEqual(result.processed, [{ group: 1, name: "A", cards: 2, retried: true }]);
  assert.deepEqual(reported, ["tcgplayer-1 retried"]);
});

test("rotation slices wrap past the end and can be limited to listed groups", async () => {
  const groups = { results: [1, 2, 3, 4, 5].map((id) => ({ groupId: id, name: `G${id}`, publishedOn: `2020-01-0${id}T00:00:00` })) };
  const routes: Record<string, unknown> = { "/3/groups": groups };
  for (const id of [1, 2, 3, 4, 5]) routes[`/3/${id}/products`] = { results: [] };
  const fetchImpl = fakeFetch(routes);
  const write = async () => 0;
  const wrapped = await processGroups({ language: "en", offset: 3, limit: 3, wrapOffset: true, fetchImpl, write, delayMs: 0 });
  assert.deepEqual(wrapped.processed.map((p) => p.group), [4, 5, 1]);
  const listed = await processGroups({ language: "en", groupIds: [5, 2], fetchImpl, write, delayMs: 0 });
  assert.deepEqual(listed.processed.map((p) => p.group), [2, 5]);
  assert.equal(listed.nextOffset, null);
  const skipped = await processGroups({ language: "en", recent: 2, skipGroupIds: [5], fetchImpl, write, delayMs: 0 });
  assert.deepEqual(skipped.processed.map((p) => p.group), [3, 4]);
});

test("rotationOffset splits a day's slice over several calls", () => {
  const day = 20_000 * 86_400_000;
  const at = (query: string) => rotationOffset(new URLSearchParams(query), 3, day);
  assert.equal(at("rotate=3"), 60_000);
  assert.deepEqual([at("parts=3&part=0"), at("parts=3&part=1"), at("parts=3&part=2")], [180_000, 180_003, 180_006]);
  assert.equal(rotationOffset(new URLSearchParams("parts=3&part=0"), 3, day + 86_400_000), 180_009, "the next day carries on");
  assert.equal(at("parts=2&part=9"), at("parts=2&part=1"), "part past the end is clamped");
});

test("English extras keep bare cards only where asked and never sealed product", () => {
  const mfb = ENGLISH_EXTRA_GROUPS.find((g) => g.groupId === 23330)!;
  const products = parseProducts({ results: [
    { productId: 520781, name: "My First Battle [Pikachu & Bulbasaur]", imageCount: 1, extendedData: [] },
    { productId: 523985, name: "Bulbasaur (Blue Border)", imageCount: 1, extendedData: [] },
    { productId: 523986, name: "Grass Energy", imageCount: 0, extendedData: [] },
  ] }, mfb);
  assert.deepEqual(products.map((p) => p.productId), [523985, 523986]);
  assert.equal(parseProducts({ results: [{ productId: 523985, name: "Bulbasaur", extendedData: [] }] }).length, 0, "bare products stay out by default");

  const payload = toEnglishExtraPayload({ groupId: 23330, name: "My First Battle", publishedOn: "2023-09-01" }, mfb, products);
  assert.equal(payload.target, "mfb");
  assert.equal(payload.set.id, "tcgplayer-23330");
  assert.deepEqual(payload.cards.map((c) => [c.id, c.localId, c.name, c.variant, c.sortOrder]), [
    ["tcgplayer-523985", "", "Bulbasaur (Blue Border)", undefined, 1], ["tcgplayer-523986", "", "Grass Energy", undefined, 2],
  ]);
  const classic = ENGLISH_EXTRA_GROUPS.find((g) => g.groupId === 23323)!;
  assert.equal(classic.target, undefined, "Classic is a set of its own");
  // Its three decks all number their cards from 001, so they are listed deck by deck.
  const card = (productId: number, name: string, number: string) =>
    ({ productId, name, imageCount: 1, extendedData: [{ name: "Number", value: `${number}/034` }] });
  const decks = toEnglishExtraPayload({ groupId: 23323, name: "Trading Card Game Classic" }, classic, parseProducts({ results: [
    card(527985, "Squirtle", "001"), card(527936, "Charmander", "001"), card(527883, "Bulbasaur", "001"),
    card(528225, "VS Seeker (CLV)", "031"), card(527884, "Ivysaur", "002"), card(528207, "VS Seeker (CLC)", "031"),
    card(528028, "Super Scoop Up", "028"),
  ] }));
  assert.deepEqual(decks.cards.slice().sort((a, b) => a.sortOrder! - b.sortOrder!).map((c) => c.name),
    ["Bulbasaur", "Ivysaur", "VS Seeker (CLV)", "Charmander", "Super Scoop Up", "VS Seeker (CLC)", "Squirtle"]);
  const kit = ENGLISH_EXTRA_GROUPS.find((g) => g.groupId === 2069)!;
  assert.deepEqual(kit.exclude, ["tk-sm-r"]);
  assert.equal(new Set(ENGLISH_EXTRA_GROUPS.map((g) => g.groupId)).size, ENGLISH_EXTRA_GROUPS.length);
});

test("sendInSlices splits a slice that fails until it goes through", async () => {
  const sent: number[] = [];
  // The database times out on anything over 60 products.
  const send = async (slice: number[]) => {
    if (slice.length > 60) throw new Error("57014 statement timeout");
    sent.push(slice.length);
    return slice.length;
  };
  const items = Array.from({ length: 300 }, (_, i) => i);
  assert.equal(await sendInSlices(items, send, 250, 25), 300);
  assert.deepEqual(sent, [32, 31, 31, 31, 32, 31, 31, 31, 50], "250 halves until each piece fits; the last 50 goes whole");
  // Below the smallest slice the error stops the group, so the run records it.
  await assert.rejects(sendInSlices(items, async () => { throw new Error("down"); }, 250, 25), /down/);
});

test("parseGroupIds reads a comma list and rejects anything else", () => {
  assert.deepEqual(parseGroupIds("24837, 1938"), [24837, 1938]);
  assert.deepEqual(parseGroupIds("1938,x"), []);
  assert.deepEqual(parseGroupIds(null), []);
});

test("markReprints finds cards from other sets by their printed total", () => {
  const card = (productId: number, number: string, total?: string) => ({ productId, name: "Card", number, ...(total ? { total } : {}) });
  const ids = (cards: Parameters<typeof markReprints>[0]) => [...markReprints(cards)];
  // A set, with a secret rare, a gallery subset and an unnumbered energy.
  assert.deepEqual(ids([card(1, "001", "172"), card(2, "174", "172"), card(3, "TG01", "TG30"), card(4, "")]), []);
  // Stamped cards from many sets.
  assert.deepEqual(ids([card(1, "119", "145"), card(2, "28", "111"), card(3, "23", "156"), card(4, "XY202")]), [1, 2, 3, 4]);
  // Promos have no total; one stamped set card sits among them.
  assert.deepEqual(ids([card(1, "XY01"), card(2, "XY02"), card(3, "86", "146")]), [3]);
  assert.deepEqual(ids([]), []);
});

test("parseGroups leaves out the date TCGplayer makes up for undated groups", () => {
  assert.deepEqual(parseGroups({ results: [
    { groupId: 24204, name: "Pokemon Card Fan Club", publishedOn: "2026-12-22T20:00:09.3038293Z" },
    { groupId: 24956, name: "M7: Aura Seeker", publishedOn: "2026-11-27T00:00:00" },
  ] }), [
    { groupId: 24204, name: "Pokemon Card Fan Club" },
    { groupId: 24956, name: "M7: Aura Seeker", publishedOn: "2026-11-27" },
  ]);
});

test("the added reprint sets' price groups are listed once, apart from the extras", () => {
  const extras = ENGLISH_EXTRA_GROUPS.map((g) => g.groupId);
  assert.equal(new Set([...LINKED_PRICE_GROUPS, ...extras]).size, LINKED_PRICE_GROUPS.length + extras.length);
});
