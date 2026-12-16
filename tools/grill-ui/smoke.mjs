#!/usr/bin/env node
// End-to-end smoke test of the vendored UI plus our overlay. No dependencies.
// Run: node tools/grill-ui/smoke.mjs   (needs Node 20+). Exits non-zero on the first failed check.
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../skills/grill-ui");
const server = path.join(root, "ui", "server.mjs");
const home = fs.mkdtempSync(path.join(os.tmpdir(), "grill-ui-smoke-"));
const proj = fs.mkdtempSync(path.join(os.tmpdir(), "grill-ui-proj-"));
const env = { ...process.env, GRILL_HOME: home };
let pid = null;

const fail = (msg) => { console.error("FAIL:", msg); cleanup(); process.exit(1); };
const ok = (msg) => console.log("ok  ", msg);
function cleanup() {
  if (pid) { try { process.kill(pid); } catch {} }
  fs.rmSync(home, { recursive: true, force: true }); fs.rmSync(proj, { recursive: true, force: true });
}
function run(args, input) {
  const r = spawnSync("node", [server, ...args], { cwd: proj, env, input, encoding: "utf8" });
  return { code: r.status, out: (r.stdout || "").trim(), err: (r.stderr || "").trim() };
}
function patch(session, obj, label) {
  const r = run(["patch", "--session", session], JSON.stringify(obj));
  if (r.code !== 0) fail(`${label}: patch rejected: ${r.err}`);
  ok(label);
}

// 1. overlay applied to the files we ship
const src = fs.readFileSync(server, "utf8"), page = fs.readFileSync(path.join(root, "ui", "page.html"), "utf8");
if (!src.includes('".grill-ui"')) fail("server.mjs overlay missing (session folder)");
if (!page.includes("grill-ui overlay")) fail("page.html overlay missing (Visualize hidden)");
if (page.includes("the design doc was written")) fail("page.html still claims a design doc is written");
if (!page.includes("async function discuss(")) fail("page.html overlay missing (discussion sends right away)");
if (!page.includes('"→ " + esc(keyLabel(s.answer))')) fail("page.html overlay missing (footer escapes the staged option key, upstream #46)");
ok("overlay present in ui/");

// 2. new + plain question (no level, no ratings) as the skill's default mode writes it
const created = run(["new", "--topic", "smoke", "--intent", "test"]);
if (created.code !== 0) fail("new: " + created.err);
const session = JSON.parse(created.out).session;
patch(session, { agent: { status: "waiting" }, questions: [
  { id: "q1", round: 1, title: "Storage", body: "Where?", options: [{ k: "A", text: "File" }, { k: "B", text: "DB" }], rec: { option: "A" } },
  { id: "q2", round: 1, title: "Name", body: "Call it?", rec: { text: "Yes, Customer." } } ] }, "plain questions accepted");

// 3. opt-in annotation shape still accepted (guards the --ratings mode against upstream schema changes)
patch(session, { questions: [
  { id: "q3", round: 2, deps: ["q1"], title: "Retry owner", body: "Who?", level: "check", levelReason: "high stakes, clear answer",
    options: [{ k: "A", text: "Row", ratings: { ux: "good", correct: "good", risk: "mixed", cost: "good" } }, { k: "B", text: "Device", ratings: { ux: "mixed", correct: "poor", risk: "poor", cost: "good" } }],
    rec: { option: "A" } } ] }, "level and ratings accepted");

// 4. explore (upstream behavior: a pros/cons table per option)
patch(session, { questions: [{ id: "q1", explore: { rows: [
  { option: "A", pros: ["simple", "diffable"], cons: ["no queries", "locking"] },
  { option: "B", pros: ["queries", "transactions"], cons: ["a server", "migrations"] } ] } }] }, "explore table accepted");

// 5. serve, load the page, post a Send, receive it
const served = run(["serve", "--session", session, "--detach"]);
if (served.code !== 0) fail("serve: " + served.err + served.out);
const ready = JSON.parse(served.out.split("\n").filter(Boolean).pop());
pid = ready.pid; const url = ready.url;
const res = await fetch(url); const html = await res.text();
if (res.status !== 200 || !html.includes("grill-ui overlay")) fail("served page is wrong");
ok("page served with overlay");
const sent = await fetch(new URL("send", url), { method: "POST", headers: { "content-type": "application/json" },
  body: JSON.stringify({ actions: [{ q: "q1", type: "answer", kind: "accept" }, { type: "finish" }] }) });
if (!sent.ok) fail("POST /send " + sent.status);
const pend = run(["pending", "--session", session]);
if (!pend.out.includes('"type":"finish"')) fail("pending did not return the send: " + pend.out);
ok("send delivered");

// 6. acknowledge and finish
patch(session, { agent: { status: "waiting", handled: 1 }, questions: [{ id: "q1", status: "answered", answer: { kind: "accept" } }], finished: {} }, "finish accepted");
const state = JSON.parse(fs.readFileSync(path.join(session, "state.json"), "utf8"));
if (!state.finished || !state.finished.at) fail("server did not stamp finished.at");
ok("finished stamped");

cleanup(); console.log("all checks passed");
