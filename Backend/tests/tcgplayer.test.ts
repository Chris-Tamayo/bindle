// Run with: node --experimental-strip-types --test Backend/tests/tcgplayer.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  cleanCardName, japaneseSeries, splitCardName, parseGroups, parsePrices, parseProducts, processGroups, toJapaneseSetPayload, toPricePayload,
  variantName, type Fetch,
} from "../supabase/functions/_shared/tcgplayer.ts";

const number = (value: string) => ({ name: "Number", displayName: "Card Number", value });
const rarity = (value: string) => ({ name: "Rarity", displayName: "Rarity", value });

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
    { productId: 735176, name: "Accelgor", number: "011", rarity: "Uncommon", imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/735176" },
    { productId: 735178, name: "Ninetales", number: "013", rarity: "Uncommon", imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/735178" },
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
  assert.equal(series("Silver Deck Kit"), "Other");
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
