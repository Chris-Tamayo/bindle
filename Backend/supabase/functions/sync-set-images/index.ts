// Copies each set's picture from the official sites into our set-images bucket
// (see _shared/official-sets.ts for the sources and the matching).
//
//   POST /functions/v1/sync-set-images?lang=en             copy up to 8 new or changed pictures
//   POST /functions/v1/sync-set-images?lang=ja             Japanese, 2 at a time (more hits the worker's CPU limit)
//   POST ...?lang=ja&dry=1                                 report the matches, copy nothing
//
// The answer says how many pictures are still waiting (`pending`); run again
// until it is 0 (Backend/scripts/sync-set-images.sh does). A set whose picture
// fails keeps its old one and is tried again next run. Same INGEST_TOKEN bearer
// auth as the ingest functions.
import { decode, Image } from "imagescript";
import {
  contentBox, EN_FEED, jaFeed, matchEnglish, matchJapanese, type OfficialImage, type OurSet, parseEnglishFeed,
  parseJapaneseFeed, type SetImageMatch, storagePath,
} from "../_shared/official-sets.ts";
import { ENGLISH_EXPANSIONS_SNAPSHOT } from "../_shared/english-expansions.ts";
import { intParam, json, rejectUnauthorized, rpc, SERVER_KEY, SUPABASE_URL } from "../_shared/server.ts";

const BUCKET = "set-images";
/** A few old Japanese pack photos are large PNGs (S1a is 4.4 MB); they are stored as a much smaller JPEG. */
const MAX_BYTES = 8 * 1024 * 1024;
/** Japanese pictures are decoded and re-encoded, which costs more worker CPU than copying a logo. */
const DEFAULT_LIMIT = { en: 8, ja: 2 } as const;
const HEADERS = {
  "user-agent": "BindleCatalog/1.0 (Pokemon binder app; weekly set picture sync)",
  accept: "application/json, image/*;q=0.9, */*;q=0.5",
};

const authHeaders = () =>
  SERVER_KEY.startsWith("eyJ") ? { apikey: SERVER_KEY, authorization: `Bearer ${SERVER_KEY}` } : { apikey: SERVER_KEY };

async function getJSON(url: string, referer: string): Promise<unknown> {
  const response = await fetch(url, { headers: { ...HEADERS, referer } });
  if (!response.ok) throw new Error(`${new URL(url).hostname} ${response.status}`);
  return await response.json();
}

/**
 * The official list. pokemon.com's bot protection refuses its feed to servers,
 * so English falls back to the copy in english-expansions.ts (`list` says which).
 */
async function officialImages(language: "en" | "ja"): Promise<{ images: OfficialImage[]; list: string }> {
  if (language === "en") {
    try {
      const live = parseEnglishFeed(await getJSON(EN_FEED, "https://www.pokemon.com/us/pokemon-tcg/trading-card-expansions"));
      if (live.length > 0) return { images: live, list: "live" };
    } catch {
      // refused or not JSON: use the snapshot
    }
    return { images: parseEnglishFeed(ENGLISH_EXPANSIONS_SNAPSHOT), list: "snapshot" };
  }
  const referer = "https://www.pokemon-card.com/products/index.html?productType=expansion";
  const first = parseJapaneseFeed(await getJSON(jaFeed(1), referer));
  const images = [...first.images];
  for (let page = 2; page <= first.maxPage; page++) {
    images.push(...parseJapaneseFeed(await getJSON(jaFeed(page), referer)).images);
  }
  return { images, list: "live" };
}

interface SetRow {
  id: string;
  language: "en" | "ja";
  tcgdex_id: string;
  name: string;
  release_date: string | null;
  official_image_source: string | null;
}

async function ourSets(language: "en" | "ja"): Promise<{ set: OurSet; source: string | null }[]> {
  const url = `${SUPABASE_URL}/rest/v1/card_sets?select=id,language,tcgdex_id,name,release_date,official_image_source` +
    `&language=eq.${language}&limit=5000`;
  const response = await fetch(url, { headers: authHeaders() });
  if (!response.ok) throw new Error(`card_sets ${response.status}: ${await response.text()}`);
  const rows = (await response.json()) as SetRow[];
  return rows.map((r) => ({
    set: { id: r.id, language: r.language, tcgdexId: r.tcgdex_id, name: r.name, releaseDate: r.release_date },
    source: r.official_image_source,
  }));
}

/** The picture ready to store: English logos as they are, Japanese packs cropped to the pack (no white square). */
async function prepare(language: "en" | "ja", bytes: Uint8Array, contentType: string):
  Promise<{ body: Uint8Array; type: string; extension: string }> {
  if (language === "en") {
    if (!/^image\/(png|jpeg)$/.test(contentType)) throw new Error(`unexpected ${contentType}`);
    return { body: bytes, type: contentType, extension: contentType === "image/png" ? "png" : "jpg" };
  }
  const decoded = await decode(bytes);
  if (!(decoded instanceof Image)) throw new Error("not a still image");
  let image = decoded;
  const box = contentBox(image.bitmap, image.width, image.height);
  if (box && (box.width < image.width || box.height < image.height)) {
    image = image.crop(box.x, box.y, box.width, box.height);
  }
  return { body: await image.encodeJPEG(85), type: "image/jpeg", extension: "jpg" };
}

/** Lambda provides this, to store in S3 (Backend/aws/lambda/ingest); Supabase has its own storage API. */
type StorePublicFile = (bucket: string, path: string, body: Uint8Array, contentType: string) => Promise<void>;
const storePublicFile = (globalThis as { storePublicFile?: StorePublicFile }).storePublicFile;

async function store(path: string, body: Uint8Array, contentType: string): Promise<void> {
  if (storePublicFile) return await storePublicFile(BUCKET, path, body, contentType);
  const upload = await fetch(`${SUPABASE_URL}/storage/v1/object/${BUCKET}/${path}`, {
    method: "POST",
    headers: { ...authHeaders(), "content-type": contentType, "x-upsert": "true", "cache-control": "max-age=31536000" },
    body,
  });
  if (!upload.ok) throw new Error(`upload ${upload.status}: ${(await upload.text()).slice(0, 200)}`);
}

async function copy(match: SetImageMatch): Promise<string> {
  const response = await fetch(match.image.url, { headers: { ...HEADERS, referer: new URL(match.image.url).origin + "/" } });
  if (!response.ok) throw new Error(`download ${response.status}`);
  const type = (response.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  const bytes = new Uint8Array(await response.arrayBuffer());
  if (bytes.byteLength === 0 || bytes.byteLength > MAX_BYTES) throw new Error(`size ${bytes.byteLength}`);
  const ready = await prepare(match.set.language, bytes, type);
  const path = storagePath(match.set, match.image.url, ready.extension);
  await store(path, ready.body, ready.type);
  const publicUrl = `${SUPABASE_URL}/storage/v1/object/public/${BUCKET}/${path}`;
  await rpc("ingest_official_set_image", {
    language: match.set.language, set: match.set.tcgdexId, url: publicUrl, source: match.image.url,
  });
  return publicUrl;
}

Deno.serve(async (req: Request) => {
  const rejected = rejectUnauthorized(req);
  if (rejected) return rejected;
  const params = new URL(req.url).searchParams;
  const language = params.get("lang");
  if (language !== "en" && language !== "ja") return json({ error: "lang must be en or ja" }, 400);
  const limit = Math.min(intParam(params, "limit") ?? DEFAULT_LIMIT[language], 20);
  const dry = params.get("dry") === "1";

  try {
    const [{ images, list }, rows] = await Promise.all([officialImages(language), ourSets(language)]);
    const sets = rows.map((r) => r.set);
    const sourceOf = new Map(rows.map((r) => [r.set.id, r.source]));
    const matches = language === "en" ? matchEnglish(sets, images) : matchJapanese(sets, images);
    const todo = matches.filter((m) => sourceOf.get(m.set.id) !== m.image.url);
    const summary = {
      language, list, official: images.length, sets: sets.length, matched: matches.length,
      unmatchedOfficial: images.filter((i) => !matches.some((m) => m.image === i)).map((i) => i.name),
    };
    if (dry) {
      return json({
        ...summary, pending: todo.length,
        matches: matches.map((m) => ({ set: m.set.name, image: m.image.url, how: m.how })),
      });
    }
    const copied: { set: string; url: string }[] = [];
    const errors: { set: string; error: string }[] = [];
    for (const match of todo.slice(0, limit)) {
      try {
        copied.push({ set: match.set.name, url: await copy(match) });
      } catch (error) {
        errors.push({ set: match.set.name, error: error instanceof Error ? error.message : String(error) });
      }
    }
    return json({ ...summary, copied, errors, pending: todo.length - copied.length });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 502);
  }
});
