// analyzeDrink (docs/CONTRACTS.md section 2). The Gemini key exists only as a Cloud
// Function secret (or the local emulator .env). It is never returned or logged.
//
// Replay mode (no network, no credentials): set ANALYZE_REPLAY_DIR to a folder such as
// testdata/images and send { photoId }. The function returns replay/<photoId>.json.
const fs = require("fs");
const path = require("path");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { normalizeAnalysis, callGemini } = require("./analysis");

const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
const MAX_IMAGE_BYTES = 4 * 1024 * 1024; // request is a ~1024 px JPEG, far below this
const PHOTO_ID = /^[A-Za-z0-9_-]{1,80}$/;

exports.ping = onCall(() => ({ ok: true }));

function replayResponse(dir, photoId) {
  if (typeof photoId !== "string" || !PHOTO_ID.test(photoId)) {
    throw new HttpsError("invalid-argument", "photoId is required in replay mode.");
  }
  const file = path.join(dir, "replay", `${photoId}.json`);
  if (!fs.existsSync(file)) throw new HttpsError("not-found", `No saved response for ${photoId}.`);
  return fs.readFileSync(file, "utf8");
}

async function handleAnalyze(request, { replayDir, apiKey, gemini = callGemini }) {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in first.");
  const data = request.data || {};

  if (replayDir) return normalizeAnalysis(replayResponse(replayDir, data.photoId));

  const image = data.image;
  if (typeof image !== "string" || image.length === 0) {
    throw new HttpsError("invalid-argument", "image (base64 JPEG) is required.");
  }
  if (data.mimeType !== undefined && data.mimeType !== "image/jpeg") {
    throw new HttpsError("invalid-argument", "Only image/jpeg is accepted.");
  }
  if (Buffer.byteLength(image, "base64") > MAX_IMAGE_BYTES) {
    throw new HttpsError("invalid-argument", "Image is too large. Resize to 1024 px first.");
  }
  if (!apiKey) throw new HttpsError("failed-precondition", "The analysis service is not configured.");

  const result = await gemini({ apiKey, imageBase64: image });
  if (!result.ok) {
    // Never forward the raw upstream body. Report the status so quota problems are visible.
    const code = result.httpStatus === 429 ? "resource-exhausted" : "unavailable";
    throw new HttpsError(code, `Analysis failed (upstream HTTP ${result.httpStatus} ${result.apiStatus}).`.trim());
  }
  return normalizeAnalysis(result.text);
}

exports.analyzeDrink = onCall(
  { secrets: [GEMINI_API_KEY], maxInstances: 5, memory: "256MiB" },
  (request) => {
    const replayDir = process.env.ANALYZE_REPLAY_DIR || null;
    return handleAnalyze(request, { replayDir, apiKey: replayDir ? null : GEMINI_API_KEY.value() });
  });

exports._handleAnalyze = handleAnalyze; // for tests
