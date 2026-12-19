// Run with: node --experimental-strip-types --test Backend/tests/official-sets.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  contentBox, englishDate, englishSetName, japaneseCode, japaneseDate, japaneseSetName, looksLikePack, matchEnglish,
  matchJapanese, nameKey, type OurSet, parseEnglishFeed, parseJapaneseFeed, pathTokens, storagePath,
} from "../supabase/functions/_shared/official-sets.ts";
import { ENGLISH_EXPANSIONS_SNAPSHOT } from "../supabase/functions/_shared/english-expansions.ts";

const assetBase = "/static-assets/content-assets/cms2/img/trading-card-game/series";

// Entries as pokemon.com's feed sends them (2026-12-15).
const englishFeed = [
  { title: "<em>Mega Evolution—Delta Reign</em>", system: "Mega Evolution Series", releaseDate: "November 06, 2026",
    thumbnail: `${assetBase}/me_series/me06/me06_logo_169_en.png` },
  { title: "<em>Mega Evolution</em>", releaseDate: "September 26, 2025", thumbnail: `${assetBase}/me_series/me01/me01_logo_169_en.png` },
  { title: "Scarlet & Violet—151", releaseDate: "September 22, 2023", thumbnail: `${assetBase}/sv_series/sv035/sv035_logo_169_en.png` },
  { title: "Crown Zenith", releaseDate: "January 20, 2023", thumbnail: `${assetBase}/swsh_series/swsh125/swsh125_logo_169_en.png` },
  { title: "Champion’s Path", releaseDate: "September 25, 2020", thumbnail: `${assetBase}/swsh_series/swsh035/swsh035_logo_169_en.png` },
  { title: "Pokémon TCG: HS—Triumphant", releaseDate: "November 03, 2010", thumbnail: `${assetBase}/hgss_series/hgss04/hgss04_logo_169_en.png` },
  { title: "HeartGold &amp; SoulSilver", releaseDate: "February 10, 2010", thumbnail: `${assetBase}/hgss_series/hgss01/hgss01_logo_169_en.png` },
  { title: "EX Dragon", releaseDate: "November 24, 2003", thumbnail: `${assetBase}/ex_series/ex03/ex03_logo_169_en.png` },
  { title: "Evil", releaseDate: "July 1, 2003", thumbnail: "https://evil.example/logo.png" },
  { title: "", thumbnail: `${assetBase}/x.png` },
];

const en = (id: string, name: string): OurSet => ({ id, language: "en", tcgdexId: id, name });

test("English titles become the set's own name", () => {
  assert.equal(englishSetName("<em>Mega Evolution—Delta Reign</em>"), "Delta Reign");
  assert.equal(englishSetName("Pokémon TCG: HS—Triumphant"), "Triumphant");
  assert.equal(englishSetName("EX Team Magma vs Team Aqua"), "Team Magma vs Team Aqua");
  assert.equal(englishSetName("XY"), "XY");
  assert.equal(nameKey("Champion’s Path"), nameKey("Champion's Path"));
  assert.equal(nameKey("HeartGold & SoulSilver"), nameKey("HeartGold SoulSilver"));
  assert.equal(nameKey("Pokémon GO"), "pokemongo");
});

test("dates from both sites", () => {
  assert.equal(englishDate("February 06, 2027"), "2027-02-06");
  assert.equal(englishDate("July 1, 2003"), "2003-07-01");
  assert.equal(englishDate("soon"), undefined);
  assert.equal(japaneseDate("2026年 7月31日（金）"), "2026-07-31");
  assert.equal(japaneseDate("2025年 8月 1日（金）"), "2025-08-01");
});

test("parseEnglishFeed keeps pokemon.com pictures only", () => {
  const images = parseEnglishFeed(englishFeed);
  assert.equal(images.length, 8);
  assert.deepEqual(images[0], {
    url: `https://www.pokemon.com${assetBase}/me_series/me06/me06_logo_169_en.png`, name: "Delta Reign", releaseDate: "2026-11-06",
  });
  assert.ok(images.every((i) => i.url.startsWith("https://www.pokemon.com/")));
  assert.deepEqual(parseEnglishFeed({ not: "a list" }), []);
});

test("matchEnglish by name, and sub-lists by their main set", () => {
  const images = parseEnglishFeed(englishFeed);
  const matches = matchEnglish([
    en("me06", "Delta Reign"), en("me01", "Mega Evolution"), en("mee", "Mega Evolution Energy"), en("sv03.5", "151"),
    en("swsh12.5", "Crown Zenith"), en("swsh12.5gg", "Crown Zenith Galarian Gallery"), en("swsh3.5", "Champion's Path"),
    en("hgss4", "Triumphant"), en("hgss1", "HeartGold SoulSilver"), en("ex3", "Dragon"), en("base1", "Base Set"),
    en("dv1", "Dragon Vault"), { id: "j", language: "ja", tcgdexId: "j", name: "Delta Reign" },
  ], images);
  const got = Object.fromEntries(matches.map((m) => [m.set.id, `${m.how}:${m.image.name}`]));
  assert.deepEqual(got, {
    me06: "name:Delta Reign", me01: "name:Mega Evolution", mee: "parent:Mega Evolution", "sv03.5": "name:151",
    "swsh12.5": "name:Crown Zenith", "swsh12.5gg": "parent:Crown Zenith", "swsh3.5": "name:Champion’s Path",
    hgss4: "name:Triumphant", hgss1: "name:HeartGold & SoulSilver", ex3: "name:Dragon",
  });
});

const product = (title: string, date: string, img: string, detail = "") =>
  ({ productTitle: title, productType: "拡張パック", tumbsImg: img, releaseDate: date, link_detailPage: detail });

// Entries as pokemon-card.com's product search sends them (2026-12-15).
const japaneseFeed = {
  result: 1, maxPage: 10, hitCnt: 189,
  products: [
    product("拡張パック「ハドウシーカー」", "2026年11月27日（金）", "/products/2026/images/hadouseeker.jpg", "/ex/m7/"),
    product("拡張パック「メガブレイブ」", "2025年 8月 1日（金）", "/products/2025/images/M1L.jpg", "/ex/m1/"),
    product("拡張パック「メガシンフォニア」", "2025年 8月 1日（金）", "/products/2025/images/M1S.jpg", "/ex/m1/"),
    product("拡張パック「ブラックボルト」", "2025年 6月 6日（金）", "/products/2025/images/sv11b.jpg", "/ex/sv11/"),
    product("拡張パックデラックス「ブラックボルト」", "2025年 6月 6日（金）", "/products/2025/images/sv11b_dx.jpg", "/ex/sv11/"),
    product("拡張パック「ワイルドフォース」", "2024年 1月26日（金）", "/products/2023/images/SV5_21.jpg", "/products/sv/sv5.html"),
    product("拡張パック「サイバージャッジ」", "2024年 1月26日（金）", "/products/2023/images/SV5_20.jpg", "/products/sv/sv5.html"),
    product("強化拡張パック「新たなる試練の向こう」", "2017年 4月21日（金）", "/assets/images/products/archive/sm/SM2+_pillow_img_large.jpeg"),
    product("ハイクラスパック「THE BEST OF XY」", "2017年 4月21日（金）", "/assets/images/products/archive/xy/extend-item-xy-22.jpg"),
    product("拡張パック「アローラの月光」", "2017年 3月17日（金）", "/assets/images/products/archive/sm/SM2L_pillow_large.jpeg"),
    product("拡張パック「さいはての攻防」", "2006年 6月29日（木）", "/assets/images/products/archive/pokeCardGame/extend-item-pokeCardGame-9.jpg"),
    product("拡張パック「ホロンの幻影(かげ)」", "2006年 1月15日（日）", "/assets/images/products/archive/pokeCardGame/extend-item-pokeCardGame-7.jpg"),
    product("ポケモンジム ジム拡張第2弾「闇からの挑戦」", "1999年 6月25日（金）",
      "/assets/images/products/archive/poketMonsterCardGame/extend-item-poketMonsterCardGame-6.jpg"),
    product("拡張パック「どこか」", "2006年 1月15日（日）", "https://evil.example/x.jpg"),
  ],
};

const ja = (groupId: number, name: string, releaseDate: string): OurSet =>
  ({ id: `g${groupId}`, language: "ja", tcgdexId: `tcgplayer-${groupId}`, name, releaseDate });

test("Japanese names, codes and file pieces", () => {
  assert.equal(japaneseSetName("拡張パック「ハドウシーカー」"), "ハドウシーカー");
  assert.equal(japaneseSetName("拡張パック「スカーレット<big>ex</big >」"), "スカーレットex");
  assert.equal(japaneseCode("SV11B: Black Bolt"), "sv11b");
  assert.equal(japaneseCode("SM4+: GX Battle Boost"), "sm4");
  assert.equal(japaneseCode("Mirage Forest"), undefined);
  assert.deepEqual(pathTokens("sm1-s.jpeg"), ["sm1", "s", "sm1s"]);
  assert.ok(looksLikePack(ja(1, "M7: Aura Seeker", "2026-11-27")));
  for (const name of ["MEE: Starter Set ex Eevee ex", "M-P Promotional Cards", "SV: Stellar Miracle Deck Build Box",
    "Mega Evolution Era Unnumbered Energies", "Expansion Pack (No Rarity)", "Holon Research Tower Fire Quarter Deck"]) {
    assert.equal(looksLikePack(ja(1, name, "2026-01-01")), false, name);
  }
});

test("parseJapaneseFeed skips deluxe packs and other hosts", () => {
  const { images, maxPage } = parseJapaneseFeed(japaneseFeed);
  assert.equal(maxPage, 10);
  assert.equal(images.length, 12);
  assert.equal(images[0].url, "https://www.pokemon-card.com/products/2026/images/hadouseeker.jpg");
  assert.equal(images[0].releaseDate, "2026-11-27");
  assert.ok(images[0].tokens?.includes("m7"));
  assert.ok(images.find((i) => i.name === "新たなる試練の向こう")?.url.endsWith("/SM2+_pillow_img_large.jpeg"));
  assert.deepEqual(parseJapaneseFeed(null), { images: [], maxPage: 1 });
});

test("matchJapanese: overrides, codes, then the only pack that week", () => {
  const { images } = parseJapaneseFeed(japaneseFeed);
  const sets = [
    ja(24956, "M7: Aura Seeker", "2026-11-27"),
    ja(24399, "m1L: Mega Brave", "2025-08-01"),
    ja(24400, "m1S: Mega Symphonia", "2025-08-01"),
    ja(24972, "MA: Premium Trainer Box MEGA", "2025-08-01"),
    ja(24349, "SV11B: Black Bolt", "2025-06-06"),
    ja(23612, "SV5K: Wild Force", "2024-01-26"),
    ja(23613, "SV5M: Cyber Judge", "2024-01-26"),
    ja(23811, "SV: Future Miraidon ex Starter Deck & Build Set", "2024-01-26"),
    ja(23693, "SM2+: Facing a New Trial", "2017-04-21"),
    ja(23887, "SM: The Best of XY", "2017-04-21"),
    ja(23883, "smD: Ash vs Team Rocket Deck Kit", "2017-04-21"),
    ja(23678, "SM2L: Alolan Moonlight", "2017-03-17"),
    ja(24090, "Offense and Defense of the Furthest Ends", "2006-06-29"),
    ja(24091, "Imprison! Gardevoir ex Constructed Standard Deck", "2006-06-29"),
    ja(24084, "Holon Phantom", "2006-01-27"),
    ja(23726, "Challenge from the Darkness", "1998-06-25"),
    ja(24019, "Southern Island", "1999-07-30"),
    ja(24500, "M9: Not Out Yet", "2027-05-01"),
  ];
  const got = Object.fromEntries(matchJapanese(sets, images).map((m) => [m.set.name, `${m.how}:${m.image.name}`]));
  assert.deepEqual(got, {
    "M7: Aura Seeker": "code:ハドウシーカー",
    "m1L: Mega Brave": "code:メガブレイブ",
    "m1S: Mega Symphonia": "code:メガシンフォニア",
    "SV11B: Black Bolt": "code:ブラックボルト",
    "SV5K: Wild Force": "override:ワイルドフォース",
    "SV5M: Cyber Judge": "override:サイバージャッジ",
    "SM2+: Facing a New Trial": "code:新たなる試練の向こう",
    "SM: The Best of XY": "date:THE BEST OF XY",
    "SM2L: Alolan Moonlight": "code:アローラの月光",
    "Offense and Defense of the Furthest Ends": "date:さいはての攻防",
    "Holon Phantom": "date:ホロンの幻影(かげ)",
    "Challenge from the Darkness": "override:闇からの挑戦",
  });
});

test("matchJapanese leaves same-day twins alone without an override", () => {
  const { images } = parseJapaneseFeed(japaneseFeed);
  const sets = [ja(1, "SV5K: Wild Force", "2024-01-26"), ja(2, "SV5M: Cyber Judge", "2024-01-26")];
  assert.deepEqual(matchJapanese(sets, images, {}), []);
});

test("storagePath changes with the official picture", () => {
  const set = ja(24956, "M7: Aura Seeker", "2026-11-27");
  const a = storagePath(set, "https://www.pokemon-card.com/products/2026/images/hadouseeker.jpg", "jpg");
  assert.match(a, /^ja\/tcgplayer-24956-[0-9a-f]{8}\.jpg$/);
  assert.equal(a, storagePath(set, "https://www.pokemon-card.com/products/2026/images/hadouseeker.jpg", "jpg"));
  assert.notEqual(a, storagePath(set, "https://www.pokemon-card.com/products/2026/images/hadouseeker2.jpg", "jpg"));
});

test("contentBox finds the pack on its white square", () => {
  const w = 6, h = 5;
  const rgba = new Uint8Array(w * h * 4).fill(255);
  const paint = (x: number, y: number) => rgba.set([200, 30, 30, 255], (y * w + x) * 4);
  paint(2, 1);
  paint(3, 3);
  assert.deepEqual(contentBox(rgba, w, h), { x: 2, y: 1, width: 2, height: 3 });
  assert.equal(contentBox(new Uint8Array(w * h * 4).fill(255), w, h), null);
  // Transparent pixels count as background too.
  assert.equal(contentBox(new Uint8Array(w * h * 4), w, h), null);
});

test("the English snapshot parses like the live feed", () => {
  const images = parseEnglishFeed(ENGLISH_EXPANSIONS_SNAPSHOT);
  assert.equal(images.length, 117);
  assert.ok(images.every((i) => i.url.startsWith("https://www.pokemon.com/static-assets/") && i.releaseDate));
  assert.equal(new Set(images.map((i) => nameKey(i.name))).size, 117);
  const matches = matchEnglish([en("sv10.5b", "Black Bolt"), en("ex1", "Ruby & Sapphire"), en("swsh10.5", "Pokémon GO")], images);
  assert.deepEqual(matches.map((m) => m.image.url.split("/").pop()),
    ["sv10pt5_logo_169_en.png", "ex01_logo_169_en.png", "pgo_logo_169_en.png"]);
});
