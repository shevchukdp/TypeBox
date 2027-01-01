# TypeBox - project rules (eternal quality contract)

Rules that never change between waves. They are enforced by tests/gates, not by
trust. Companion docs: [VERSIONING.md](VERSIONING.md), [RELEASE.md](RELEASE.md),
[TASKS.md](TASKS.md), [HANDOFF-2026-12-21.md](HANDOFF-2026-12-21.md),
[PLAYBOOK-AI-DEV.md](PLAYBOOK-AI-DEV.md),
[DEV-RELEASE-GUIDE.md](DEV-RELEASE-GUIDE.md).

---

## 1. Never publish broken

A release exists only after the gate has passed **on the downloaded release bytes**
(zip from GitHub Releases). "Should work" is not evidence; "verified" is.

## 2. Every claim = evidence

- Version / commit / CI: GitHub API (`head_sha`, `status=success`, tag -> commit).
- Assets: API size + sha256 digest; downloaded bytes re-hashed.
- Tests: actual output/log lines (UTF-8), gate counts.
- Screenshots: every panel read visually (vision) and described in the report.
- Report format: Russian, direct links to release/commit, table `claim | evidence`.
- "All green" without a run is a red flag.

## 3. README and GitHub About are the truth of today

- `README.md` `## Working today (vX.Y.Z)` must describe the current release; fix
  stale sentences when touching the section (known: L89 still says "ships in
  v0.35.0 - the current release").
- Attribution sections are **verbatim** and gated every release:
  - Roots: TypeBox grows out of **TypeAndRun** (galancev/typeandrun, GPL-3.0,
    Evgeniy Galantsev, 2001-2004) - the direct ancestor whose idea, command/alias
    engine and INI schema it continues.
  - Inspirations: Microsoft PowerToys Run, Flow Launcher, Wox, Raycast, Alfred /
    Quicksilver, drop-down terminals Guake / Yakuake / Drop; portable INI on ConEmu.
  - Maintainer: Dima Shevchuk (D. Shevchuk), github.com/shevchukdp; built-in
    `/about` shows the same line.
  - License: GPL-3.0 (`LICENSE`), same as TypeAndRun.
- GitHub About (repo description) stays:
  `Hotkey launcher + bash-style console for Windows - portable INI, offline-first, 24 plugins`
  - **24 plugins** = shipped DLLs in the zip; the skeleton is NOT in the zip.
- Numbers in README (plugins, languages, commands) must match reality and are
  checked by the gate.

## 4. Versioning

Follow [VERSIONING.md](VERSIONING.md): bump by contract surface, not by lines of
code. Patch = fixes only; minor = backwards-compatible features (new optional INI
keys); major = breaking contract. Tags are never reused; CI enforces tag ==
`VERSION`. Docs-only commits do not bump.

## 5. Offline-first

- Network only on an explicitly typed user command; never on load, timer, focus or
  background thread.
- Plugins must not touch the network on `Load`/`GetString`/timer.
- Tests/gates must not require network; a flaky network assert is retried with a note
  only when all other asserts are green.

## 6. Headless test laws (tests never disturb the user)

All automated runs use `TYPEBOX_HEADLESS=1` and `TB_QUIET=1`, in a scratch copy of
the app, windows parked off-screen; one GUI run at a time; foreground serial.

- Power commands, WOL magic packets, scheduled timers and registry writes **never**
  execute under headless - the host answers `would run ...` / `would send ...` /
  `would write ...` / `would delete ...` only.
- Drags never enter the OLE loop under headless - log answers `would drag: <path>`
  only; a drag must never pick/submit.
- Test probes never launch real programs (new-PID guard for `cmd` and `notepad`,
  baseline before/after); never press Enter on an executable path.
- Tests never kill or relaunch user processes; only the process the test started.
- Fresh headless box writes **no** `TypeBox.ini` (starter config is written only in
  interactive mode).
- No clipboard/SendInput/OLE `DoDragDrop` side effects under headless.
- Cleanup removes only the test's own scratch directory and its own PID.

## 7. Inviolable old-suite contracts

New features must be **no-op when their data is absent** and must not break these:

- `dd-title`: `TypeBoxDropDown|count|sel|top|row|...` (plus `|s=N` and `|g=N`
  fields; matchers must allow fields at the end, not `$`-anchor before them).
- Headless dialogs: log `[headless] dialog suppressed: <title>` - titles contain an
  **em-dash** (`TypeBox — help`); read logs with `-Encoding UTF8` in PowerShell.
- `/plugdebug`: prefix `plugdebug: N | calc ok <hits>/<avg>ms et ...` - ET fields are
  appended only; the log keeps the full 24-plugin roster (console may curate 6).
- `/checkconfig`: prefix `checkconfig: ini ...`; new info is appended to the tail
  (e.g. v0.39 ` | trusted %d (%d missing, %d broad) | hygiene on|off`).
- Old suites' version literals (`t_version`, `a1_version`, `f3_reread`) fail on newer
  exes by design (age pins); documented env failures (v0230/v0280/v0290) and
  "(no summary line)" (v0170-0220) are baseline, not regressions.
- Headless `/help` still calls `TbMessageBox` (writes the answer to the edit AND
  logs the suppressed dialog line) - five old gate asserts depend on it.

## 8. Environment scripts are part of the product

- Tests, harness, gates and release helpers live in the repository (`tests/`) and
  are committed; they are not session scratch files.
- Gates are written against downloaded release bytes and hardcode known-bug guards
  with a "why" comment (e.g. enumerate exact windows, new-PID guard).
- Logs are append-safe: assume the log may already contain lines; use unique markers
  or delete the log before a no-chatter assert.

## 9. Requirements are checked as stated

If a requirement is stated in pixels/percentages, verify with pixel math/dumps
(`dpi x rowH <= listH`, row geometry from the `ddrow` dump), not "looks fine".
Layout audit: compute the y-flow and page height (440 px) after adding controls.

## 10. Reports and language

- Reports to the user are in Russian, with direct release/commit links, and a
  `claim | evidence` table.
- UI strings: 20 languages in `src/i18n.h`; new STR ids appended before `STR_LAST`
  and verified with the i18n probe / `--check-i18n` (compiled literals must survive
  MSVC `/utf-8`).

## 11. Knowledge lives in the repository

- After every wave: update `CHANGELOG.md`, `README.md`, `docs/CONFIG.md`,
  `docs/ROADMAP-V1.md`, `TASKS.md`, `RESEARCH_PLAN.md`, and append a row to
  `docs/PLAYBOOK-AI-DEV.md` §10 (the playbook is mirrored from the Obsidian vault;
  keep both in sync while the vault is in use).
- Decisions and gotchas go into files, not chat memory. If it is not committed and
  pushed, it does not exist for the other machine/agent.

## 12. Secrets and transfer

- Never commit tokens/PATs, never put them into docs, scripts, `.git/config` or
  commit messages. Use `$env:GH_PAT` (fine-grained PAT, Contents RW) and a plain
  remote URL. Revoke any token exposed on a wiped machine or in logs.
- Machine-to-machine exchange goes through GitHub (docs on `main`; binary artifacts
  on a dedicated branch such as `handoff-artifacts-2026-12-21`), never through chat
  or shared local paths.

## 13. Archive

Every release is archived forever in
`C:\temp\opencode\TypeBox-releases\vX.Y.Z\` (zip, gate script, run log, body, PNG,
`GATES-VERIFIED.txt` with sha256 and dates). The local archive was lost in the
2026-11-29 wipe; rebuild it from the next release. GitHub Releases are canonical.
