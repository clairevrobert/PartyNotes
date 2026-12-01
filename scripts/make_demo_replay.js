#!/usr/bin/env node
// Builds testdata/demo_replay/ for DEMOING replay mode in the app: the 20 photos plus
// preloaded answers taken from labels.csv (Claire's ground truth), NOT from Gemini.
// It never writes testdata/images/replay/, which is reserved for real model output
// (check B compares that folder to labels.csv, so filling it from labels.csv would be circular).
// Usage: node scripts/make_demo_replay.js   then launch the app with
//   -replayDir <repo>/testdata/demo_replay
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const images = path.join(root, "testdata", "images");
const out = path.join(root, "testdata", "demo_replay");

const lines = fs.readFileSync(path.join(images, "labels.csv"), "utf8").split(/\r?\n/).filter(Boolean);
if (lines.shift() !== "photoId,drinkType,brand,sizeMl,abvPercent,packaged,notes") throw new Error("unexpected labels.csv header");

// containerType is not a labels.csv column; it is read from the first words of `notes`.
function containerFromNotes(notes) {
  const n = notes.trim().toLowerCase();
  if (n.startsWith("carton")) return "carton";
  if (n.startsWith("can")) return "can";
  if (n.startsWith("bottle") || n.startsWith("shooter bottle")) return "bottle";
  if (n.startsWith("draft_or_glass")) return "draft_or_glass";
  return "unknown";
}

fs.rmSync(path.join(out, "replay"), { recursive: true, force: true });
fs.mkdirSync(path.join(out, "replay"), { recursive: true });
const photosLink = path.join(out, "photos");
if (!fs.existsSync(photosLink)) fs.symlinkSync(path.join("..", "images", "photos"), photosLink);

for (const line of lines) {
  const [photoId, drinkType, brand, sizeMl, abv, , ...rest] = line.split(",");
  const notes = rest.join(",");
  const response = {
    status: "identified", drinkType, brand: brand || null, productName: brand || null,
    sizeMl: Number(sizeMl), abvPercent: Number(abv), containerType: containerFromNotes(notes),
    packCount: null, confidence: "high", sources: [], notes: "DEMO ANSWER from labels.csv, not model output",
  };
  fs.writeFileSync(path.join(out, "replay", `${photoId}.json`), JSON.stringify(response, null, 2) + "\n");
}
fs.writeFileSync(path.join(out, "README.md"), `# Demo replay (NOT model output)

Preloaded answers for trying replay mode in the app. Built by \`node scripts/make_demo_replay.js\`
from testdata/images/labels.csv (your ground truth), with containerType read from its notes column.
These are NOT Gemini responses and must never be used for check B (it would compare labels to labels).

Use: launch the app with \`-replayDir <repo>/testdata/demo_replay\`. photos/ links to ../images/photos.
Real model output for check B goes in testdata/images/replay/.
`);
console.log(`Wrote ${lines.length} demo answers to ${path.relative(root, out)}/replay`);
