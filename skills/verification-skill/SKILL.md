---
name: verification-skill
description: "Create a project-local verification skill (`verify-<app>`) that drives the real app as a user does, or audit and update an existing one to match current code. Use for /verification-skill, creating a verification/control skill for a repo, or syncing an existing verify-* skill and its feature map with current behavior."
user-invocable: true
disable-model-invocation: true
---

# Verification Skill

Create a project-local verification skill (`<skills>/verify-<app>/`) or update an existing one so it stays consistent with current code. Write all generated instructions for a cold agent reading mid-task, not for a human.

`<skills>` is the repo's project skill folder (`.cursor/skills/`, `.claude/skills/`, `.pi/skills/`, `.agents/skills/`, `.codebuddy/skills/`, `.workbuddy/skills/`). Reuse whichever the repo already uses; otherwise match the active harness.

## Mode selection

Scan `<skills>` for a project-local verification skill (typically `verify-*/`) containing Launch/Drive sections and a `features/` map:

- **None found** → run **Create**.
- **One found** → run **Update** (unless the user explicitly asks to create one for another app or surface).
- **Multiple found** → ask the user which one to update, or whether to create a new one.

## Edit scope & outcomes

- **Create**: if the repo fails to build or start as-is, fix or report that precisely before generating; never write a skill against a broken base. If an irrelevant missing asset blocks startup (unused static dir, sample config), the generated skill may create it marked as verification scaffolding and remove it in cleanup.
- **Update**: edit only the verification skill's own directory (`SKILL.md`, `features/`, owned harness scripts). Never edit product code. Separate doc drift (fix map/skill), harness gap (fix harness and re-prove live), and product regression (report to user; never paper over in docs).

End every run with one explicit outcome plus a concise coverage summary (features covered, unreachable prerequisites, confirmed drift/fixes, product regressions, stand-in caveats). Leave git commits and PRs to the user. Keep scratch run notes outside git; never commit them.

- **`created`** — new verification skill generated, seeded, and proved live on one feature.
- **`clean`** — every mapped feature got source and live coverage; no edits needed.
- **`changed`** — proven doc, harness, or map fixes applied and re-verified.
- **`blocked`** — build/start failed, coverage could not finish, or a fix could not be verified; state the exact blocker.

## Generated skill contract

`<skills>/verify-<app>/SKILL.md` requires YAML frontmatter (`name: verify-<app>` and a `description` naming the app, surface, and trigger) and six grounded sections (no placeholders):

- **Launch**: exact start command, readiness signal proving usable state from an empty data dir (including migrations and seed data — not just a responding process or early DB health check), and teardown. For short-lived CLIs/TUIs, build/install once and run each drive in its own isolated PTY or tmux session.
- **Doctor**: one read-only check answering "is this instance worth driving?" — process up, right version/build, port owned by us, auth valid.
- **Drive**: harness recipe with real selectors/commands from this repo. Prefer stable handles (ARIA roles/names, data attributes, prompt strings, routes) over coordinates or tab order.
- **Evidence**: what to capture and where. Require real user paths (no internal setters or test-only endpoints), action + resulting state (not only the final screen), side-effect checks (files, DB rows, messages) alongside visible output, and mocks only at existing production boundaries. For dry-run/test modes, verify by observation (files, network, git refs) what is actually skipped.
- **Cleanup**: tear down only instances started by this run (never kill by process name). Remove instances and scratch state; **never** remove evidence — proof artifacts must survive teardown at the named location.
- **Helpers**: every shipped script must be executable (`chmod +x`) with its exact invocation documented in `SKILL.md`.

`<skills>/verify-<app>/features/` holds `README.md` plus one file per user-facing feature, following [references/feature-map-format.md](references/feature-map-format.md). If seed data lacks a precondition a journey needs, report failure and record the reason in that feature's `Gotchas` — never weaken a journey to pass. Driving one entry point does not prove other mapped entry points.

## Live-execution invariants

Hold these invariants throughout every live verification (both Create proof and Update live pass):

1. **Health-check discipline**: run `doctor` before the first drive, on each fresh session when sessions are the unit, and after any failed drive. Where `doctor` cannot see the failure (e.g. wedged UI state on a healthy process), reset to a known state or relaunch instead of guessing.
2. **Evidence durability**: after cleanup, verify proof artifacts still exist at the named location — never assume.
3. **Zero residue**: clean up after every failed iteration too, whether the session is stuck, exited, or shared (on a shared instance, clean the residue, not the instance). Run final teardown after the last drive, including any re-proofs.
4. **Stand-in disclosure**: if proved in a stand-in environment (container vs fresh VM, local stack vs remote), list every setup step the stand-in performed that the real target will not.

## Create workflow

1. **Interview the repo (not the user).** Answer from code and ask only what cannot be observed:
   - **Surface**: web UI, CLI/TUI, desktop, API, mobile, or library (pick primary, note the rest).
   - **Run**: local start command (prefer documented dev scripts/Makefile/README), ports, env vars, seed data, auth.
   - **Drive**: existing harnesses first (Playwright/Cypress, expect, PTY, curl, debug port), then generic recipes (browser/CDP, tmux/PTY, HTTP).
   - **Observe**: screenshots, terminal transcripts, response bodies, logs, exit codes, DB state.
   - **Isolate**: can two instances run side by side (ports, data dirs, profiles)? If not, state it explicitly so agents refuse to double-drive a shared instance.
2. **Generate `<skills>/verify-<app>/SKILL.md`** per the contract above.
3. **Seed `<skills>/verify-<app>/features/`** with `README.md` and the top 3–5 user-facing features from routes, commands, menus, or docs per [references/feature-map-format.md](references/feature-map-format.md).
4. **Prove before finishing.** Execute the generated skill end to end once: launch, doctor, drive **one** mapped feature, capture evidence, clean up — holding all live-execution invariants. Fix failures and re-run until green. An unexecuted skill is a draft, not a deliverable.

## Update workflow

The unit of rigor is the **feature**: cover every mapped feature from source and live without terminalizing every bullet.

1. **Index hygiene**: read `features/README.md` and glob sibling files; fix missing, extra, duplicate, or dead entries.
2. **Source wave**: spawn one read-only subagent per feature file concurrently. Each reads source to answer "how does this user-facing feature work?", flags likely doc drift with citations, and returns one concise live-verification recipe. Subagents never drive the app and never edit files. Required return shape: `feature summary / source entry points / likely drift or none / one recipe`.
3. **Reconcile**: merge overlapping recipes into as few app states as practical. Spot-check cited drift without re-proving clean claims. Sweep recent git churn for unmapped user-facing surfaces — require a concrete source path before calling one missing; add a feature file (and index entry) for confirmed missing surfaces so the live pass covers them.
4. **Live pass** *(required even when source looks clean)*: coordinator owns all driving, following the skill's own Launch model (long-lived serial instance vs fresh isolated session per drive). Exercise every feature at least once while holding all live-execution invariants:
   - If `doctor` fails due to skill drift, fix within edit scope, restart only what the fix invalidated, and retry once before calling `blocked`.
   - Mark a feature `verified-unreachable` only with the concrete unmet prerequisite (auth, entitlement, OS, external state) and attempted route; if the map omitted that prerequisite, treat that as doc drift and fix the map.
5. **Triage** *(within edit scope)*:
   - Wrong or missing user-POV description or preconditions → **doc drift** → fix `SKILL.md` / feature map.
   - Working behavior the harness cannot drive → **harness gap** → fix harness (following the Helpers rule) and re-drive live before finishing.
   - Broken app behavior → **product regression** → report to the user; do not edit product code or mask it in docs.
6. **Verify & report**: run final teardown after the last drive (including re-proofs), confirm evidence survives, re-read every modified file, and report the outcome (`clean`, `changed`, or `blocked`) and coverage.
