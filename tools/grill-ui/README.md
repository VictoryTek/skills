# grill-ui maintenance

The skill is in [`skills/grill-ui/`](../../skills/grill-ui/SKILL.md). This folder holds the tooling, which is not installed with it. Moved here from VictoryTek/grill-ui.

- **The method** (`grilling`, and `domain-modeling` for `GLOSSARY.md` and ADRs) is Matt Pocock's and is not in this repo. `SKILL.md` loads those skills by name on every run, so both must be installed.
- **The UI** (`ui/`) is a vendored copy of [jasonku09/grill-with-ui](https://github.com/jasonku09/grill-with-ui) (MIT): a local Node server plus one HTML page. Needs Node 20+.
- Not carried over from upstream: its own interview method, the Visualize button, and the design doc written at Finish. Importance levels and option ratings are opt-in (`/grill-ui --ratings`).

## Staying in sync with upstream

`.github/workflows/sync-grill-ui.yml` runs weekly (and on demand from the Actions tab). It copies upstream's latest `server.mjs`, `page.html` and `markdown.mjs`, re-applies the overlay, runs the smoke test, and opens a pull request. If the overlay no longer matches or the test fails, it opens an issue instead. It needs Settings > Actions > General > "Allow GitHub Actions to create and approve pull requests". Checks on that pull request wait until you click "Approve workflows to run".

Locally: `tools/grill-ui/sync-upstream.sh [ref]`, then `node tools/grill-ui/smoke.mjs`.
