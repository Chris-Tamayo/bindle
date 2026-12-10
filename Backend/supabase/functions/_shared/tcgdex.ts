// TCGdex ingestion helpers (PRD: Ingestion). Pure TypeScript with no imports,
// so it runs in the Deno edge runtime and in Node's test runner.
// TCGdex is community-run with no SLA: the app never calls it live; this job
// copies it into our database.

export const TCGDEX_BASE = "https://api.tcgdex.net/v2";
export const LANGUAGES = ["en", "ja"] as const;
export type Language = (typeof LANGUAGES)[number];

/**
 * TCGdex's plain /sets list is not in release order for every language (the
 * Japanese list ends with 2021-22 sets), so ask for it sorted oldest first.
 * Offsets then stay stable and `recent` really takes the newest sets.
 */
export const SET_LIST_QUERY = "?sort:field=releaseDate&sort:order=ASC";

/**
 * TCGdex also lists the Pokémon TCG Pocket phone game (series `tcgp`), whose
 * cards were never printed. Bindle is for physical cards, so those sets are
 * never ingested. Pocket sets exist only in English TCGdex, with ids A1, A1a,
 * ..., B2a and promo sets P-A, P-B; Japanese ids are never matched by id.
 */
export const DIGITAL_ONLY_SERIES = ["tcgp"] as const;
const DIGITAL_ONLY_SET_ID = /^(?:[AB]\d+[a-z]?|P-[A-Z])$/;

/** True for an English TCG Pocket set id, so the set list can be filtered before any set is fetched. */
export function isDigitalOnlySetId(language: Language, id: string): boolean {
  return language === "en" && DIGITAL_ONLY_SET_ID.test(id);
}

/** True when a set belongs to a digital-only series (checked on the full set response). */
export function isDigitalOnlySeries(serieId: string | undefined): boolean {
  return serieId !== undefined && (DIGITAL_ONLY_SERIES as readonly string[]).includes(serieId);
}

export interface SetBrief {
  id: string;
  name: string;
}

export interface SetPayload {
  language: Language;
  set: {
    id: string;
    name: string;
    serie?: { id?: string; name?: string };
    releaseDate?: string;
    cardCount?: { total?: number; official?: number };
    /** TCGdex asset base for the set logo / symbol, without extension. */
    logo?: string;
    symbol?: string;
  };
  cards: { id: string; localId: string; name: string; image?: string }[];
}

export type Fetch = (url: string) => Promise<{ ok: boolean; status: number; json(): Promise<unknown> }>;
export type WriteSet = (payload: SetPayload) => Promise<number>;

export function isLanguage(value: unknown): value is Language {
  return typeof value === "string" && (LANGUAGES as readonly string[]).includes(value);
}

function str(value: unknown): string | undefined {
  return typeof value === "string" && value.trim() !== "" ? value.trim() : undefined;
}

function int(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value) ? Math.trunc(value) : undefined;
}

/** Normalizes TCGdex's /sets list, dropping malformed entries and digital-only (TCG Pocket) sets. */
export function parseSetList(json: unknown, language: Language = "en"): SetBrief[] {
  if (!Array.isArray(json)) return [];
  return json.flatMap((item) => {
    const id = str((item as Record<string, unknown>)?.id);
    const name = str((item as Record<string, unknown>)?.name);
    return id && name && !isDigitalOnlySetId(language, id) ? [{ id, name }] : [];
  });
}

/**
 * Turns a TCGdex /sets/{id} response into the payload `ingest_tcgdex_set` expects.
 * Returns null for malformed sets and for digital-only (TCG Pocket) sets.
 */
export function toSetPayload(language: Language, json: unknown): SetPayload | null {
  const raw = (json ?? {}) as Record<string, unknown>;
  const id = str(raw.id);
  const name = str(raw.name);
  if (!id || !name) return null;

  const serie = raw.serie as Record<string, unknown> | undefined;
  if (isDigitalOnlySeries(str(serie?.id))) return null;
  const serieFields = { ...(str(serie?.id) ? { id: str(serie?.id) } : {}), ...(str(serie?.name) ? { name: str(serie?.name) } : {}) };
  const count = raw.cardCount as Record<string, unknown> | undefined;
  const release = str(raw.releaseDate);
  const logo = str(raw.logo);
  const symbol = str(raw.symbol);

  const cards = (Array.isArray(raw.cards) ? raw.cards : []).flatMap((item) => {
    const card = item as Record<string, unknown>;
    const cardId = str(card?.id);
    const cardName = str(card?.name);
    if (!cardId || !cardName) return [];
    const image = str(card.image);
    return [{ id: cardId, localId: str(card.localId) ?? "", name: cardName, ...(image ? { image } : {}) }];
  });

  return {
    language,
    set: {
      id,
      name,
      ...(Object.keys(serieFields).length ? { serie: serieFields } : {}),
      ...(release && /^\d{4}-\d{2}-\d{2}$/.test(release) ? { releaseDate: release } : {}),
      ...(count ? { cardCount: { total: int(count.total), official: int(count.official) } } : {}),
      ...(logo ? { logo } : {}),
      ...(symbol ? { symbol } : {}),
    },
    cards,
  };
}

async function getJSON(fetchImpl: Fetch, url: string): Promise<unknown> {
  const response = await fetchImpl(url);
  if (!response.ok) throw new Error(`TCGdex ${response.status} for ${url}`);
  return response.json();
}

export interface BatchOptions {
  language: Language;
  /** Index into the set list to start from. */
  offset?: number;
  /** How many sets to process in this call. */
  limit?: number;
  /** Only the newest N sets (the daily job). Overrides offset. */
  recent?: number;
  /** Wrap the offset around the set list: the nightly rotation through older sets. */
  wrapOffset?: boolean;
  fetchImpl: Fetch;
  writeSet: WriteSet;
  base?: string;
  /** Records a set that needed a retry or failed twice (ingestion_runs). Its own failures are ignored. */
  report?: (set: string, status: "retried" | "error", error: string) => Promise<void>;
  /** Pause before retrying a failed set. */
  retryDelayMs?: number;
}

export interface BatchResult {
  language: Language;
  totalSets: number;
  processed: { set: string; cards: number; retried?: boolean; error?: string }[];
  /** Offset for the next call, or null when the list is done. */
  nextOffset: number | null;
}

const message = (error: unknown) => (error instanceof Error ? error.message : String(error));
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * The sets one call covers. `recent` takes the newest; a wrapped offset (the
 * nightly rotation) runs past the end back to the start, so every set comes
 * round in turn.
 */
export function selectSlice<T>(items: T[], options: { offset?: number; limit: number; recent?: number; wrapOffset?: boolean }): T[] {
  if (options.recent) return items.slice(Math.max(0, items.length - options.recent));
  if (!items.length) return [];
  const offset = Math.max(0, options.offset ?? 0);
  if (!options.wrapOffset) return items.slice(offset, offset + options.limit);
  const start = offset % items.length;
  const count = Math.min(options.limit, items.length);
  return [...items.slice(start, start + count), ...items.slice(0, Math.max(0, start + count - items.length))];
}

/**
 * Ingests a slice of a language's sets. A failing set is retried once, then
 * recorded and skipped, so a single bad response never blocks the rest.
 */
export async function ingestBatch(options: BatchOptions): Promise<BatchResult> {
  const base = options.base ?? TCGDEX_BASE;
  const sets = parseSetList(await getJSON(options.fetchImpl, `${base}/${options.language}/sets${SET_LIST_QUERY}`), options.language);
  const limit = Math.max(1, Math.min(options.limit ?? 20, 100));
  const start = options.recent ? Math.max(0, sets.length - options.recent) : Math.max(0, options.offset ?? 0);
  const end = options.recent ? sets.length : Math.min(sets.length, start + limit);
  const slice = selectSlice(sets, { offset: options.offset, limit, recent: options.recent, wrapOffset: options.wrapOffset });

  const processed: BatchResult["processed"] = [];
  for (const brief of slice) {
    const work = async () => {
      const url = `${base}/${options.language}/sets/${encodeURIComponent(brief.id)}`;
      const payload = toSetPayload(options.language, await getJSON(options.fetchImpl, url));
      if (!payload) throw new Error("malformed or digital-only set");
      return await options.writeSet(payload);
    };
    try {
      processed.push({ set: brief.id, cards: await work() });
    } catch (first) {
      await sleep(options.retryDelayMs ?? 1000);
      try {
        processed.push({ set: brief.id, cards: await work(), retried: true });
        await options.report?.(brief.id, "retried", message(first)).catch(() => undefined);
      } catch (second) {
        processed.push({ set: brief.id, cards: 0, retried: true, error: message(second) });
        await options.report?.(brief.id, "error", message(second)).catch(() => undefined);
      }
    }
  }

  return {
    language: options.language,
    totalSets: sets.length,
    processed,
    nextOffset: options.recent || options.wrapOffset || end >= sets.length ? null : end,
  };
}

// Prices (PRD: Prices, MVP = TCGdex embedded snapshot) ----------------------
// TCGdex only embeds pricing in single-card responses, so price ingestion
// fetches each card of a set. TCGplayer (USD) has one object per printing
// variant ("normal", "holofoil", "reverse-holofoil", ...); Cardmarket (EUR)
// has flat fields with "-holo" twins.

export interface PriceRow {
  source: "tcgplayer" | "cardmarket";
  currency: string;
  variant: string;
  market: number;
  low?: number;
  mid?: number;
  high?: number;
  updated?: string;
}

export interface CardPrices {
  tcgdexId: string;
  rarity?: string;
  /** Printings of the card, as `parseCardVariants` names them. Left out when TCGdex sends none. */
  variants?: string[];
  /** TCGplayer product id per printing, from variants_detailed[].thirdParty.tcgplayer. */
  tcgplayerIds?: Record<string, number>;
  prices: PriceRow[];
}

export interface PricePayload {
  language: Language;
  set: string;
  cards: CardPrices[];
}

export type WritePrices = (payload: PricePayload) => Promise<number>;

function price(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value) && value > 0 ? Math.round(value * 100) / 100 : undefined;
}

function isoDate(value: unknown): string | undefined {
  const text = str(value);
  return text && !Number.isNaN(Date.parse(text)) ? text : undefined;
}

/** Reads the pricing block of a TCGdex /cards/{id} response. Missing prices are left out, never zero. */
export function parseCardPrices(json: unknown): CardPrices | null {
  const raw = (json ?? {}) as Record<string, unknown>;
  const tcgdexId = str(raw.id);
  if (!tcgdexId) return null;
  const pricing = (raw.pricing ?? {}) as Record<string, unknown>;
  const prices: PriceRow[] = [];

  const tcgplayer = pricing.tcgplayer as Record<string, unknown> | undefined;
  if (tcgplayer && typeof tcgplayer === "object") {
    const currency = str(tcgplayer.unit) ?? "USD";
    const updated = isoDate(tcgplayer.updated);
    for (const [variant, value] of Object.entries(tcgplayer)) {
      if (!value || typeof value !== "object" || Array.isArray(value)) continue;
      const v = value as Record<string, unknown>;
      const market = price(v.marketPrice) ?? price(v.midPrice);
      if (market === undefined) continue;
      prices.push({
        source: "tcgplayer", currency, variant, market,
        ...(price(v.lowPrice) !== undefined ? { low: price(v.lowPrice) } : {}),
        ...(price(v.midPrice) !== undefined ? { mid: price(v.midPrice) } : {}),
        ...(price(v.highPrice) !== undefined ? { high: price(v.highPrice) } : {}),
        ...(updated ? { updated } : {}),
      });
    }
  }

  const cardmarket = pricing.cardmarket as Record<string, unknown> | undefined;
  if (cardmarket && typeof cardmarket === "object") {
    const currency = str(cardmarket.unit) ?? "EUR";
    const updated = isoDate(cardmarket.updated);
    for (const [variant, suffix] of [["normal", ""], ["holo", "-holo"]] as const) {
      const market = price(cardmarket[`trend${suffix}`]) ?? price(cardmarket[`avg${suffix}`]);
      if (market === undefined) continue;
      const low = price(cardmarket[`low${suffix}`]);
      prices.push({
        source: "cardmarket", currency, variant, market,
        ...(low !== undefined ? { low } : {}),
        ...(updated ? { updated } : {}),
      });
    }
  }

  const rarity = str(raw.rarity);
  const variants = parseCardVariants(raw);
  const tcgplayerIds = parseTcgplayerIds(raw);
  return {
    tcgdexId,
    ...(rarity ? { rarity } : {}),
    ...(variants.length ? { variants } : {}),
    ...(Object.keys(tcgplayerIds).length ? { tcgplayerIds } : {}),
    prices,
  };
}

// Printings (PRD v1.4 B: master-set tiers) ------------------------------------
// Our names, shared with the app's CardVariant: normal, holo, reverse,
// reverse-pokeball, reverse-masterball, first-edition and w-promo. Anything
// else keeps a readable name ("holo-shadowless", "normal-stamp-set-logo",
// "reverse-cosmos") and counts only toward Grand Master.

function slug(value: unknown): string | undefined {
  const text = str(value)?.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  return text || undefined;
}

function detailedVariant(entry: Record<string, unknown>): string | undefined {
  const type = slug(entry.type);
  if (!type) return undefined;
  const stamps = Array.isArray(entry.stamp) ? entry.stamp.map(slug).filter((s): s is string => !!s) : [];
  if (stamps.includes("1st-edition")) return "first-edition";
  if (stamps.includes("w-promo") || stamps.includes("w")) return "w-promo";
  const foil = slug(entry.foil);
  const subtype = slug(entry.subtype);
  let name = type;
  if (foil) name += `-${foil}`;
  if (subtype && subtype !== "unlimited") name += `-${subtype}`;
  for (const stamp of stamps) name += `-stamp-${stamp}`;
  return name;
}

/**
 * Reads a TCGdex card's printings: `variants_detailed` when present (it
 * names Poké Ball and Master Ball reverses, 1st Edition stamps and the like),
 * otherwise the plain `variants` flags. Sorted and without repeats.
 */
export function parseCardVariants(json: unknown): string[] {
  const raw = (json ?? {}) as Record<string, unknown>;
  const found = new Set<string>();
  if (Array.isArray(raw.variants_detailed)) {
    for (const entry of raw.variants_detailed) {
      if (!entry || typeof entry !== "object") continue;
      const name = detailedVariant(entry as Record<string, unknown>);
      if (name) found.add(name);
    }
  }
  if (found.size === 0 && raw.variants && typeof raw.variants === "object") {
    const flags = raw.variants as Record<string, unknown>;
    const names: Record<string, string> = {
      normal: "normal", holo: "holo", reverse: "reverse", firstEdition: "first-edition", wPromo: "w-promo",
    };
    for (const [flag, name] of Object.entries(names)) if (flags[flag] === true) found.add(name);
  }
  return [...found].sort();
}

/**
 * TCGdex links each printing to its TCGplayer product
 * (`variants_detailed[].thirdParty.tcgplayer`), e.g. Exeggcute in 151:
 * { normal: 610356, "reverse-pokeball": 610536, "reverse-masterball": 610637 }.
 * That exact link beats matching by name and number (tcgplayer.ts).
 */
export function parseTcgplayerIds(json: unknown): Record<string, number> {
  const raw = (json ?? {}) as Record<string, unknown>;
  const ids: Record<string, number> = {};
  if (!Array.isArray(raw.variants_detailed)) return ids;
  for (const entry of raw.variants_detailed) {
    if (!entry || typeof entry !== "object") continue;
    const name = detailedVariant(entry as Record<string, unknown>);
    const third = (entry as Record<string, unknown>).thirdParty as Record<string, unknown> | undefined;
    const id = Number(third?.tcgplayer);
    if (name && Number.isInteger(id) && id > 0 && !(name in ids)) ids[name] = id;
  }
  return ids;
}

/** Runs `work` over `items` with at most `limit` in flight. */
export async function mapLimit<T, R>(items: T[], limit: number, work: (item: T) => Promise<R>): Promise<R[]> {
  const results: R[] = new Array(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.max(1, Math.min(limit, items.length)) }, async () => {
    while (next < items.length) {
      const index = next++;
      results[index] = await work(items[index]);
    }
  });
  await Promise.all(workers);
  return results;
}

/** Set pictures for the set pickers, written by the price job (`ingest_set_images`). */
export interface SetImagesPayload {
  language: Language;
  set: string;
  logo?: string;
  symbol?: string;
}

export interface PriceBatchOptions extends Omit<BatchOptions, "writeSet"> {
  writePrices: WritePrices;
  /** Stores the set's logo and symbol while its record is already loaded. Failures are ignored. */
  writeSetImages?: (payload: SetImagesPayload) => Promise<unknown>;
  /** Parallel card requests to TCGdex. Kept low out of respect for a free service. */
  concurrency?: number;
  /**
   * Nightly full refresh: slices past the last set do nothing instead of
   * wrapping around, so a night of slot calls covers every set once.
   */
  stopAtEnd?: boolean;
}

/**
 * Refreshes prices for a slice of a language's sets. A card that fails to
 * load is skipped (its old price stays); a set that fails is recorded.
 */
export async function ingestPriceBatch(options: PriceBatchOptions): Promise<BatchResult> {
  const base = options.base ?? TCGDEX_BASE;
  const sets = parseSetList(await getJSON(options.fetchImpl, `${base}/${options.language}/sets${SET_LIST_QUERY}`), options.language);
  const limit = Math.max(1, Math.min(options.limit ?? 3, 20));
  if (options.stopAtEnd && !options.recent && (options.offset ?? 0) >= sets.length) {
    return { language: options.language, totalSets: sets.length, processed: [], nextOffset: null };
  }
  const start = options.recent ? Math.max(0, sets.length - options.recent) : Math.max(0, options.offset ?? 0) % Math.max(sets.length, 1);
  const end = options.recent ? sets.length : Math.min(sets.length, start + limit);

  const processed: BatchResult["processed"] = [];
  for (const brief of sets.slice(start, end)) {
    try {
      const set = toSetPayload(
        options.language,
        await getJSON(options.fetchImpl, `${base}/${options.language}/sets/${encodeURIComponent(brief.id)}`),
      );
      if (!set) throw new Error("malformed or digital-only set");
      if (options.writeSetImages && (set.set.logo || set.set.symbol)) {
        await options.writeSetImages({ language: options.language, set: brief.id, logo: set.set.logo, symbol: set.set.symbol })
          .catch(() => undefined);
      }
      const cards = await mapLimit(set.cards, options.concurrency ?? 6, async (card) => {
        try {
          return parseCardPrices(
            await getJSON(options.fetchImpl, `${base}/${options.language}/cards/${encodeURIComponent(card.id)}`),
          );
        } catch {
          return null;
        }
      });
      const found = cards.filter((card): card is CardPrices => card !== null);
      processed.push({
        set: brief.id,
        cards: await options.writePrices({ language: options.language, set: brief.id, cards: found }),
      });
    } catch (error) {
      processed.push({ set: brief.id, cards: 0, error: error instanceof Error ? error.message : String(error) });
    }
  }

  return {
    language: options.language,
    totalSets: sets.length,
    processed,
    nextOffset: options.recent || end >= sets.length ? null : end,
  };
}
