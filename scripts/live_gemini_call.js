#!/usr/bin/env node
// ONE live Gemini call for ONE photo, using the same code as the analyzeDrink function.
// Usage: node scripts/live_gemini_call.js <photoId> [--save-replay]
// The key is read from ./.env or the environment and is never printed or written.
// Writes testdata/images/results/live_call_<photoId>_<date>.md (status, raw model text).
// --save-replay also writes the RAW model text to testdata/images/replay/<photoId>.json.
const fs = require("fs");
const path = require("path");
const { callGemini, normalizeAnalysis, MODEL } = require("../firebase/functions/analysis");

const root = path.join(__dirname, "..");
const images = path.join(root, "testdata", "images");
const ids = process.argv.slice(2).filter((a) => !a.startsWith("--"));
if (ids.length !== 1 || !/^[A-Za-z0-9_-]+$/.test(ids[0])) {
  console.error("usage: node scripts/live_gemini_call.js <photoId> [--save-replay]  (exactly one photo)");
  process.exit(2);
}
const photoId = ids[0];
const saveReplay = process.argv.includes("--save-replay");

function readKey() {
  if (process.env.GEMINI_API_KEY) return process.env.GEMINI_API_KEY.trim();
  const envFile = path.join(root, ".env");
  if (!fs.existsSync(envFile)) return "";
  const m = /^GEMINI_API_KEY=(.*)$/m.exec(fs.readFileSync(envFile, "utf8"));
  return m ? m[1].trim().replace(/^["']|["']$/g, "") : "";
}

(async () => {
  const apiKey = readKey();
  if (!apiKey) { console.error("No GEMINI_API_KEY in the environment or ./.env"); process.exit(2); }
  const photos = path.join(images, "photos");
  const file = fs.readdirSync(photos).find((n) => path.parse(n).name === photoId);
  if (!file) { console.error(`No photo ${photoId} in testdata/images/photos`); process.exit(2); }
  const imageBase64 = fs.readFileSync(path.join(photos, file)).toString("base64");

  const startedAt = new Date().toISOString();
  let result;
  try { result = await callGemini({ apiKey, imageBase64 }); }
  catch (e) { result = { ok: false, httpStatus: 0, apiStatus: `network error: ${String(e.message || e)}` }; }

  const lines = [
    `# Live Gemini call: ${photoId}`, "",
    `Command: \`node scripts/live_gemini_call.js ${photoId}${saveReplay ? " --save-replay" : ""}\``,
    `Date (UTC): ${startedAt}`, `Model: ${MODEL} (no search tool)`, `Photo: testdata/images/photos/${file}`,
    `HTTP status: ${result.httpStatus}${result.apiStatus ? " " + result.apiStatus : ""}`,
  ];
  if (result.ok) {
    lines.push(`modelVersion: ${result.modelVersion}`, "", "Raw model text:", "```json", result.text, "```", "",
      "After the function's normalizer:", "```json", JSON.stringify(normalizeAnalysis(result.text), null, 2), "```");
  } else {
    lines.push("", "The call FAILED. No response text. Nothing was substituted from replay.");
  }
  let report = lines.join("\n") + "\n";
  if (report.includes(apiKey)) report = report.split(apiKey).join("[REDACTED]");   // belt and braces

  const results = path.join(images, "results");
  fs.mkdirSync(results, { recursive: true });
  const out = path.join(results, `live_call_${photoId}_${startedAt.slice(0, 10)}.md`);
  fs.writeFileSync(out, report);
  console.log(report);
  console.log(`Saved: ${path.relative(root, out)}`);

  if (result.ok && saveReplay) {
    let parses = true;
    try { JSON.parse(result.text); } catch { parses = false; }
    if (parses) {
      fs.mkdirSync(path.join(images, "replay"), { recursive: true });
      fs.writeFileSync(path.join(images, "replay", `${photoId}.json`), result.text.endsWith("\n") ? result.text : result.text + "\n");
      console.log(`Saved raw model output as replay/${photoId}.json`);
    } else console.log("Model text was not valid JSON, so no replay file was written.");
  }
  process.exit(result.ok ? 0 : 1);
})();
