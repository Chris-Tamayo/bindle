// TCGplayer catalog through tcgcsv.com, a free daily mirror of TCGplayer's
// catalog API (https://tcgcsv.com, "permission is implicit"; send an
// identifiable User-Agent and pause between requests). Pure TypeScript with no
// imports, so it runs in the Deno edge runtime and in Node's test runner.
//
// Used for:
//  - Japanese cards (category 85 "Pokemon Japan"): English card names,
//    English set names, an image for every card and USD prices. TCGdex's
//    Japanese data is mostly Japanese-script names with no images.
//  - English images TCGdex doesn't have (category 3 "Pokemon"): Trainer
//    Gallery, Shiny Vault, McDonald's, MEP promos, trainer kits...

export const TCGCSV_BASE = "https://tcgcsv.com/tcgplayer";
export const CATEGORY = { en: 3, ja: 85 } as const;
export const USER_AGENT = "BindleCatalog/1.0 (Pokemon binder app; daily sync)";
/** Image "base" stored in cards.image_base; the app appends a size suffix (see CardRef.imageURL). */
export const TCGPLAYER_IMAGE_BASE = "https://tcgplayer-cdn.tcgplayer.com/product/";

export interface Group {
  groupId: number;
  name: string;
  abbreviation?: string;
  publishedOn?: string; // YYYY-MM-DD
}

export interface ProductCard {
  productId: number;
  /**
   * Card name without the " - 013/078" number TCGplayer adds. A printing label
   * stays ("Blissey (Mirror Holofoil)"): TCGplayer lists each printing as its own
   * product, so the label is what tells two cards with the same number apart.
   */
  name: string;
  /** That printing label on its own, e.g. "Mirror Holofoil", "Poke Ball Pattern"; stored in cards.variant. */
  variant?: string;
  /**
   * Printed number without the set total: "013", "TG01", "SV001". Empty for
   * cards printed without one (vintage Japanese sets, some promos).
   */
  number: string;
  /** The set total printed after the number: "102" of "4/102", "73" of "013/073", "TG30" of "TG01/TG30". */
  total?: string;
  /** TCGplayer's card type ("Grass", "Trainer", "Energy"...), used to order numberless sets. */
  cardType?: string;
  rarity?: string;
  /** Missing when TCGplayer has no picture (imageCount 0); its CDN then answers 403. */
  imageBase?: string;
}

export interface PriceRow {
  productId: number;
  variant: string;
  market: number;
  low?: number;
  mid?: number;
  high?: number;
}

export type Fetch = (url: string) => Promise<{ ok: boolean; status: number; json(): Promise<unknown> }>;

function str(value: unknown): string | undefined {
  return typeof value === "string" && value.trim() !== "" ? value.trim() : undefined;
}

function results(json: unknown): Record<string, unknown>[] {
  const list = (json as Record<string, unknown> | null)?.results;
  return Array.isArray(list) ? list.filter((x): x is Record<string, unknown> => !!x && typeof x === "object") : [];
}

export function parseGroups(json: unknown): Group[] {
  return results(json).flatMap((g) => {
    const groupId = typeof g.groupId === "number" ? g.groupId : NaN;
    const name = str(g.name);
    if (!Number.isInteger(groupId) || !name) return [];
    // A real date is a day at midnight ("2026-11-27T00:00:00"). For a group
    // without one TCGplayer sends the moment it was asked
    // ("2026-12-22T20:00:09.3038293Z"), a new "release date" every day.
    const published = str(g.publishedOn)?.match(/^(\d{4}-\d{2}-\d{2})(T00:00:00(\.0+)?Z?)?$/)?.[1];
    return [{
      groupId,
      name,
      ...(str(g.abbreviation) ? { abbreviation: str(g.abbreviation) } : {}),
      ...(published ? { publishedOn: published } : {}),
    }];
  });
}

function extended(product: Record<string, unknown>, field: string): string | undefined {
  const data = Array.isArray(product.extendedData) ? product.extendedData : [];
  for (const item of data) {
    const entry = item as Record<string, unknown>;
    if (entry?.name === field) return str(entry.value);
  }
  return undefined;
}

/**
 * Parenthesized printing labels TCGplayer adds to names of separate printings:
 * "(Mirror Holofoil)", "(Poke Ball Pattern)", "(Master Ball Pattern)", "(Reverse Holofoil)",
 * "(Cosmos Holo)", "(Stamped)"... Character labels such as "(Professor Sada)" are kept.
 */
const VARIANT_LABEL = /\b(holo|holofoil|foil|pattern|ball|reverse|mirror|stamp|stamped|cosmos|cracked ice|non-holo|1st edition|unlimited|shadowless|staff|prerelease)\b/i;
const NUMBER_SUFFIX = /\s+-\s+[A-Z]{0,6}-?\d+[a-z]?(?:\/[A-Z0-9-]{1,10})?(?=\s|$)/gi;

/**
 * Cleans a TCGplayer product name and finds its printing label:
 * "Ninetales - 013/078" -> "Ninetales"; "Watchog - 071/086 (Poke Ball Pattern)" ->
 * "Watchog (Poke Ball Pattern)", variant "Poke Ball Pattern".
 */
export function splitCardName(name: string, printed?: string): { name: string; variant?: string } {
  let out = name.trim();
  if (printed) {
    const escaped = printed.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    out = out.replace(new RegExp(`\\s*-\\s*${escaped}(?=\\s|$)`, "i"), "");
  }
  out = out.replace(NUMBER_SUFFIX, "");
  const labels = [...out.matchAll(/\(([^()]*)\)/g)].map((m) => m[1].trim()).filter((inner) => VARIANT_LABEL.test(inner));
  out = out.replace(/\s{2,}/g, " ").trim() || name.trim();
  return labels.length ? { name: out, variant: labels.join(", ") } : { name: out };
}

/** Card name; see splitCardName. */
export function cleanCardName(name: string, printed?: string): string {
  return splitCardName(name, printed).name;
}

/** Fields TCGplayer only gives single cards, never sealed product. */
const CARD_FIELDS = ["CardType", "HP", "Rarity", "Stage"];

export interface ParseOptions {
  /**
   * Keep products with no card fields at all (some English groups, such as My
   * First Battle, list cards with nothing but a name). Sealed products must
   * then be left out by id.
   */
  acceptBare?: boolean;
  skipProducts?: readonly number[];
}

/**
 * Products that are single cards, with name, number, rarity and image. A card
 * with no printed number is kept when TCGplayer gives it card fields (rarity,
 * type, HP): vintage Japanese sets have no numbers at all. Sealed products
 * have neither, so they stay out.
 */
export function parseProducts(json: unknown, options: ParseOptions = {}): ProductCard[] {
  const skip = new Set(options.skipProducts ?? []);
  const cards = results(json).flatMap((p) => {
    const productId = typeof p.productId === "number" ? p.productId : NaN;
    const rawName = str(p.name);
    if (!Number.isInteger(productId) || !rawName || skip.has(productId)) return [];
    const printed = extended(p, "Number");
    const isCard = CARD_FIELDS.some((field) => extended(p, field) !== undefined);
    if (!printed && !isCard && !options.acceptBare) return [];
    const number = printed ? printed.split("/")[0].trim() : "";
    if (printed && !number) return [];
    // "13/73" and "013/073" are the same set.
    const total = printed?.split("/")[1]?.trim().replace(/^0+(?=\d)/, "");
    const rarity = extended(p, "Rarity");
    const cardType = extended(p, "CardType");
    const { name, variant } = splitCardName(rawName, printed);
    // tcgcsv lists an imageUrl even when TCGplayer has no picture; imageCount says whether one exists.
    const hasImage = typeof p.imageCount === "number" ? p.imageCount > 0 : Boolean(str(p.imageUrl));
    return [{
      productId,
      name,
      ...(variant ? { variant } : {}),
      number,
      ...(total ? { total } : {}),
      ...(rarity && rarity.toLowerCase() !== "none" ? { rarity } : {}),
      ...(cardType ? { cardType } : {}),
      ...(hasImage ? { imageBase: `${TCGPLAYER_IMAGE_BASE}${productId}` } : {}),
    }];
  });
  return uniqueLetterNumbers(cards);
}

/**
 * Some promos are printed with a code and no digits ("M-P", "S-P"), so a whole
 * group shares one "number". Each gets its own, in product id order: "M-P 1",
 * "M-P 2"... TCGplayer ids only grow, so a card keeps its number when new
 * promos are added. Numbers with digits, and empty numbers, are left alone.
 */
export function uniqueLetterNumbers(cards: ProductCard[]): ProductCard[] {
  const shared = new Map<string, number[]>();
  for (const card of cards) {
    if (card.number && !/\d/.test(card.number)) shared.set(card.number, [...(shared.get(card.number) ?? []), card.productId]);
  }
  return cards.map((card) => {
    const ids = shared.get(card.number);
    if (!ids || ids.length < 2) return card;
    const index = [...ids].sort((a, b) => a - b).indexOf(card.productId) + 1;
    return { ...card, number: `${card.number} ${index}` };
  });
}

/**
 * Product ids that are reprints of cards from other sets, with the original
 * name and number (league stamps, prize packs, championship decks). A set's
 * cards share one printed total; a list of reprints mixes many sets' totals.
 *  - Under half of the numbered cards share a total: every card is a reprint.
 *  - Otherwise only the cards with another set's total ("86/146" among promos
 *    printed without one). Subsets with their own letters ("TG01/TG30") belong.
 */
export function markReprints(cards: ProductCard[]): Set<number> {
  const numbered = cards.filter((c) => c.number !== "" && !/[A-Z]/i.test(c.total ?? ""));
  const counts = new Map<string, number>();
  for (const { total = "" } of numbered) counts.set(total, (counts.get(total) ?? 0) + 1);
  const [main, count] = [...counts].sort((a, b) => b[1] - a[1])[0] ?? ["", 0];
  const mixed = count * 2 < numbered.length;
  return new Set((mixed ? cards : numbered.filter((c) => c.total && c.total !== main)).map((c) => c.productId));
}

/** Pokémon first, then Trainers, then Energy, as printed sets run. */
function typeRank(card: ProductCard): number {
  const type = (card.cardType ?? "").toLowerCase();
  if (type.includes("trainer")) return 1;
  if (type.includes("energy") || /\benergy\b/i.test(card.name)) return 2;
  return 0;
}

/**
 * Set order for cards printed without a number: Pokémon by name, then
 * Trainers, then Energy, with product id as the last tie-break so the order
 * is stable. TCGplayer gives no Pokédex numbers to sort by. Returns
 * productId -> position (1-based).
 */
export function numberlessOrder(cards: ProductCard[]): Map<number, number> {
  const numberless = cards.filter((c) => c.number === "");
  numberless.sort((a, b) =>
    typeRank(a) - typeRank(b) || a.name.localeCompare(b.name, "en") || a.productId - b.productId);
  return new Map(numberless.map((c, i) => [c.productId, i + 1]));
}

function money(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value) && value > 0 ? Math.round(value * 100) / 100 : undefined;
}

/** Market price per product and printing ("Normal", "Holofoil", "Reverse Holofoil"). Missing prices are left out. */
export function parsePrices(json: unknown): PriceRow[] {
  return results(json).flatMap((p) => {
    const productId = typeof p.productId === "number" ? p.productId : NaN;
    const variant = str(p.subTypeName) ?? "Normal";
    const market = money(p.marketPrice) ?? money(p.midPrice);
    if (!Number.isInteger(productId) || market === undefined) return [];
    return [{
      productId, variant, market,
      ...(money(p.lowPrice) !== undefined ? { low: money(p.lowPrice) } : {}),
      ...(money(p.midPrice) !== undefined ? { mid: money(p.midPrice) } : {}),
      ...(money(p.highPrice) !== undefined ? { high: money(p.highPrice) } : {}),
    }];
  });
}

/**
 * Era of a Japanese group from its set code ("M7: Aura Seeker" -> "Mega Evolution"),
 * used as series_name so Japanese sets group like English ones. Only a real,
 * numbered code counts: a group without one gets no series here, and its era is
 * looked up and added to Backend/catalog/verified-sets.csv instead.
 */
export function japaneseSeries(group: Group): string | undefined {
  if (!group.name.includes(":")) return /promo/i.test(group.name) ? "Promos" : undefined;
  const code = (group.name.split(":")[0] ?? "").trim().toUpperCase();
  if (/^M\d+[A-Z]*$/.test(code)) return "Mega Evolution";
  if (/^SV\d+[A-Z]*$/.test(code)) return "Scarlet & Violet";
  if (/^SM\d+[A-Z]?\+?$/.test(code)) return "Sun & Moon";
  if (/^S\d+[A-Z]?$/.test(code)) return "Sword & Shield";
  if (/^(XY|CP)\d+/.test(code)) return "XY";
  if (/^BW\d+$/.test(code)) return "Black & White";
  if (/^PT\d+$/.test(code)) return "Platinum";
  if (/^DP\d+$/.test(code)) return "Diamond & Pearl";
  if (/^L\d+$/.test(code)) return "HeartGold & SoulSilver";
  return undefined;
}

export interface JapaneseSetPayload {
  language: "ja";
  source: "tcgplayer";
  set: { id: string; name: string; serie?: { name: string }; releaseDate?: string; cardCount?: { total: number } };
  cards: {
    id: string; localId: string; name: string; variant?: string; rarity?: string; image?: string; tcgplayerId: number;
    /** Position in the set for cards printed without a number. */
    sortOrder?: number;
  }[];
}

/**
 * Key for "the same card in another printing": its number, or for a card
 * without one, its name without the printing label.
 */
function twinKey(p: ProductCard): string {
  return p.number !== "" ? `#${p.number}` : `name:${p.name.replace(/\s*\([^()]*\)\s*$/, "").toLowerCase()}`;
}

export const setIdFor = (group: Group) => `tcgplayer-${group.groupId}`;
export const cardIdFor = (product: ProductCard) => `tcgplayer-${product.productId}`;

/** A Japanese group as the payload `ingest_tcgplayer_set` expects. */
export function toJapaneseSetPayload(group: Group, products: ProductCard[]): JapaneseSetPayload {
  const series = japaneseSeries(group);
  // TCGplayer often has a picture for the plain printing but not its Mirror /
  // Poke Ball / Master Ball twin. Same artwork, so the twin borrows it.
  const imageByTwin = new Map<string, string>();
  for (const p of products) {
    if (p.imageBase && (!p.variant || !imageByTwin.has(twinKey(p)))) imageByTwin.set(twinKey(p), p.imageBase);
  }
  const order = numberlessOrder(products);
  return {
    language: "ja",
    source: "tcgplayer",
    set: {
      id: setIdFor(group),
      name: group.name,
      ...(series ? { serie: { name: series } } : {}),
      ...(group.publishedOn ? { releaseDate: group.publishedOn } : {}),
      cardCount: { total: products.length },
    },
    cards: products.map((p) => ({
      id: cardIdFor(p),
      localId: p.number,
      name: p.name,
      ...(p.variant ? { variant: p.variant } : {}),
      ...(p.rarity ? { rarity: p.rarity } : {}),
      ...((p.imageBase ?? imageByTwin.get(twinKey(p))) ? { image: p.imageBase ?? imageByTwin.get(twinKey(p)) } : {}),
      tcgplayerId: p.productId,
      ...(order.has(p.productId) ? { sortOrder: order.get(p.productId) } : {}),
    })),
  };
}

/** Prices for a Japanese group in the shape `ingest_card_prices` takes (keyed by our tcgdex_id column). */
export function toPricePayload(language: "en" | "ja", setId: string, prices: PriceRow[]) {
  const byCard = new Map<number, PriceRow[]>();
  for (const row of prices) byCard.set(row.productId, [...(byCard.get(row.productId) ?? []), row]);
  return {
    language,
    set: setId,
    cards: [...byCard.entries()].map(([productId, rows]) => ({
      tcgdexId: `tcgplayer-${productId}`,
      prices: rows.map((r) => ({
        source: "tcgplayer", currency: "USD", variant: variantName(r.variant), market: r.market,
        ...(r.low !== undefined ? { low: r.low } : {}),
        ...(r.mid !== undefined ? { mid: r.mid } : {}),
        ...(r.high !== undefined ? { high: r.high } : {}),
      })),
    })),
  };
}

/** "Reverse Holofoil" -> "reverse-holofoil", matching the variant names TCGdex uses for TCGplayer prices. */
export function variantName(subType: string): string {
  return subType.trim().toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "normal";
}

async function getJSON(fetchImpl: Fetch, url: string): Promise<unknown> {
  const response = await fetchImpl(url);
  if (!response.ok) throw new Error(`tcgcsv ${response.status} for ${url}`);
  return response.json();
}

const pause = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/** How a set's ingest went, for ingestion_runs: fine, fine on the second try, or failed twice. */
export type RunStatus = "ok" | "retried" | "error";
export type ReportRun = (set: string, status: Exclude<RunStatus, "ok">, error: string) => Promise<void>;

export interface GroupBatchOptions {
  language: "en" | "ja";
  offset?: number;
  limit?: number;
  /** Only the newest N groups by publish date (daily job). Overrides offset. */
  recent?: number;
  /** Wrap the offset around the group list (daily rotation through older groups). */
  wrapOffset?: boolean;
  /** Exactly these groups (the English extras). Overrides offset and recent. */
  groupIds?: readonly number[];
  /** Groups never processed in this mode (the extras, in the English images job). */
  skipGroupIds?: readonly number[];
  fetchImpl: Fetch;
  /** Called once per group with its card products and prices. Returns how many rows were written. */
  write: (group: Group, products: ProductCard[], prices: PriceRow[]) => Promise<number>;
  /** Overrides how a group's products are read (the extras keep bare cards). */
  parse?: (group: Group, json: unknown) => ProductCard[];
  withPrices?: boolean;
  /** Fetch only /prices (no products): the nightly price refresh of cards already loaded. */
  pricesOnly?: boolean;
  base?: string;
  /** Pause between tcgcsv requests, as its FAQ asks. */
  delayMs?: number;
  /** Records a group that needed a retry or failed twice (ingestion_runs). Its own failures are ignored. */
  report?: ReportRun;
}

export interface GroupBatchResult {
  language: "en" | "ja";
  totalGroups: number;
  processed: { group: number; name: string; cards: number; retried?: boolean; error?: string }[];
  nextOffset: number | null;
}

const message = (error: unknown) => (error instanceof Error ? error.message : String(error));

/**
 * Runs `work`, and once more after a pause if it throws. Reports a retry or a
 * second failure through `report`, which may itself fail without stopping the batch.
 */
export async function withRetry<T>(
  set: string, work: () => Promise<T>, report: ReportRun | undefined, pauseMs: number,
): Promise<{ value?: T; retried: boolean; error?: string }> {
  try {
    return { value: await work(), retried: false };
  } catch (first) {
    await pause(pauseMs);
    try {
      const value = await work();
      await report?.(set, "retried", message(first)).catch(() => undefined);
      return { value, retried: true };
    } catch (second) {
      await report?.(set, "error", message(second)).catch(() => undefined);
      return { retried: true, error: message(second) };
    }
  }
}

/**
 * Walks a slice of a category's groups (oldest first, so offsets are stable).
 * A failing group is retried once, then recorded and skipped.
 */
export async function processGroups(options: GroupBatchOptions): Promise<GroupBatchResult> {
  const base = options.base ?? TCGCSV_BASE;
  const category = CATEGORY[options.language];
  const delay = options.delayMs ?? 250;
  const skip = new Set(options.skipGroupIds ?? []);
  const groups = parseGroups(await getJSON(options.fetchImpl, `${base}/${category}/groups`))
    .filter((g) => !skip.has(g.groupId))
    .sort((a, b) => (a.publishedOn ?? "").localeCompare(b.publishedOn ?? "") || a.groupId - b.groupId);
  const limit = Math.max(1, Math.min(options.limit ?? 10, 50));
  const offset = Math.max(0, options.offset ?? 0);
  const start = options.recent
    ? Math.max(0, groups.length - options.recent)
    : options.wrapOffset ? offset % Math.max(groups.length, 1) : offset;
  const end = options.recent ? groups.length : Math.min(groups.length, start + limit);
  // A rotation slice that runs past the end continues from the start.
  const slice = options.groupIds
    ? groups.filter((g) => options.groupIds!.includes(g.groupId))
    : options.wrapOffset && !options.recent
      ? [...groups.slice(start, start + limit), ...groups.slice(0, Math.max(0, start + limit - groups.length))]
      : groups.slice(start, end);
  const parse = options.parse ?? ((_group: Group, json: unknown) => parseProducts(json));

  const processed: GroupBatchResult["processed"] = [];
  for (const group of slice) {
    const outcome = await withRetry(setIdFor(group), async () => {
      await pause(delay);
      const products = options.pricesOnly
        ? []
        : parse(group, await getJSON(options.fetchImpl, `${base}/${category}/${group.groupId}/products`));
      let prices: PriceRow[] = [];
      if (options.withPrices || options.pricesOnly) {
        await pause(delay);
        prices = parsePrices(await getJSON(options.fetchImpl, `${base}/${category}/${group.groupId}/prices`));
      }
      return await options.write(group, products, prices);
    }, options.report, delay * 4);
    processed.push({
      group: group.groupId, name: group.name, cards: outcome.value ?? 0,
      ...(outcome.retried ? { retried: true } : {}),
      ...(outcome.error !== undefined ? { error: outcome.error } : {}),
    });
  }
  return {
    language: options.language,
    totalGroups: groups.length,
    processed,
    nextOffset: options.groupIds || options.recent || options.wrapOffset || end >= groups.length ? null : end,
  };
}

// English cards TCGdex lists none of ---------------------------------------
// TCGdex counts these sets but lists few or no cards (Docs: catalog audit
// 2026-12-10). Their TCGplayer groups fill them in as English cards with
// TCGplayer ids. `target` is the TCGdex set to fill; without one the group
// becomes its own set. `exclude` names sets whose cards share the group
// (a trainer kit's other deck), so they are never copied in.

export interface ExtraGroup {
  groupId: number;
  name: string;
  target?: string;
  exclude?: readonly string[];
  /** Sealed products in a group whose cards carry no card fields. */
  skipProducts?: readonly number[];
  acceptBare?: boolean;
  /**
   * Decks in one group that each number their cards from 1, in set order: the
   * label TCGplayer puts on names the decks share, and the deck's first product id.
   * `also` lists products filed among another deck's.
   */
  decks?: readonly { label: string; firstProduct: number; also?: readonly number[] }[];
}

export const ENGLISH_EXTRA_GROUPS: readonly ExtraGroup[] = [
  { groupId: 1528, name: "Jumbo Cards", target: "jumbo" },
  { groupId: 24493, name: "e-Reader Sample Cards" },
  {
    groupId: 23323, name: "Trading Card Game Classic",
    decks: [
      { label: "(CLV)", firstProduct: 527883 }, // Venusaur
      { label: "(CLC)", firstProduct: 527936, also: [528028] }, // Charizard, with its Super Scoop Up
      { label: "(CLB)", firstProduct: 527985 }, // Blastoise
    ],
  },
  { groupId: 23330, name: "My First Battle", target: "mfb", acceptBare: true, skipProducts: [520781, 520782] },
  { groupId: 2069, name: "SM Trainer Kit: Lycanroc & Alolan Raichu", target: "tk-sm-l", exclude: ["tk-sm-r"], skipProducts: [152815] },
];

/**
 * Groups that price the sets added from CardCorpus. Those cards are already
 * loaded with a link to their own product, so only prices are read.
 */
export const LINKED_PRICE_GROUPS: readonly number[] = [
  2282, // World Championship Decks
  22880, // Prize Pack Series Cards
  3179, 23266, 23561, // Trick or Trade 2022 to 2024
  1853, // EX Battle Stadium
  2155, // Countdown Calendar
  2175, // Burger King
  2205, // Pikachu World Collection
  2776, // First Partner Pack
  24938, // McDonald's 2026
];

export interface EnglishExtraPayload {
  language: "en";
  group: number;
  target?: string;
  exclude: string[];
  set: { id: string; name: string; releaseDate?: string };
  cards: JapaneseSetPayload["cards"];
}

/** Set order for a group of decks that share numbers: deck by deck, then by number. */
function deckOrder(products: readonly ProductCard[], decks: NonNullable<ExtraGroup["decks"]>): Map<number, number> {
  return new Map(products.map((p) => {
    const labeled = decks.findIndex((d) => p.name.includes(d.label) || d.also?.includes(p.productId));
    const deck = labeled >= 0 ? labeled : decks.filter((d) => p.productId >= d.firstProduct).length - 1;
    return [p.productId, (Math.max(deck, 0) + 1) * 100 + (parseInt(p.number, 10) || 0)];
  }));
}

/** An extra English group as the payload `ingest_tcgplayer_extras` expects. */
export function toEnglishExtraPayload(group: Group, extra: ExtraGroup, products: ProductCard[]): EnglishExtraPayload {
  const order = extra.decks ? deckOrder(products, extra.decks) : numberlessOrder(products);
  return {
    language: "en",
    group: group.groupId,
    ...(extra.target ? { target: extra.target } : {}),
    exclude: [...(extra.exclude ?? [])],
    set: { id: setIdFor(group), name: group.name, ...(group.publishedOn ? { releaseDate: group.publishedOn } : {}) },
    cards: products.map((p) => ({
      id: cardIdFor(p),
      localId: p.number,
      name: p.name,
      ...(p.variant ? { variant: p.variant } : {}),
      ...(p.rarity ? { rarity: p.rarity } : {}),
      ...(p.imageBase ? { image: p.imageBase } : {}),
      tcgplayerId: p.productId,
      ...(order.has(p.productId) ? { sortOrder: order.get(p.productId) } : {}),
    })),
  };
}

/**
 * Sends `items` in slices of `size`. A slice that fails (a database statement
 * timeout on a big multi-set group) is split in half and each half sent on
 * its own, down to `minSize`; only then does the error stop the group. Returns
 * the sum of what each send returned.
 */
export async function sendInSlices<T>(
  items: readonly T[], send: (slice: T[]) => Promise<number>, size = 250, minSize = 25,
): Promise<number> {
  const sendOne = async (slice: T[]): Promise<number> => {
    try {
      return await send(slice);
    } catch (error) {
      if (slice.length <= minSize) throw error;
      const half = Math.ceil(slice.length / 2);
      return (await sendOne(slice.slice(0, half))) + (await sendOne(slice.slice(half)));
    }
  };
  let total = 0;
  for (let i = 0; i < items.length; i += size) total += await sendOne(items.slice(i, i + size));
  return total;
}

/** Group ids from a "groups=1938,24837" query value; empty when absent or malformed. */
export function parseGroupIds(value: string | null): number[] {
  if (!value) return [];
  const ids = value.split(",").map((v) => Number(v.trim()));
  return ids.every((id) => Number.isInteger(id) && id > 0) ? ids : [];
}
