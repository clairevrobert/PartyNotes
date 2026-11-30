// Phase 0 placeholder so the Functions emulator has something to load.
// The Gemini analysis function arrives in Phase 3. The key lives in
// Cloud Function secrets, never in this repo.
const { onCall } = require("firebase-functions/v2/https");

exports.ping = onCall(() => ({ ok: true }));
