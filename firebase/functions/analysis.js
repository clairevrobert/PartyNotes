// Response contract for analyzeDrink (docs/CONTRACTS.md section 2): validation and the
// Gemini prompt. No network, no secrets, so it is unit tested without credentials.
// Anything unparseable or out of range becomes "unsure" (the app then logs 14 g).

const DRINK_TYPES = ["beer", "wine", "spirit", "cocktail", "seltzer", "ready_to_drink", "other", "unknown"];
const CONTAINER_TYPES = ["can", "bottle", "carton", "pack", "draft_or_glass", "other", "unknown"];
const CONFIDENCES = ["high", "medium", "low"];
const SOURCE_KINDS = ["visible_on_package", "manufacturer", "retailer", "other_web", "estimate"];
const SIZE_RANGE = [1, 2000];
const ABV_RANGE = [0, 95]; // 0 = non-alcoholic (contract amended Dec 1, 2026)
const PACK_COUNT_RANGE = [1, 100];

const isNumber = (v) => typeof v === "number" && Number.isFinite(v);
const str = (v) => (typeof v === "string" ? v : null);

function unsureResponse(reason) {
  return {
    status: "unsure", drinkType: "unknown", brand: null, productName: null, sizeMl: null,
    abvPercent: null, containerType: null, packCount: null, confidence: "low",
    sources: [], notes: reason,
  };
}

/** Models sometimes wrap JSON in a code fence even when asked not to. */
function stripFence(text) {
  const m = /^\s*```(?:json)?\s*([\s\S]*?)\s*```\s*$/i.exec(text);
  return m ? m[1] : text;
}

/** Validates model output (string or object). Always returns a full contract object. */
function normalizeAnalysis(raw) {
  let obj = raw;
  if (typeof raw === "string") {
    try { obj = JSON.parse(stripFence(raw)); } catch { return unsureResponse("malformed JSON"); }
  }
  if (obj === null || typeof obj !== "object" || Array.isArray(obj)) return unsureResponse("not a JSON object");
  if (obj.status !== "identified" && obj.status !== "unsure") return unsureResponse("invalid status");
  if (obj.status === "unsure") return unsureResponse(str(obj.notes) || "model unsure");
  if (!DRINK_TYPES.includes(obj.drinkType)) return unsureResponse("invalid drinkType");
  if (!CONTAINER_TYPES.includes(obj.containerType)) return unsureResponse("invalid containerType");
  if (!CONFIDENCES.includes(obj.confidence)) return unsureResponse("invalid confidence");
  if (!isNumber(obj.sizeMl)) return unsureResponse("invalid sizeMl");
  if (!isNumber(obj.abvPercent)) return unsureResponse("invalid abvPercent");
  if (obj.sizeMl < SIZE_RANGE[0] || obj.sizeMl > SIZE_RANGE[1]) return unsureResponse("sizeMl out of range");
  if (obj.abvPercent < ABV_RANGE[0] || obj.abvPercent > ABV_RANGE[1]) return unsureResponse("abvPercent out of range");

  const pc = obj.packCount;
  const packCount = Number.isInteger(pc) && pc >= PACK_COUNT_RANGE[0] && pc <= PACK_COUNT_RANGE[1] ? pc : null;
  const sources = Array.isArray(obj.sources)
    ? obj.sources
        .filter((s) => s && typeof s === "object" && typeof s.field === "string" && SOURCE_KINDS.includes(s.kind))
        .map((s) => ({ field: s.field, kind: s.kind, url: str(s.url) }))
    : [];
  return {
    status: "identified", drinkType: obj.drinkType, brand: str(obj.brand), productName: str(obj.productName),
    sizeMl: obj.sizeMl, abvPercent: obj.abvPercent, containerType: obj.containerType, packCount,
    confidence: obj.confidence, sources, notes: str(obj.notes),
  };
}

const PROMPT = `You identify one drink from a photo for a blood-alcohol estimate app.
Return ONLY a JSON object with exactly these keys:
status ("identified" or "unsure"), drinkType (one of ${DRINK_TYPES.join(", ")}), brand, productName,
sizeMl, abvPercent, containerType (one of ${CONTAINER_TYPES.join(", ")}), packCount, confidence
(high, medium, or low), sources (array of {field, kind, url}), notes.
Rules:
- Use null for any value you cannot determine. Never invent a brand, size, or ABV.
- sizeMl is the size of ONE container as printed on its label, in mL (convert fl oz: 1 fl oz = 29.5735 mL).
  For a multi-pack it is one can or bottle, not the whole pack.
- abvPercent is a percent number (5.0 means 5%), read from the label when visible. Use 0 for a drink with no alcohol.
- containerType "pack" means several containers together (six-pack, case); then packCount is your count of
  containers in the photo, otherwise null. "carton" is a single carton or box. "draft_or_glass" is an unpackaged pour.
- drinkType "ready_to_drink" is a pre-mixed packaged drink (hard tea, malt beverage, canned cocktail);
  "cocktail" is a mixed drink with no package. Non-alcoholic drinks are "other".
- sources: for each of brand, sizeMl, abvPercent say where it came from: "visible_on_package" if you read it
  on the label, otherwise "estimate". You cannot browse the web, so do not claim manufacturer or retailer sources.
- If the photo is not a drink or you cannot tell, return status "unsure" with the other fields null.
- notes: one short sentence, optional.`;

const MODEL = "gemini-3.8-flash";

/** One Gemini call. The key goes in a header, never in the URL, and is never logged. */
async function callGemini({ apiKey, imageBase64, fetchImpl = fetch }) {
  const res = await fetchImpl(
    `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
    {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": apiKey },
      body: JSON.stringify({
        contents: [{ parts: [{ text: PROMPT }, { inline_data: { mime_type: "image/jpeg", data: imageBase64 } }] }],
        generationConfig: { responseMimeType: "application/json", temperature: 0 },
      }),
    });
  const status = res.status;
  let body = null;
  try { body = await res.json(); } catch { /* leave null */ }
  if (status !== 200) {
    const apiStatus = body && body.error && body.error.status ? body.error.status : "";
    return { ok: false, httpStatus: status, apiStatus };
  }
  const text = body?.candidates?.[0]?.content?.parts?.map((p) => p.text || "").join("") ?? "";
  return { ok: true, httpStatus: status, text, modelVersion: body?.modelVersion ?? null };
}

module.exports = { normalizeAnalysis, unsureResponse, callGemini, PROMPT, MODEL, DRINK_TYPES, CONTAINER_TYPES };
