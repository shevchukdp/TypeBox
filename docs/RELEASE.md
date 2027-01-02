# TypeBox - release cycle & gates

Canonical cycle for every TypeBox release. The order is rigid: skipping a step means
it is not a release. Derived from `PLAYBOOK-AI-DEV.md` §3-§4 and the TypeBox practice
through v0.38.0 (the v0.39 wave was lost before commit - see
`HANDOFF-2026-12-21.md`).

Related: [VERSIONING.md](VERSIONING.md) · [PROJECT_RULES.md](PROJECT_RULES.md) ·
[TASKS.md](TASKS.md) · [HANDOFF-2026-12-21.md](HANDOFF-2026-12-21.md) ·
[PLAYBOOK-AI-DEV.md](PLAYBOOK-AI-DEV.md).

---

## 0. Preconditions

- [ ] `main` is green (CI `build` success on the latest commit).
- [ ] Feature work done in a branch/worktree; wave suite green twice; full regression
      against the final exe compared with the documented baseline.
- [ ] `VERSION` bumped per `VERSIONING.md`; CI refuses a tag that differs from
      `VERSION`.
- [ ] Docs updated: `CHANGELOG.md` (new `## [X.Y.Z] - YYYY-MM-DD` section inserted
      **directly after the header**, order newest -> oldest), `README.md`
      `## Working today (vX.Y.Z)`, `docs/CONFIG.md` (all new INI keys + defaults),
      `docs/ROADMAP-V1.md` (shipped row + combined planned row).
- [ ] Screenshots: composite under `docs/screenshots/<wave>.png`; **every panel read
      visually** (vision) and described in the report before it is used.
- [ ] `tools/audit-words.ps1` passes locally (`audit-words: OK`) - no plugin word
      collisions.

## 1. Local build

CI builds the release with MSVC + CMake + Ninja (`windows-latest`, see
`.github/workflows/build.yml`): host `src/main.cpp`, shipped plugins from
`examples/plugin_*`, the skeleton smoke, `--test-settings`, the i18n render gate and
`audit-words.ps1`. Do not rely only on a local MinGW build - build as CI does when
possible.

MinGW-w64 local host build (used for local suites):

```
g++ -std=c++17 -DUNICODE -D_UNICODE -DTYPEBOX_VERSION=X.Y.Z -O2 src/main.cpp -o build\TypeBox.exe ^
  -municode -mwindows -static -luser32 -lshell32 -lshlwapi -lgdi32 -lcomctl32 -lcomdlg32 ^
  -lwinmm -lwinhttp -lbcrypt -ladvapi32 -lole32 -luuid
```

MSVC direct host build is documented in `README.md` (the `/utf-8` flag is mandatory
for the 20 language packs in `src/i18n.h`).

Tests: the QA stand lives in `tests/` (rebuild task in `TASKS.md` Phase 1). Always
run headless (`TYPEBOX_HEADLESS=1`, `TB_QUIET=1`), in a scratch copy, one GUI run at
a time, never launching real programs and never killing user processes.

## 2. Steps

1. **Code + wave suite**: implement the wave, tests green twice.
2. **Full regression**: all previous suites v0.17.0 ... vX.(Y-1).0 serially on the
   final exe; compare with baseline (age-pinned version literals
   `t_version`/`a1_version`/`f3_reread` fail on newer exes by design; documented env
   v0230/v0280/v0290; "(no summary line)" v0170-0220).
3. **Docs**: `VERSION` + `CHANGELOG.md` + `README.md` + `docs/CONFIG.md` +
   `docs/ROADMAP-V1.md` (+ `TASKS.md` / `RESEARCH_PLAN.md` if affected).
4. **Verify docs claims with tests/gates, not by eye** (counts, plugin roster,
   roots/attribution text, version strings).
5. **Commit + push to `main`**:
   - single long-line message = wave summary + list of gates/numbers;
   - push only via a transient token URL that reads `$env:GH_PAT`; never store the
     token in `.git/config`, files or commit messages;
   - `git remote set-url origin https://github.com/shevchukdp/TypeBox.git` afterwards.
6. **CI on `main`**: wait for completion (poll the Actions API by `head_sha`, not by
   sleep) -> `success`.
7. **Tag via API only**:
   `POST /repos/shevchukdp/TypeBox/git/refs` with
   `{"ref":"refs/tags/vX.Y.Z","sha":"<full 40-char main head>"}` (never `git tag` +
   push). Watch the tag workflow run: event is `push`, branch/head is the tag name,
   `head_sha` == main head -> `success`. The CI job creates the GitHub Release with
   the zip asset and a default body.
8. **Release assets**:
   - upload the composite PNG via `uploads.github.com` with `Content-Type: image/png`;
   - PATCH the release body from a UTF-8 file: image-led, **no Roots repeat**
     (About/README carry the roots), no `@`/`#` tokens that autolink (write "at 150%
     scale"); include release link facts and gate numbers;
   - re-read the release from the API and verify assets (name, size, digest).
9. **Gate on downloaded bytes**: download the release zip from GitHub, verify
   sha256/size, unpack into a pristine scratch dir, run the gate script **against
   those bytes** (carried laws + wave asserts + wave suite with
   `TYPEBOX_TEST_EXE`/`TYPEBOX_TEST_PLUGINS`). Never gate only the local build.
10. **Archive forever**: `C:\temp\opencode\TypeBox-releases\vX.Y.Z\` with `zip`,
    `gate.ps1`, run log, release body, PNG, `GATES-VERIFIED.txt` (sha256, sizes,
    dates, gate counts). The old archive was lost in the 2026-11-29 wipe; rebuild the
    layout for every new release. GitHub Releases remain the canonical copies of the
    published assets.
11. **Public API check**: tag -> commit (`head_sha`), asset size/digest, `README.md`
    on `main` shows the new version; report in Russian with direct release/commit
    links and a claim | evidence table.
12. **Playbook journal**: append a row to `docs/PLAYBOOK-AI-DEV.md` §10 (and the
    Obsidian vault copy if still used); update `TASKS.md` / `RESEARCH_PLAN.md`.

## 3. Gate flow (carried laws + wave asserts)

The gate runs on the downloaded release bytes in a fresh directory and covers:

- API digest vs downloaded zip sha256/size; zip contains host + full shipped plugin roster + docs;
- dry-run laws: power commands off (two-step `off 5` confirmation), WOL magic packet
  `would send`, scheduled timers `would run`, autostart/registry writes
  `would write/delete`; drags log `would drag:` only;
- old contracts: `dd-title` (`TypeBoxDropDown|count|sel|top|row|...`, `|s=N`,
  `|g=N`), headless dialog log `[headless] dialog suppressed: <title>` (em-dash,
  UTF-8), `/plugdebug` prefix (`plugdebug: N | calc ok <hits>/<avg>ms et ...`, log
  keeps the full shipped plugin roster), `/checkconfig` prefix (`checkconfig: ini ...`,
  append-only tail);
- wave probes/asserts for the new features, plus zero-new-PID guards for
  `cmd`/`notepad` and fresh-dir check that no `TypeBox.ini` is written under headless;
- carried feature laws: manifest + local skeleton DLL, `/reload`, ET counters,
  drop-in, drag-move `would drag`, tray, onboarding/fresh, confetti, search;
- wave suite executed against the downloaded exe (`TYPEBOX_TEST_EXE`,
  `TYPEBOX_TEST_PLUGINS` pointing at pristine plugin snapshot);
- final `GATES-VERIFIED.txt` with counts and sha256.

## 4. Release body rules

- Image-led (the wave composite screenshot first or near the top).
- No "Roots & inspiration" section repeat (About + README carry attribution).
- No `@`/`#` tokens that GitHub autolinks accidentally (e.g. "at 150% scale").
- Facts and numbers must match the gate/API evidence.
- Never publish broken: if the gate on downloaded bytes fails, do not announce; fix
  forward (a new patch version) rather than silently replacing assets.

## 5. Secrets

- GitHub token: fine-grained PAT in `$env:GH_PAT` (or credential manager). Never in
  the repository, docs, scripts, commit messages, remote URL or `.git/config`.
- Revoke any token that was ever stored on a machine being wiped or in session logs.
- `.git/config` remote stays `https://github.com/shevchukdp/TypeBox.git`.

## 6. Authenticode signing (v0.56+, v1.0 platform gate)

`build.yml` signs `build/TypeBox.exe` before Package when one complete secret set
exists; the portable zip stays canonical. No secrets = unsigned build (all gates
still pass). Signing removes the v0.35 Defender `Bearfoos.A!ml` false positive.

- **Azure Trusted Signing** (6 secrets): `AZURE_TENANT_ID`, `AZURE_CLIENT_ID`,
  `AZURE_CLIENT_SECRET`, `TS_ENDPOINT`, `TS_ACCOUNT`, `TS_PROFILE`.
- **SignPath OSS** (4 secrets): `SIGNPATH_API_TOKEN`, `SIGNPATH_ORG_ID`,
  `SIGNPATH_PROJECT`, `SIGNPATH_POLICY`.

### SignPath OSS process (per Habr 850052 walkthrough)

1. Send a short email with project description + repo link to
   **oss-support@signpath.org** (draft: `/home/shdp/content/TypeBox-signing/application-draft.md`).
2. Fill and return the Excel form they send back
   (`/home/shdp/content/TypeBox-signing/OSSRequestForm-v4-TypeBox-filled.xlsx` is
   pre-filled; only owner name/email were your responsibility — already set to
   Dmytro Shevchuk / shevchukdp@outlook.com).
3. Wait ~2 weeks for confirmation emails (org binding + registration).
4. On app.signpath.io: create project, bind GitHub repo as Trusted Build System
   (origin verification), configure **Artifact Configuration** for signing nested
   PE files, set **Signing Policy**.
5. Generate the CI API token on **Users and Groups → CI builds user** (NOT your
   interactive user — otherwise: *"Trusted build system cannot be used in
   conjunction with an interactive user"*). Add the 4 secrets via
   `python3 tools/setup-signing.py signpath`.
6. **Test certificate**: works immediately but is self-signed (not trusted by
   Windows) — use it to verify the CI pipeline.
7. **Release certificate**: initially `CSR PENDING`; write to support after test
   works, they activate it (~1 week). Release signing requires **manual approval**:
   the CI build pauses at `WaitingForApproval` — someone must click **Approve** in
   the SignPath dashboard (Signing Requests page) before it completes.
8. Push a tag; verify the tag build log shows `Authenticode provider: signpath`
   and `signtool verify /pa /v` success; on the downloaded exe run
   `powershell -File tools\verify-signing.ps1 -Exe <extracted>\TypeBox.exe`.

Setup (values stay in environment variables only, never in argv/chat/logs; requires
`pynacl` and `GH_PAT` or `~/.git-credentials`):

```bash
python3 tools/setup-signing.py --check      # names only, no values
AZURE_TENANT_ID=... AZURE_CLIENT_ID=... ... python3 tools/setup-signing.py azure
# or: SIGNPATH_API_TOKEN=... ... python3 tools/setup-signing.py signpath
```

Then push a tag and verify the tag build log shows `Authenticode provider: <azure|signpath>` and
`signtool verify /pa /v` success; on the downloaded exe run
`powershell -File tools\verify-signing.ps1 -Exe <extracted>\TypeBox.exe`.
