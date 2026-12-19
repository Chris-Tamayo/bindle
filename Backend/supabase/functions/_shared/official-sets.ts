// Set pictures from the official sites (owner, 2026-12-15: "for set images, can
// you use images here: pokemon.com/us/pokemon-tcg/trading-card-expansions
// instead? and find similar reliable source for japanese").
//
//   English:  pokemon.com's expansions page, through the JSON feed the page
//             itself loads. One 16:9 logo per set, EX Ruby & Sapphire (2003)
//             onwards.
//   Japanese: pokemon-card.com's product search (expansion packs), through
//             the JSON feed its search page loads. One booster pack picture
//             per set, back to the 1996 Expansion Pack.
//
// This file only parses the two feeds and matches their entries to our sets;
// the sync-set-images function downloads, trims and stores the pictures. A set
// neither site lists keeps its old picture (TCGdex logo, else its cover card).

export const EN_ORIGIN = "https://www.pokemon.com";
export const EN_FEED = `${EN_ORIGIN}/api/1/us/expansions/get-expansions.json?index=0&count=500`;
export const JA_ORIGIN = "https://www.pokemon-card.com";
/** One page of Japanese expansion packs; `page` counts from 1. */
export const jaFeed = (page: number) =>
  `${JA_ORIGIN}/products/resultAPI.php?productType=expansion&dateLowerY=1996&dateLowerM=1&dateLowerD=1` +
  `&dateUpperY=2099&dateUpperM=12&dateUpperD=31&page=${page}`;

/** A picture on an official site for one set. */
export interface OfficialImage {
  /** Absolute https URL of the picture on the official site. */
  url: string;
  /** Display name, cleaned ("Destined Rivals", "ハドウシーカー"). */
  name: string;
  /** yyyy-mm-dd, when the site gives one. */
  releaseDate?: string;
  /** Lower-case alphanumeric pieces of the picture's file name and detail link (Japanese only). */
  tokens?: string[];
}

/** One of our sets, as card_sets has it. */
export interface OurSet {
  id: string;
  language: "en" | "ja";
  /** TCGdex id (English) or tcgplayer-<groupId> (Japanese). */
  tcgdexId: string;
  name: string;
  releaseDate?: string | null;
}

export interface SetImageMatch {
  set: OurSet;
  image: OfficialImage;
  /** How it matched, for the run report. */
  how: "name" | "parent" | "code" | "date" | "override";
}

const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");

const MONTHS = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october",
  "november", "december"];

/** "February 06, 2027" -> "2027-02-06". */
export function englishDate(text: string): string | undefined {
  const m = /^([A-Za-z]+)\s+(\d{1,2}),\s*(\d{4})$/.exec(text.trim());
  if (!m) return undefined;
  const month = MONTHS.indexOf(m[1].toLowerCase());
  if (month < 0) return undefined;
  return `${m[3]}-${String(month + 1).padStart(2, "0")}-${m[2].padStart(2, "0")}`;
}

/** "2026年 7月31日（金）" -> "2026-07-31". */
export function japaneseDate(text: string): string | undefined {
  const m = /(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日/.exec(text);
  return m ? `${m[1]}-${m[2].padStart(2, "0")}-${m[3].padStart(2, "0")}` : undefined;
}

const entities = (s: string) =>
  s.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&#0?39;|&apos;/g, "'").replace(/&quot;/g, '"');

/**
 * The set's own name from a pokemon.com title: "Scarlet & Violet—Destined
 * Rivals" -> "Destined Rivals", "Pokémon TCG: HS—Triumphant" -> "Triumphant",
 * "EX Dragon" -> "Dragon".
 */
export function englishSetName(title: string): string {
  let name = entities(title).replace(/\s+/g, " ").trim();
  name = name.replace(/^Pokémon TCG:\s*/i, "");
  const dash = name.lastIndexOf("—");
  if (dash >= 0) name = name.slice(dash + 1).trim();
  return name.replace(/^EX\s+/, "").trim();
}

/** Comparison key: lower case, no accents, letters and digits only. */
export function nameKey(name: string): string {
  return name.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "");
}

/** pokemon.com's expansions feed. Entries without a picture are dropped. */
export function parseEnglishFeed(body: unknown): OfficialImage[] {
  if (!Array.isArray(body)) return [];
  return body.flatMap((raw) => {
    const e = (raw ?? {}) as Record<string, unknown>;
    const thumb = str(e.thumbnail);
    const name = englishSetName(str(e.title));
    if (!thumb || !name) return [];
    const url = absolute(thumb, EN_ORIGIN, "www.pokemon.com");
    if (!url) return [];
    const releaseDate = englishDate(str(e.releaseDate));
    return [{ url, name, ...(releaseDate ? { releaseDate } : {}) }];
  });
}

/** An https URL on the official host, or undefined. */
function absolute(path: string, origin: string, host: string): string | undefined {
  try {
    const url = new URL(path, origin);
    return url.protocol === "https:" && url.hostname === host ? url.href : undefined;
  } catch {
    return undefined;
  }
}

/** Alphanumeric pieces of a path, plus each neighbouring pair joined ("sm1-s" -> sm1, s, sm1s). */
export function pathTokens(...paths: string[]): string[] {
  const out = new Set<string>();
  for (const path of paths) {
    const stem = path.replace(/^https?:\/\/[^/]+/i, "").replace(/\.[a-z0-9]+$/i, "").toLowerCase();
    const parts = stem.split(/[^a-z0-9]+/).filter(Boolean);
    parts.forEach((part, i) => {
      out.add(part);
      if (i > 0) out.add(parts[i - 1] + part);
    });
  }
  return [...out];
}

/** "拡張パック「ハドウシーカー」" -> "ハドウシーカー". */
export function japaneseSetName(title: string): string {
  const clean = entities(title).replace(/\s+/g, " ").trim();
  const m = /[「｢]([^」｣]+)[」｣]/.exec(clean);
  return (m ? m[1] : clean).trim();
}

/** One page of pokemon-card.com's product search. */
export function parseJapaneseFeed(body: unknown): { images: OfficialImage[]; maxPage: number } {
  const b = (body ?? {}) as Record<string, unknown>;
  const products = Array.isArray(b.products) ? b.products : [];
  const images = products.flatMap((raw) => {
    const p = (raw ?? {}) as Record<string, unknown>;
    const thumb = str(p.tumbsImg);
    const name = japaneseSetName(str(p.productTitle));
    // Deluxe packs share the set (and its picture) with the plain pack.
    if (!thumb || !name || /デラックス/.test(str(p.productTitle))) return [];
    const url = absolute(encodeURI(thumb), JA_ORIGIN, "www.pokemon-card.com");
    if (!url) return [];
    const releaseDate = japaneseDate(str(p.releaseDate));
    const file = thumb.split("/").pop() ?? "";
    return [{ url, name, ...(releaseDate ? { releaseDate } : {}), tokens: pathTokens(file, str(p.link_detailPage)) }];
  });
  const maxPage = Number(b.maxPage);
  return { images, maxPage: Number.isInteger(maxPage) && maxPage > 0 ? Math.min(maxPage, 50) : 1 };
}

/** Sub-lists TCGdex keeps as their own set; they show their main set's logo. */
const PARENT_SUFFIXES = ["trainer gallery", "galarian gallery", "shiny vault", "classic collection", "unown collection",
  "energy"];

/** English: by the set's own name, then sub-lists by their main set's name. */
export function matchEnglish(sets: OurSet[], images: OfficialImage[]): SetImageMatch[] {
  const byKey = new Map<string, OfficialImage>();
  for (const image of images) {
    const key = nameKey(image.name);
    if (key && !byKey.has(key)) byKey.set(key, image);
  }
  const matches: SetImageMatch[] = [];
  for (const set of sets) {
    if (set.language !== "en") continue;
    const exact = byKey.get(nameKey(set.name));
    if (exact) {
      matches.push({ set, image: exact, how: "name" });
      continue;
    }
    const lower = set.name.toLowerCase().trim();
    const suffix = PARENT_SUFFIXES.find((s) => lower.endsWith(` ${s}`));
    if (!suffix) continue;
    const parent = byKey.get(nameKey(lower.slice(0, -suffix.length)));
    if (parent) matches.push({ set, image: parent, how: "parent" });
  }
  return matches;
}

/** "SV11B: Black Bolt" -> "sv11b"; undefined when the name has no code. */
export function japaneseCode(name: string): string | undefined {
  const i = name.indexOf(":");
  if (i <= 0) return undefined;
  const code = name.slice(0, i).toLowerCase().replace(/[^a-z0-9]+/g, "");
  return code.length >= 2 ? code : undefined;
}

/**
 * TCGplayer groups that are not a booster pack: decks, boxes, promos, kits.
 * They never take a pack picture, so they keep their cover card.
 */
const NOT_A_PACK = new RegExp([
  "deck", "kit\\b", "starter", "\\bbox", "promo", "gift", "premium file", "sheet", "energies", "no rarity",
  "pack set", "special set", "card sets?\\b", "collection pack", "vs pack", "entry pack", "intro pack",
  "quick construction", "beginning set", "family pokemon", "battle academy", "cards$", "commemoration",
  "pokepark", "vending", "world champ", "contest", "fan club", "information", "battle road", "hobby fair",
  "tcg classic", "half deck", "trainer prize", "championships",
].join("|"), "i");

export const looksLikePack = (set: OurSet) => !NOT_A_PACK.test(set.name);

const dayNumber = (date?: string | null) => {
  if (!date) return undefined;
  const t = Date.parse(`${date.slice(0, 10)}T00:00:00Z`);
  return Number.isFinite(t) ? Math.round(t / 86_400_000) : undefined;
};

const within = (a: OurSet, b: OfficialImage, days: number) => {
  const x = dayNumber(a.releaseDate);
  const y = dayNumber(b.releaseDate);
  return x !== undefined && y !== undefined && Math.abs(x - y) <= days;
};

/** A file-name piece that names the set's code ("sv11b", "s5apkg", "1355_sm12a_img"). */
const PIECE_NOISE = /^(pkg|pillow|img|large|thumbnail)?$/;
const codeMatches = (code: string, image: OfficialImage) =>
  (image.tokens ?? []).some((t) => t === code || (t.startsWith(code) && PIECE_NOISE.test(t.slice(code.length))));

/**
 * Japanese: TCGplayer group to pokemon-card.com pack, by
 *   1. overrides (same-day twins whose files carry no code, like BW8),
 *   2. the set code in the picture's file name or detail link, within 6 weeks,
 *   3. the only pack left on that date (within a week), then within 6 weeks
 *      for the older sets TCGplayer dates loosely.
 * Several groups may share a pack (TCGplayer lists Sun & Moon twice).
 */
export function matchJapanese(
  sets: OurSet[], images: OfficialImage[], overrides: Record<string, string> = JAPANESE_OVERRIDES,
): SetImageMatch[] {
  const candidates = sets.filter((s) => s.language === "ja" && looksLikePack(s));
  const matches = new Map<string, SetImageMatch>();
  const taken = new Set<OfficialImage>();
  const take = (set: OurSet, image: OfficialImage, how: SetImageMatch["how"]) => {
    matches.set(set.id, { set, image, how });
    taken.add(image);
  };

  const skipped = new Set<string>();
  for (const set of candidates) {
    const stem = overrides[set.tcgdexId];
    if (stem === undefined) continue;
    if (stem === "") {
      skipped.add(set.id);
      continue;
    }
    const image = images.find((i) => fileStem(i.url) === stem.toLowerCase());
    if (image) take(set, image, "override");
  }
  const open = (set: OurSet) => !matches.has(set.id) && !skipped.has(set.id);
  for (const set of candidates) {
    if (!open(set)) continue;
    const code = japaneseCode(set.name);
    if (!code) continue;
    const found = images.filter((i) => within(set, i, 45) && codeMatches(code, i));
    if (found.length === 1) take(set, found[0], "code");
  }
  for (const days of [7, 45]) {
    for (const set of candidates) {
      if (!open(set)) continue;
      const free = images.filter((i) => !taken.has(i) && within(set, i, days));
      const rivals = candidates.filter((s) => open(s) && free.some((i) => within(s, i, days)));
      if (free.length === 1 && rivals.length === 1) take(set, free[0], "date");
    }
  }
  return [...matches.values()];
}

const fileStem = (url: string) => decodeURI(url.split("/").pop() ?? "").replace(/\.[a-z]+$/i, "").toLowerCase();

/**
 * Sets the rules above get wrong: TCGplayer set id -> pokemon-card.com picture
 * file name (without extension), or "" for no picture. Mostly same-day twins
 * whose pictures carry no set code. Checked by hand against the Japanese pack
 * names on 2026-12-15.
 */
export const JAPANESE_OVERRIDES: Record<string, string> = {
  "tcgplayer-23726": "extend-item-poketMonsterCardGame-6", // Challenge from the Darkness (TCGplayer dates it a year early)
  "tcgplayer-24019": "", // Southern Island: not a pack on pokemon-card.com
  "tcgplayer-24001": "extend-item-dpt-8", // Pt4 Advent of Arceus (same week as Pokemon Scramble)
  "tcgplayer-23612": "SV5_21", // SV5K Wild Force (ワイルドフォース)
  "tcgplayer-23613": "SV5_20", // SV5M Cyber Judge (サイバージャッジ)
  "tcgplayer-23621": "ichigeki", // S5I Single Strike Master (一撃マスター)
  "tcgplayer-23622": "rengeki", // S5R Rapid Strike Master (連撃マスター)
  "tcgplayer-23916": "extend-item-xy-18", // XY11 Fever-Burst Fighter (爆熱の闘士)
  "tcgplayer-23917": "extend-item-xy-19", // XY11 Cruel Traitor (冷酷の反逆者)
  "tcgplayer-23925": "extend-item-xy-13", // XY8 Blue Shock (青い衝撃)
  "tcgplayer-23926": "extend-item-xy-12", // XY8 Red Flash (赤い閃光)
  "tcgplayer-23921": "extend-item-xy-7", // XY5 Gaia Volcano (ガイアボルケーノ)
  "tcgplayer-23922": "extend-item-xy-6", // XY5 Tidal Storm (タイダルストーム)
  "tcgplayer-23914": "extend-item-xy-1", // Collection X (コレクションX)
  "tcgplayer-23915": "extend-item-xy-2", // Collection Y (コレクションY)
  "tcgplayer-23904": "extend-item-bw-13", // BW8 Spiral Force (ラセンフォース)
  "tcgplayer-23905": "extend-item-bw-14", // BW8 Thunder Knuckle (ライデンナックル)
  "tcgplayer-23901": "extend-item-bw-10", // BW6 Freeze Bolt (フリーズボルト)
  "tcgplayer-23902": "extend-item-bw-11", // BW6 Cold Flare (コールドフレア)
  "tcgplayer-23899": "extend-item-bw-8", // BW5 Dragon Blast (リューズブラスト)
  "tcgplayer-23900": "extend-item-bw-9", // BW5 Dragon Blade (リューノブレード)
  "tcgplayer-23896": "extend-item-bw-6", // BW3 Psycho Drive (サイコドライブ)
  "tcgplayer-23897": "extend-item-bw-5", // BW3 Hail Blizzard (ヘイルブリザード)
  "tcgplayer-23893": "extend-item-bw-1", // BW1 Black Collection (ブラックコレクション)
  "tcgplayer-23894": "extend-item-bw-2", // BW1 White Collection (ホワイトコレクション)
  "tcgplayer-24025": "extend-item-legend-1", // L1 HeartGold Collection
  "tcgplayer-24026": "extend-item-legend-2", // L1 SoulSilver Collection
  "tcgplayer-23979": "extend-item-dp-7", // DP5 Cry from the Mysterious (秘境の叫び)
  "tcgplayer-23978": "extend-item-dp-8", // DP5 Temple of Anger (怒りの神殿)
  "tcgplayer-23977": "extend-item-dp-5", // DP4 Moonlit Pursuit (月光の追跡)
  "tcgplayer-23976": "extend-item-dp-6", // DP4 Dawn Dash (夜明けの疾走)
  "tcgplayer-23973": "extend-item-dp-1", // DP1 Space-Time Creation (Diamond and Pearl packs; the Diamond one)
};

/** Storage path for a set's picture: changes when the official picture does, so caches never show a stale one. */
export function storagePath(set: OurSet, sourceUrl: string, extension: string): string {
  let h = 2166136261;
  for (let i = 0; i < sourceUrl.length; i++) h = Math.imul(h ^ sourceUrl.charCodeAt(i), 16777619);
  const hash = (h >>> 0).toString(16).padStart(8, "0");
  const safe = set.tcgdexId.replace(/[^A-Za-z0-9._-]+/g, "_");
  return `${set.language}/${safe}-${hash}.${extension}`;
}

/**
 * The box around everything that isn't page-white, so a Japanese pack photo
 * (pack on a white square) can be cropped to the pack. `rgba` is row-major,
 * 4 bytes a pixel. Returns null for an all-white picture.
 */
export function contentBox(rgba: Uint8Array | Uint8ClampedArray, width: number, height: number, threshold = 245):
  { x: number; y: number; width: number; height: number } | null {
  let minX = width, minY = height, maxX = -1, maxY = -1;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      if (rgba[i + 3] < 16) continue;
      if (rgba[i] >= threshold && rgba[i + 1] >= threshold && rgba[i + 2] >= threshold) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < 0) return null;
  return { x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1 };
}
