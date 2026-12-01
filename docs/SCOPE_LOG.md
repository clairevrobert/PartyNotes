
2026-11-30: Phase 2 photo-to-drink logging deferred to Phase 3. Phase 2 logs drinks by manual entry only, because the Gemini pipeline and replay do not exist yet and the brief did not say what to use instead. (Claire's decision.)
2026-11-30: Added container and servings handling to Phase 3 (CONTRACTS section 2: `containerType`, `packCount`, ask-how-many rules for packs and multi-serve bottles). Reason: a bottle or pack photo cannot show how much was drunk. Core tier; no data model or rules change. (Claire's decision.)
2026-11-30: Added drinkType `ready_to_drink` and containerType `carton` to CONTRACTS section 2. No data model or rules change. (Claire's decision.)
2026-11-30: Check B photos now live in testdata/images/photos with labels.csv at testdata/images/labels.csv (was testdata/drinks). No scope change; layout only. (Claire's decision.)
2026-12-01: CONTRACTS section 2 now accepts abvPercent 0 (non-alcoholic drinks log 0 g). Reason: labels.csv has 3 non-alcoholic drinks. NightTracker still rejects 0 g, so the app records such a drink without calling it. (Claire's decision.)
2026-12-01: Phase 3 logic lives in a new local package ios/AnalysisKit instead of the app target, because new Swift code may only go under ios/ and BACKit is off limits. No scope change.
