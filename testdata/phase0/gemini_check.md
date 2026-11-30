# Phase 0 Gemini check (2026-11-29)

Key read from .env (not logged). Endpoint: v1beta generateContent.

| Call | Result |
|---|---|
| GET models/gemini-3.8-flash | HTTP 200. Name "Gemini 3.8 Flash"; supports generateContent; thinking: true |
| POST generateContent, prompt "Say OK.", no tools | HTTP 200. modelVersion "gemini-3.8-flash", text "OK." |
| POST generateContent with tools [{google_search:{}}] (Modelo Especial ABV/size question) | HTTP 429 RESOURCE_EXHAUSTED ("exceeded your current quota"), tried twice |

Conclusion: the model ID is valid and usable with this key.
Search grounding is NOT verified: the key has no quota for it right now.
Likely a free-tier limit on grounding, but that cause is unconfirmed.

# Phase 0 app check
ios_emulator_signin.png: app launched on the iPhone 17 simulator (iOS 26.2) and
signed in anonymously against the local Auth emulator (127.0.0.1:9099).
Emulators (Auth 9099, Firestore 8080, Functions 5001, Storage 9199) all started
via `npx firebase emulators:start` in firebase/.
