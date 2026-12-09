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

export interface SetBrief {
  id: string;
  name: string;
}

export interface SetPayload {
  language: Language;
  set: {
    id: string;
    name: string;
    serie?: { name?: string };
    releaseDate?: string;
    cardCount?: { total?: number; official?: number };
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

/** Normalizes TCGdex's /sets list, dropping malformed entries. */
export function parseSetList(json: unknown): SetBrief[] {
  if (!Array.isArray(json)) return [];
  return json.flatMap((item) => {
    const id = str((item as Record<string, unknown>)?.id);
    const name = str((item as Record<string, unknown>)?.name);
    return id && name ? [{ id, name }] : [];
  });
}

/** Turns a TCGdex /sets/{id} response into the payload `ingest_tcgdex_set` expects. */
export function toSetPayload(language: Language, json: unknown): SetPayload | null {
  const raw = (json ?? {}) as Record<string, unknown>;
  const id = str(raw.id);
  const name = str(raw.name);
  if (!id || !name) return null;

  const serie = raw.serie as Record<string, unknown> | undefined;
  const count = raw.cardCount as Record<string, unknown> | undefined;
  const release = str(raw.releaseDate);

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
      ...(str(serie?.name) ? { serie: { name: str(serie?.name) } } : {}),
      ...(release && /^\d{4}-\d{2}-\d{2}$/.test(release) ? { releaseDate: release } : {}),
      ...(count ? { cardCount: { total: int(count.total), official: int(count.official) } } : {}),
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
  fetchImpl: Fetch;
  writeSet: WriteSet;
  base?: string;
}

export interface BatchResult {
  language: Language;
  totalSets: number;
  processed: { set: string; cards: number; error?: string }[];
  /** Offset for the next call, or null when the list is done. */
  nextOffset: number | null;
}

/**
 * Ingests a slice of a language's sets. One failing set is recorded and
 * skipped so a single bad response never blocks the rest.
 */
export async function ingestBatch(options: BatchOptions): Promise<BatchResult> {
  const base = options.base ?? TCGDEX_BASE;
  const sets = parseSetList(await getJSON(options.fetchImpl, `${base}/${options.language}/sets${SET_LIST_QUERY}`));
  const limit = Math.max(1, Math.min(options.limit ?? 20, 100));
  const start = options.recent ? Math.max(0, sets.length - options.recent) : Math.max(0, options.offset ?? 0);
  const end = options.recent ? sets.length : Math.min(sets.length, start + limit);

  const processed: BatchResult["processed"] = [];
  for (const brief of sets.slice(start, end)) {
    try {
      const url = `${base}/${options.language}/sets/${encodeURIComponent(brief.id)}`;
      const payload = toSetPayload(options.language, await getJSON(options.fetchImpl, url));
      if (!payload) throw new Error("malformed set response");
      processed.push({ set: brief.id, cards: await options.writeSet(payload) });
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
