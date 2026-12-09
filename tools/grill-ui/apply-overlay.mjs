#!/usr/bin/env node
// Applies the small overlay this skill needs on top of the pristine upstream UI files.
// Every replacement must match exactly once, or the script exits non-zero: when upstream
// changes the text around a patch point, the sync fails loudly instead of shipping a stale overlay.
// usage: node apply-overlay.mjs <dir containing server.mjs and page.html>
import fs from "node:fs";
import path from "node:path";

const dir = process.argv[2];
if (!dir) { console.error("usage: apply-overlay.mjs <ui dir>"); process.exit(2); }

const edits = {
  "server.mjs": [
    // Own session store, so this skill never collides with an installed grill-with-ui.
    ['".grill-with-ui"', '".grill-ui"'],
  ],
  "page.html": [
    // This skill writes no design doc; Finish only confirms the shared understanding.
    ['Finished · the design doc was written to ${S.finished.doc || S.doc || "the doc path"}${S.finished.visual ? ", the visual to " + S.finished.visual : ""}${S.finished.at ? " at " + timeOf(S.finished.at) : ""}.',
     'Finished · shared understanding confirmed${S.finished.at ? " at " + timeOf(S.finished.at) : ""}.'],
    ['Finish this grill? Everything staged goes with it; the agent writes the design doc and stops.',
     'Finish this grill? Everything staged goes with it; you are confirming that you and the agent share an understanding.'],
    ['Every question is settled. Finish writes the design doc.',
     'Every question is settled. Finish confirms the shared understanding.'],
    // Visualize needs upstream's drawing machinery, which this skill leaves out.
    ['</style>', '  #visualize, #subagent-opt { display: none !important; } /* grill-ui overlay */\n</style>'],
  ],
};

let bad = 0;
for (const [file, list] of Object.entries(edits)) {
  const p = path.join(dir, file);
  let text = fs.readFileSync(p, "utf8");
  for (const [from, to] of list) {
    const n = text.split(from).length - 1;
    if (n !== 1) { console.error(`${file}: expected exactly 1 match, found ${n} for: ${from.slice(0, 70)}…`); bad++; continue; }
    text = text.replace(from, () => to);
  }
  fs.writeFileSync(p, text);
}
process.exit(bad ? 1 : 0);
