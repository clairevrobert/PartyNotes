// Run: node --test (no credentials, no network). Expected values come from CONTRACTS section 2.
const test = require("node:test");
const assert = require("node:assert/strict");
const { normalizeAnalysis, callGemini } = require("../analysis");
const { _handleAnalyze } = require("../index");

const good = (over = {}) => ({
  status: "identified", drinkType: "beer", brand: "Bud Light", productName: "Bud Light", sizeMl: 355,
  abvPercent: 4.2, containerType: "can", packCount: null, confidence: "high",
  sources: [{ field: "brand", kind: "visible_on_package", url: null }], notes: "ok", ...over,
});
const unsure = (r) => r.status === "unsure" && r.sizeMl === null && r.abvPercent === null;

test("valid response passes through with every field", () => {
  const r = normalizeAnalysis(JSON.stringify(good()));
  assert.equal(r.status, "identified");
  assert.equal(r.sizeMl, 355);
  assert.equal(r.abvPercent, 4.2);
  assert.deepEqual(r.sources, [{ field: "brand", kind: "visible_on_package", url: null }]);
});

test("new allowed values: ready_to_drink and carton", () => {
  const r = normalizeAnalysis(good({ drinkType: "ready_to_drink", containerType: "carton" }));
  assert.equal(r.status, "identified");
});

test("size boundaries 1 and 2000 ok; outside is unsure", () => {
  assert.equal(normalizeAnalysis(good({ sizeMl: 1 })).status, "identified");
  assert.equal(normalizeAnalysis(good({ sizeMl: 2000 })).status, "identified");
  for (const s of [0.99, 0, -5, 2000.5]) assert.ok(unsure(normalizeAnalysis(good({ sizeMl: s }))), `size ${s}`);
});

test("ABV 0 and 95 ok; negative or above 95 is unsure", () => {
  assert.equal(normalizeAnalysis(good({ abvPercent: 0 })).status, "identified");
  assert.equal(normalizeAnalysis(good({ abvPercent: 95 })).status, "identified");
  for (const a of [-0.1, 95.1, 120]) assert.ok(unsure(normalizeAnalysis(good({ abvPercent: a }))), `abv ${a}`);
});

test("null, missing, or wrongly typed size/ABV is unsure", () => {
  for (const over of [{ sizeMl: null }, { abvPercent: null }, { sizeMl: "355" }, { abvPercent: "4.2" },
    { sizeMl: true }, { abvPercent: [4] }]) {
    assert.ok(unsure(normalizeAnalysis(good(over))), JSON.stringify(over));
  }
  const noSize = good(); delete noSize.sizeMl;
  assert.ok(unsure(normalizeAnalysis(noSize)));
});

test("null containerType, bad enums, and status unsure are unsure", () => {
  for (const over of [{ containerType: null }, { containerType: "keg" }, { drinkType: "kombucha" },
    { drinkType: null }, { confidence: "very high" }, { status: "maybe" }, { status: "unsure" }]) {
    assert.ok(unsure(normalizeAnalysis(good(over))), JSON.stringify(over));
  }
});

test("malformed input never throws and is unsure", () => {
  for (const t of ["", "  ", "hello", "{", '{"status":', "null", "[]", "42", '"identified"', undefined, null, 7]) {
    assert.ok(unsure(normalizeAnalysis(t)), String(t));
  }
});

test("a code fence around valid JSON is tolerated", () => {
  const r = normalizeAnalysis("```json\n" + JSON.stringify(good()) + "\n```");
  assert.equal(r.status, "identified");
});

test("bad packCount becomes null; good one is kept", () => {
  assert.equal(normalizeAnalysis(good({ containerType: "pack", packCount: 6 })).packCount, 6);
  for (const p of [-1, 0, 2.5, "six", 1000]) {
    const r = normalizeAnalysis(good({ containerType: "pack", packCount: p }));
    assert.equal(r.status, "identified");
    assert.equal(r.packCount, null);
  }
});

test("bad source entries are dropped", () => {
  const r = normalizeAnalysis(good({ sources: [
    { field: "brand", kind: "visible_on_package", url: null },
    { field: "abvPercent", kind: "rumor", url: null }, "x", { kind: "estimate" }] }));
  assert.equal(r.sources.length, 1);
});

test("unsure output has the full contract shape", () => {
  const r = normalizeAnalysis("garbage");
  for (const k of ["status", "drinkType", "brand", "productName", "sizeMl", "abvPercent",
    "containerType", "packCount", "confidence", "sources", "notes"]) assert.ok(k in r, k);
});

// ---- analyzeDrink handler ----
const signedIn = { auth: { uid: "u1" } };

test("analyzeDrink requires sign-in", async () => {
  await assert.rejects(_handleAnalyze({ data: { image: "AAAA" } }, { apiKey: "k" }), { code: "unauthenticated" });
});

test("analyzeDrink rejects missing or oversized image and wrong mime type", async () => {
  await assert.rejects(_handleAnalyze({ ...signedIn, data: {} }, { apiKey: "k" }), { code: "invalid-argument" });
  await assert.rejects(_handleAnalyze({ ...signedIn, data: { image: "AAAA", mimeType: "image/png" } },
    { apiKey: "k" }), { code: "invalid-argument" });
  const big = Buffer.alloc(5 * 1024 * 1024).toString("base64");
  await assert.rejects(_handleAnalyze({ ...signedIn, data: { image: big } }, { apiKey: "k" }),
    { code: "invalid-argument" });
});

test("analyzeDrink returns a normalized response and passes the key only to Gemini", async () => {
  let seen;
  const gemini = async (args) => { seen = args; return { ok: true, httpStatus: 200, text: JSON.stringify(good()) }; };
  const r = await _handleAnalyze({ ...signedIn, data: { image: "AAAA" } }, { apiKey: "secret-key", gemini });
  assert.equal(r.status, "identified");
  assert.equal(seen.apiKey, "secret-key");
  assert.ok(!JSON.stringify(r).includes("secret-key"));
});

test("analyzeDrink turns unparseable model text into unsure, not an error", async () => {
  const gemini = async () => ({ ok: true, httpStatus: 200, text: "I think it is a beer" });
  const r = await _handleAnalyze({ ...signedIn, data: { image: "AAAA" } }, { apiKey: "k", gemini });
  assert.equal(r.status, "unsure");
});

test("upstream quota error surfaces as resource-exhausted, without the key or raw body", async () => {
  const gemini = async () => ({ ok: false, httpStatus: 429, apiStatus: "RESOURCE_EXHAUSTED" });
  await assert.rejects(_handleAnalyze({ ...signedIn, data: { image: "AAAA" } }, { apiKey: "secret-key", gemini }),
    (e) => e.code === "resource-exhausted" && !e.message.includes("secret-key") && e.message.includes("429"));
});

test("missing key fails cleanly", async () => {
  await assert.rejects(_handleAnalyze({ ...signedIn, data: { image: "AAAA" } }, { apiKey: "" }),
    { code: "failed-precondition" });
});

test("callGemini sends the key in a header, not the URL", async () => {
  let url, init;
  const fetchImpl = async (u, i) => { url = u; init = i; return { status: 200, json: async () => ({
    modelVersion: "m", candidates: [{ content: { parts: [{ text: "{}" }] } }] }) }; };
  const r = await callGemini({ apiKey: "secret-key", imageBase64: "AAAA", fetchImpl });
  assert.ok(!url.includes("secret-key"));
  assert.equal(init.headers["x-goog-api-key"], "secret-key");
  assert.equal(r.ok, true);
});

// ---- replay mode ----
const fs = require("fs"), os = require("os"), path = require("path");
function replayDir(files) {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), "replay-"));
  fs.mkdirSync(path.join(d, "replay"));
  for (const [n, c] of Object.entries(files)) fs.writeFileSync(path.join(d, "replay", n), c);
  return d;
}

test("replay mode returns the saved response with no key and no network", async () => {
  const dir = replayDir({ "01_x.json": JSON.stringify(good({ brand: "Saved" })) });
  const gemini = async () => { throw new Error("network must not be used"); };
  const r = await _handleAnalyze({ ...signedIn, data: { photoId: "01_x" } }, { replayDir: dir, apiKey: null, gemini });
  assert.equal(r.brand, "Saved");
});

test("replay mode: missing file, bad id, and path traversal are errors; garbage file is unsure", async () => {
  const dir = replayDir({ "bad.json": "not json" });
  await assert.rejects(_handleAnalyze({ ...signedIn, data: { photoId: "nope" } }, { replayDir: dir }), { code: "not-found" });
  for (const id of ["../x", "a/b", "", undefined, 5]) {
    await assert.rejects(_handleAnalyze({ ...signedIn, data: { photoId: id } }, { replayDir: dir }), { code: "invalid-argument" });
  }
  const r = await _handleAnalyze({ ...signedIn, data: { photoId: "bad" } }, { replayDir: dir });
  assert.equal(r.status, "unsure");
});

test("replay mode still requires sign-in", async () => {
  await assert.rejects(_handleAnalyze({ data: { photoId: "x" } }, { replayDir: "/tmp" }), { code: "unauthenticated" });
});
