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
    // A discussion message asks the agent something; it is not part of the answer batch, so it
    // goes at once. While another send still waits on the agent, it is staged for the next Send.
    ['// Explore deeper skips staging: one click, one event, so the table is on its way at once.',
     `// grill-ui overlay: a discussion message goes to the agent at once, like Explore deeper. While
// another send still waits on the agent (or the post fails), it is staged for the next Send.
async function discuss(id, text) {
  if (sendState(false).disabled) return stageThread(id, text);
  if (local.drafts[id]) delete local.drafts[id].thread; commit(); // empty the box now, so a second press finds nothing to send
  const actions = [{ q: id, type: "thread", text }];
  const j = await post(actions);
  if (!j) { (st(id).thread = st(id).thread || []).push(text); return commit(); } // keep anything typed since
  local.pending.push({ seq: j.seq, at: new Date().toISOString(), actions }); commit();
}
// Explore deeper skips staging: one click, one event, so the table is on its way at once.`],
    ['$("stage-thread").onclick = () => { const t = $("thread-in").value.trim(); if (t) stageThread(q.id, t); };',
     '$("stage-thread").onclick = () => { const t = $("thread-in").value.trim(); if (t) discuss(q.id, t); };'],
    ['if (act.id === "thread-in") { const q = byId(selected); if (q) { e.preventDefault(); stageThread(q.id, t); return; } }',
     'if (act.id === "thread-in") { const q = byId(selected); if (q) { e.preventDefault(); discuss(q.id, t); return; } }'],
    ['<button id="stage-thread" type="button" title="Stage message (⌘↩)">Add to discussion</button>',
     '<button id="stage-thread" type="button" title="Send this message to the agent now (⌘↩)">Ask the agent</button>'],
    ['Ask anything about this question; the agent answers here on the next send.',
     'Ask anything about this question; the agent answers here.'],
    // A question with only a staged message is not "staged" as if it had an answer.
    ['const mark = s ? `<span class="mark staged">staged</span>`',
     'const mark = s ? `<span class="mark staged">${s.answer || s.defer || s.reopen ? "staged" : "msg"}</span>`'],
    // Upstream PR #46 (issue #45): the footer wrote a staged option key into innerHTML unescaped.
    // Drop this entry once upstream merges it; the sync then fails here to say so.
    ['bits.push(keysOf(s.answer).length ? "→ " + keyLabel(s.answer) : "→ text");',
     'bits.push(keysOf(s.answer).length ? "→ " + esc(keyLabel(s.answer)) : "→ text");'],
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
