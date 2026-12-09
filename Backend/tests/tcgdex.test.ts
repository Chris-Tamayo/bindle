// Run with: node --experimental-strip-types --test Backend/tests/tcgdex.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { SET_LIST_QUERY, ingestBatch, parseSetList, toSetPayload, type Fetch, type SetPayload } from "../supabase/functions/_shared/tcgdex.ts";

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
