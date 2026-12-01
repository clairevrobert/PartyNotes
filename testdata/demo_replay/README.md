# Demo replay (NOT model output)

Preloaded answers for trying replay mode in the app. Built by `node scripts/make_demo_replay.js`
from testdata/images/labels.csv (your ground truth), with containerType read from its notes column.
These are NOT Gemini responses and must never be used for check B (it would compare labels to labels).

Use: launch the app with `-replayDir <repo>/testdata/demo_replay`. photos/ links to ../images/photos.
Real model output for check B goes in testdata/images/replay/.
