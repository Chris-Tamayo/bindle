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
  /** Printed number without the set total: "013", "TG01", "SV001". */
  number: string;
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
    const published = str(g.publishedOn)?.slice(0, 10);
    return [{
      groupId,
      name,
      ...(str(g.abbreviation) ? { abbreviation: str(g.abbreviation) } : {}),
      ...(published && /^\d{4}-\d{2}-\d{2}$/.test(published) ? { publishedOn: published } : {}),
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

/** Products that are single cards (they have a printed number), with name, number, rarity and image. */
export function parseProducts(json: unknown): ProductCard[] {
  return results(json).flatMap((p) => {
    const productId = typeof p.productId === "number" ? p.productId : NaN;
    const rawName = str(p.name);
    const printed = extended(p, "Number");
    if (!Number.isInteger(productId) || !rawName || !printed) return [];
    const number = printed.split("/")[0].trim();
    if (!number) return [];
    const rarity = extended(p, "Rarity");
    const { name, variant } = splitCardName(rawName, printed);
    // tcgcsv lists an imageUrl even when TCGplayer has no picture; imageCount says whether one exists.
    const hasImage = typeof p.imageCount === "number" ? p.imageCount > 0 : Boolean(str(p.imageUrl));
    return [{
      productId,
      name,
      ...(variant ? { variant } : {}),
      number,
      ...(rarity && rarity.toLowerCase() !== "none" ? { rarity } : {}),
      ...(hasImage ? { imageBase: `${TCGPLAYER_IMAGE_BASE}${productId}` } : {}),
    }];
  });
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
 * Era of a Japanese group from its code prefix ("M7: Aura Seeker" -> "Mega Evolution").
 * Used as series_name so Japanese sets group like English ones.
 */
export function japaneseSeries(group: Group): string | undefined {
  const code = (group.name.split(":")[0] ?? "").trim().toUpperCase();
  if (!group.name.includes(":")) return /promo/i.test(group.name) ? "Promos" : "Other";
  if (/^M(\d|[A-Z]|$)/.test(code) || code.startsWith("MEGA")) return "Mega Evolution";
  if (/^SV/.test(code)) return "Scarlet & Violet";
  if (/^SM/.test(code)) return "Sun & Moon";
  if (/^S(\d|[A-Z]|$)/.test(code)) return "Sword & Shield";
  if (/^(XY|CP)/.test(code)) return "XY";
  if (/^BW/.test(code)) return "Black & White";
  if (/^(PT|DPT)/.test(code)) return "Platinum";
  if (/^DP/.test(code)) return "Diamond & Pearl";
  if (/^(L|LL)\d/.test(code)) return "HeartGold & SoulSilver";
  if (/^(ADV|PCG)/.test(code)) return "EX";
  if (/^E\d/.test(code)) return "e-Card";
  return undefined;
}

export interface JapaneseSetPayload {
  language: "ja";
  source: "tcgplayer";
  set: { id: string; name: string; serie?: { name: string }; releaseDate?: string; cardCount?: { total: number } };
  cards: { id: string; localId: string; name: string; variant?: string; rarity?: string; image?: string; tcgplayerId: number }[];
}

export const setIdFor = (group: Group) => `tcgplayer-${group.groupId}`;
export const cardIdFor = (product: ProductCard) => `tcgplayer-${product.productId}`;

/** A Japanese group as the payload `ingest_tcgplayer_set` expects. */
export function toJapaneseSetPayload(group: Group, products: ProductCard[]): JapaneseSetPayload {
  const series = japaneseSeries(group);
  // TCGplayer often has a picture for the plain printing but not its Mirror /
  // Poke Ball / Master Ball twin. Same artwork, so the twin borrows it.
  const imageByNumber = new Map<string, string>();
  for (const p of products) {
    if (p.imageBase && (!p.variant || !imageByNumber.has(p.number))) imageByNumber.set(p.number, p.imageBase);
  }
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
      ...((p.imageBase ?? imageByNumber.get(p.number)) ? { image: p.imageBase ?? imageByNumber.get(p.number) } : {}),
      tcgplayerId: p.productId,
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

export interface GroupBatchOptions {
  language: "en" | "ja";
  offset?: number;
  limit?: number;
  /** Only the newest N groups by publish date (daily job). Overrides offset. */
  recent?: number;
  /** Wrap the offset around the group list (daily rotation through older groups). */
  wrapOffset?: boolean;
  fetchImpl: Fetch;
  /** Called once per group with its card products and prices. Returns how many rows were written. */
  write: (group: Group, products: ProductCard[], prices: PriceRow[]) => Promise<number>;
  withPrices?: boolean;
  /** Fetch only /prices (no products): the nightly price refresh of cards already loaded. */
  pricesOnly?: boolean;
  base?: string;
  /** Pause between tcgcsv requests, as its FAQ asks. */
  delayMs?: number;
}

export interface GroupBatchResult {
  language: "en" | "ja";
  totalGroups: number;
  processed: { group: number; name: string; cards: number; error?: string }[];
  nextOffset: number | null;
}

/**
 * Walks a slice of a category's groups (oldest first, so offsets are stable).
 * One failing group is recorded and skipped.
 */
export async function processGroups(options: GroupBatchOptions): Promise<GroupBatchResult> {
  const base = options.base ?? TCGCSV_BASE;
  const category = CATEGORY[options.language];
  const delay = options.delayMs ?? 250;
  const groups = parseGroups(await getJSON(options.fetchImpl, `${base}/${category}/groups`))
    .sort((a, b) => (a.publishedOn ?? "").localeCompare(b.publishedOn ?? "") || a.groupId - b.groupId);
  const limit = Math.max(1, Math.min(options.limit ?? 10, 50));
  const offset = Math.max(0, options.offset ?? 0);
  const start = options.recent
    ? Math.max(0, groups.length - options.recent)
    : options.wrapOffset ? offset % Math.max(groups.length, 1) : offset;
  const end = options.recent ? groups.length : Math.min(groups.length, start + limit);

  const processed: GroupBatchResult["processed"] = [];
  for (const group of groups.slice(start, end)) {
    try {
      await pause(delay);
      const products = options.pricesOnly
        ? []
        : parseProducts(await getJSON(options.fetchImpl, `${base}/${category}/${group.groupId}/products`));
      let prices: PriceRow[] = [];
      if (options.withPrices || options.pricesOnly) {
        await pause(delay);
        prices = parsePrices(await getJSON(options.fetchImpl, `${base}/${category}/${group.groupId}/prices`));
      }
      processed.push({ group: group.groupId, name: group.name, cards: await options.write(group, products, prices) });
    } catch (error) {
      processed.push({ group: group.groupId, name: group.name, cards: 0, error: error instanceof Error ? error.message : String(error) });
    }
  }
  return {
    language: options.language,
    totalGroups: groups.length,
    processed,
    nextOffset: options.recent || options.wrapOffset || end >= groups.length ? null : end,
  };
}
