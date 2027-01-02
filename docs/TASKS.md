# TypeBox - tasks & backlog (handoff 2026-12-21)

Status: `[x]` done · `[~]` in progress · `[ ]` todo · `[!]` blocked.

Master plan: [ROADMAP-V1.md](ROADMAP-V1.md) · Recovery spec: [HANDOFF-2026-12-21.md](HANDOFF-2026-12-21.md) ·
Rules: [PROJECT_RULES.md](PROJECT_RULES.md) · Release cycle: [RELEASE.md](RELEASE.md) ·
Research log: [RESEARCH_PLAN.md](RESEARCH_PLAN.md) · Playbook: [PLAYBOOK-AI-DEV.md](PLAYBOOK-AI-DEV.md).

Current state (2026-12-21): **latest shipped release = v0.38.0** (`3b73c4b`, 44 releases,
CI green). v0.39.0 "trust" was implemented locally and its 35-assert suite was green
(35/35 x2) on 2026-11-21, but it was never committed or released; the local source,
tests and docs were lost in the 2026-11-29 workspace wipe. The compiled v0.39.0 binary
survived and is verified; it is stored as an oracle on branch
`handoff-artifacts-2026-12-21`.

---

## Phase 0 - bootstrap the new machine (do first)

- [ ] Clone `https://github.com/shevchukdp/TypeBox.git`, read `docs/HANDOFF-2026-12-21.md`,
      this file, `docs/PROJECT_RULES.md`, `docs/RELEASE.md`, `docs/RESEARCH_PLAN.md`,
      `docs/PLAYBOOK-AI-DEV.md`, `docs/VERSIONING.md`, `docs/ROADMAP-V1.md`.
- [ ] Install the toolchain: Git + CMake + Ninja + MSVC (the CI path,
      `windows-latest`) and/or MinGW-w64 (local path used for v0.39; commands in
      `docs/RELEASE.md`).
- [ ] Create a **new** fine-grained GitHub PAT (repository `shevchukdp/TypeBox`,
      Contents: Read and write; Metadata: Read). Store it in the environment variable
      `GH_PAT` (or a credential manager). Never write it into a file, script, commit
      or `.git/config`. **Revoke the old PAT** (it was exposed in old-machine temp
      scripts and the session DB).
- [ ] Set `git remote set-url origin https://github.com/shevchukdp/TypeBox.git`
      (no token in the URL); push with a transient token URL that reads `$env:GH_PAT`.
- [ ] Download the oracle artifacts from branch `handoff-artifacts-2026-12-21`
      (`TypeBox-0.39.0-oracle.exe`, `tbtest.exe`, helpers; see `MANIFEST.md` on that
      branch) and verify their sha256.
- [ ] Build v0.38.0 from `main` and run a headless smoke in a fresh scratch dir
      (`TYPEBOX_HEADLESS=1`, `TB_QUIET=1`): log line `TypeBox 0.38.0 started`, no
      `TypeBox.ini` created.

## Phase 1 - QA stand into the repository (`tests/`)

The old harness and all suites lived in `C:\temp\opencode` and were never tracked in
git; they are gone. Rebuild them **inside the repo** so the next machine transfer
cannot lose them. Contracts and probe list: `docs/HANDOFF-2026-12-21.md` §3.

- [x] `tests/harness/tbtest.c` + build note (build note in `tests/README.md` +
      file header): probes 31-35 (v0.28-37), 36
      `obstate`/`obconfetti`, 37 open settings, 39 `followlog`, 40 `dwmtint`,
      41 `trustlamp`, 42 `dangercheck`; COPYDATA dwData 38 `setsearch`, 39 `hygiene`,
      41 `trustedit`; commands `okclick`, `settextid`, `dragmove`, `ddrows`,
      `setsearch`, `mainkey`, `setmainhex`, `hotkey`, `visible`, `maintext`,
      `dropfiles`, `dd`, `hygiene`, `hygienerlo`, `trustedit`, `trustlamp`,
      `dangercheck` (+ support: `setfg`, `settings`, `ctx`, `ddmove`, `dragrow`,
      `dragself`, `dragmove`, `clickrow`, `setmain`, `mainhome`, `mainkey`,
      `killlast`, `dpichg`, `fontinfo`, `rect`). Restored from the surviving
      `tbtest.exe` reference string-for-string; MinGW build clean (`-Wall -Wextra`).
- [x] `tests/lib/common.ps1`: headless launch (fresh dir, `TYPEBOX_HEADLESS=1`,
      `TB_QUIET=1`), UTF-8 log reading, assert helpers, zero-new-PID guard for
      `cmd`/`notepad`, cleanup that only touches the test's own scratch dir and
      its own PID.
- [~] `tests/suites/test-v0390.ps1` - the 35-assert wave suite (assert list in
      `HANDOFF-2026-12-21.md` §2.5) - WRITTEN, needs two green runs on a
      Windows box (no Windows runtime on the recovery machine).
- [x] `tests/gate/gate-v0390.ps1` - gate on the **downloaded release zip bytes**
      (token only from `$env:GH_PAT`; never embedded), including carried laws and
      the wave suite against the downloaded exe - WRITTEN, runs at release time.
- [x] `tests/regress/regress.ps1` - regression runner for past suites
      (v0.17.0-v0.38.0). The old suites are lost; the script re-runs the
      INVARIABLE CONTRACTS they protected and prints the documented baseline of
      the lost suites as INFO (age-pin `t_version`/`a1_version`/
      `f3_reread` fail on newer exes by design; env v0230/v0280/v0290; "(no summary
      line)" v0170-0220) - it does not pretend to re-run lost literals.
- [x] `tests/README.md` - inviolable contracts: dd-title, `[headless] dialog
      suppressed:` (em-dash, UTF-8), `/plugdebug` prefix + full roster in log,
      `/checkconfig` prefix + append-only tail, headless laws (`would run/send/
      write ...`, `would drag:`), no real program launch, no killing user
      processes, no disturbance of the user.
- [x] Optional: a manual `workflow_dispatch` CI job for the harness smoke; keep the
      existing `build` workflow untouched unless needed. DONE 2026-12-22 as
      `.github/workflows/qa-v0390.yml` (wave-specific: MSVC build + roster stage +
      tbtest via cl + suite x2 + regression, headless, evidence artifact; fires on
      push to the recovery branch and on workflow_dispatch; build.yml untouched;
      dormant on main by design).

Acceptance: suites run headless, disturb nothing, launch no real programs, leave
`git status` clean; all scripts are committed and documented.

## Phase 2 - v0.39.0 "trust" redo (recovered 2026-12-22)

- [x] Implement in `src/main.cpp` + `src/i18n.h` per `HANDOFF-2026-12-21.md` §2:
      - [x] filename hygiene: `HasBidiOverride`, `NameRisk` (`bidi` / `doubleext`),
            `ConfirmHygiene` (headless IDNO + `security: blocked hygiene <risk>: <path>`),
            RunLine hook (skip dir / `[Security] Hygiene=0` / trusted), TimersScan skip
            `(hidden file type - run it yourself)`;
      - [x] trusted folders: `[Security] Trusted=` -> `g_trustedRoots` via `RootsOf`,
            `IsTrustedPath` (GetFullPathNameW + backslash boundary), `Anchor.trusted`,
            lamp 0 green, Settings `PG_EXEC` checkbox `Hygiene` + `g_edTrust` edit,
            `WriteDraftIni` + `security: trusted list saved (N roots)`;
      - [x] danger list refresh (`bcdedit`, `netsh`, `regini`, `reg import`,
            `msiexec /x|/uninstall|/uninstallpackage`, `wevtutil cl|el`, token-first,
            `echo bcdedit` benign) and `/checkconfig` tail
            ` | trusted %d (%d missing, %d broad) | hygiene on|off` + log lines;
      - [x] i18n `STR_SE_HYGIENE`, `STR_SE_TRUSTED` (columns 88/89 of 90), `/help`
            `Trust (v0.39):` line, probes (COPYDATA 39/41, WM_APP+41/+42).
- [x] Cross-check every probe/log line against the oracle binary
      (`TypeBox-0.39.0-oracle.exe`); it is the behavioural reference.
- [x] Rebuild `tbtest` with v0.39 probes; run `test-v0390.ps1` twice -> 35/35.
      Harness rebuilt from the surviving binary; Windows CI `qa-v0390` run 51381362075
      green: suite-run1.log 35/35, suite-run2.log 35/35.
- [x] Full regression v0.17-v0.38 on the final exe; compare with the documented
      baseline - `tests/regress/regress.ps1` ran on Windows CI `qa-v0390` run
      51381362075: regress.log 10/10 asserts passed.
- [x] Docs: `CHANGELOG.md` `## [0.39.0] - <date>` inserted directly after the header
      (order 0.39 -> 0.38 -> 0.37 -> 0.36); `README.md` "Working today (v0.39.0)" +
      Trust section + gallery row for `docs/screenshots/trust.png`; `docs/CONFIG.md`
      `[Security]` rows `Hygiene`, `Trusted` + paragraph; `docs/ROADMAP-V1.md` v0.39
      shipped row.
- [x] Composite `docs/screenshots/trust.png` (6 panels: lying name typed, anatomy
      block log, trusted green lamp, Settings Execution, `/checkconfig` segment, probe
      verdicts); captured by `tests/shot-trust.ps1` via PrintWindow in Windows CI run
      51344089715 (raw captures flag=0: 960x150 + 640x540), all panels visually read;
      committed 4660x1184 PNG sha256 9cdbdfad...ffedf9d.
- [x] Bump `VERSION` to `0.39.0` (done); full release cycle run 2026-12-23:
      PR #1 merge commit 729103e2bb34769212aa542a497f5d08e0c3cd9e, tag v0.39.0,
      release id 494934742, main build 51388746437 success, tag build 51389562843
      success, gate on downloaded bytes run 51425462325 success (`gate-v0390 : 12/12`,
      `test-v0390 : 35/35`, `audit-words: OK`), zip 2023714 B sha256
      c5494a941846afef0a714e547a84dbfe88f065e0c0b3b2287eeb2ef62eadcaac, archive at
      `/home/shdp/content/TypeBox-releases/v0.39.0/` with GATES-VERIFIED.txt, playbook
      row and RU report.
- [x] Update this file, `RESEARCH_PLAN.md`, `ROADMAP-V1.md`.

## Phase 3 - plugin ladder v0.40.0-v0.44.0 (agreed order)

Roadmap rows in `ROADMAP-V1.md` §4/§6; one new command word per wave.

- [x] **v0.40.0 `cron`** - cron 5/6-field expressions -> human words ("Mondays 03:00")
      + next 1-10 local runs; names/ranges/lists/steps validation; ET rows; manifest
      word `cron`; 20-plugin roster; CMake-integrated audit-words + wave_qa (suite
      20/20 x2, regression 10/10), composite cron.png; tag v0.40.0 (commit
      576ff99), release id 497838752, tag build 51865825451 success, gate on
      downloaded bytes 51867647270 success (gate-v0400 16/16 + wave suite 20/20,
      zip 2049422 B sha256 00dba128..., archive at
      /home/shdp/content/TypeBox-releases/v0.40.0/).
- [x] **v0.41.0 `httpcode`** - 4xx/5xx explainer by code or words (offline table);
      ET rows; manifest word `httpcode`; 21-plugin roster; CI build run 51873214314
      success (suite 18/18 x2, regression 10/10), composite httpcode.png read;
      tag v0.41.0 (commit e03c072), release id 497905027, tag build 51875737938
      success, gate on downloaded bytes 51876675375 success (gate-v0410 16/16 +
      wave suite 18/18, zip 2108220 B sha256 d3dcb266..., archive at
      /home/shdp/content/TypeBox-releases/v0.41.0/).
- [x] **v0.42.0 `cleantemp`** - temp inventory sizes + wipe behind danger-gate +
      headless dry-run; ET rows; manifest word `cleantemp`; 22-plugin roster; CI build
      run 51882826331 success (suite 20/20 x2, regression 10/10), composite
      cleantemp.png read; tag v0.42.0 (commit b6abf16), release id 497966052, tag
      build 51885004637 success, gate on downloaded bytes 51885850220 success
      (gate-v0420 16/16 + wave suite 20/20, zip 2185110 B sha256 52f54533..., archive
      at /home/shdp/content/TypeBox-releases/v0.42.0/).
- [x] **v0.43.0 `du`** - directory top-N sizes, honest progress; ET rows; manifest
      word `du`; 23-plugin roster; CI build run 51889479239 success (suite 21/21 x2,
      regression 10/10), composite du.png read; tag v0.43.0 (commit 0bc7231), release
      id 497999169, tag build 51890370817 success, gate on downloaded bytes 51890740578
      success (gate-v0430 16/16 + wave suite 21/21, zip 2261684 B sha256 97542d67..., archive
      at /home/shdp/content/TypeBox-releases/v0.43.0/).
- [x] **v0.44.0 `port`** - TCP/UDP owning PID via iphlpapi tables + `port kill N`
      two-strike danger-gate + headless dry-run; ET rows; manifest word `port`;
      24-plugin roster; CI build run 51893741610 success (suite 30/30 x2, regression
      10/10), composite port.png read; tag v0.44.0 (commit 660f884), release id
      498034924, tag build 51895960559 success, gate on downloaded bytes 51896559021
      success (gate-v0440 16/16 + wave suite 30/30, zip 2339096 B sha256 87d890f8..., archive
      at /home/shdp/content/TypeBox-releases/v0.44.0/).
- [x] **v0.45.0 `aliases-browse`** - Settings > Aliases `Browse...` button: native
      GetOpenFileNameW chooser fills the Action edit (quoted paths), headless suppression
      + TYPEBOX_BROWSE_PATH probe, no new word; 24-plugin roster unchanged; wave suite
      test-v0450 delegates to test-aliases-browse (25 asserts x2); gate-v0450 + composite
      shot-aliases-browse. CI build run 52023104763 success (suite 25/25 x2, regression
      10/10), composite aliases-browse.png 146590 B visually read (local spark02 vision:
      PASS); tag v0.45.0 (commit 990812e), release id 498999087, tag build 52029035595
      success; zip asset re-uploaded with the five sidecars (2343598 B sha256 1ca795d9...,
      56 zip entries; first gate run 52029411220 failed 18/20 on missing sidecars - v0.44.0
      precedent); gate on downloaded bytes 52030068307 success (gate-v0450 20/20 + wave
      suite 25/25, audit-words OK, artifact 17943554945, archive at
      /home/shdp/content/TypeBox-releases/v0.45.0/). build.yml Package step permanent fix
      (ship sidecar manifests) committed with this line.
- [x] **v0.46.0 `lang-console`** - everyone wave step 1 (RI3 #222): `[Language]
      Console=<code>` console-page language slot: i18n `g_consoleLang` + `Lc()`
      resolver + `ConsoleLangFromCode` (exact kLangs, no auto-detect) +
      `ApplyConsoleLang()` at boot and Settings apply; 83 console-surface call
      sites L(->Lc( (RunInternal/RunUtilityCommands/PaintStatusBar/Submit/
      DdUpdate/ShowConsoleMenu/EditProc cue); Settings/tray/updater keep L(;
      TypeBox.ini [Language] section (key commented = off); unknown code
      inherits global + one log line per apply. Host commit 9f4ab87 (review
      nim-code: SAFE, 80/80 converted lines). Shipped 2026-12-27: CI wave
      green (test-v0460 19/19 x2, regression 10/10, composite lang-console.png
      150183 B after CaretAt fix 670d9a4), tag v0.46.0 = eb860d4 via API
      (main CI 52108377739, tag build 52108446893), release id 499529626
      (image-led RU body), downloaded-bytes gate 52120724274 success
      (gate-v0460 22/22 + wave 19/19, audit-words OK, artifact 17980990535;
      L12 fix d899281 - probe box after main box stops, GLOBAL
      TypeBox_SingleInstance mutex), zip auto-carried 5 sidecars
      (2407928 B sha256 260e5284..., 56 entries, 24 DLLs), archive
      /home/shdp/content/TypeBox-releases/v0.46.0/, playbook journal row,
      RU report.
- [x] **v0.47.0 `font-cascade`** - everyone wave step 2 (RI3 #217): `[Font]
      Cascade=<faces>` per-codepoint fallback faces on the painted surfaces.
      `SplitCascade()` (`;`/`,`-split, trim, CI-dedupe, cap 8) + `LoadSettings`
      parse/log (roster line + per missing face `not installed - GDI will
      substitute`, forward-declared `FontFamilies()`); `CascadeFaceInfo` pool
      (name + HFONT + sorted UCS-4 ranges from `GetFontUnicodeRanges` + tmHeight)
      - dd pool rebuilt in `DdEnsureFont`, freed at dd `WM_DESTROY`; preview pool
      rebuilt in `UpdateFontPreview`; private ABI shim resolves the Vista+
      `GetFontUnicodeRanges` export by name (MinGW headers carry the pre-Vista
      `WCRANGE` shape); `PaintDropDown` switches font per codepoint run only when
      the pool is non-empty (empty = exact old loop), row height = max(primary,
      cascade) tmHeight; Font studio preview becomes `SS_OWNERDRAW` sample
      `Привет 世界 🙂 AaBb0123` (WM_DRAWITEM branch in SettingsProc); console
      edit stays a standard control (GDI font linking) - documented honestly in
      CONFIG.md; TypeBox.ini commented example; VERSION 0.46.0 -> 0.47.0.
      Cross-compile clean (x86_64-w64-mingw32-g++, full link with -lwinmm).
      Released 2026-12-28: CI wave 52192607751 success (test-v0470 26/26 x2,
      carried regression 10/10 + aliases-browse 25/25 x2, composite
      font-cascade.png vision-read PASS - CJK real glyphs, not tofu); tag
      v0.47.0 -> f1a0f34 via API; tag build 52195784563 success; release id
      500172638 (image-led RU body, filled template, no unfilled placeholders);
      downloaded-bytes gate run 52196741657 success: gate-v0470 24/24 + wave
      suite 26/26 + audit-words OK (50 words); zip 2418515 B sha256
      787128ece... 56 entries (24 DLLs + 5 sidecars); archive
      /home/shdp/content/TypeBox-releases/v0.47.0/ with GATES-VERIFIED.txt;
      playbook journal row; RU report. Crash debug cycle: first CI runs died
      on the first dd open with Cascade ON - root cause: the
      GetFontUnicodeRanges export returns a SIZE in bytes, not a pointer (the
      shim dereferenced 0x2E8); fix f9cb9e6 = two-call pattern + defensive
      cRanges check. Shot capture fix 3fc1af4: dense 3x5px sampling grid (the
      960x41 dd under-sampled at 9x13: colors=7 vs >= 8) + WM_PRINTCLIENT as
      method 1 (cross-process HDC rejected -> PrintWindow flag=0 fallback won,
      colors=16).
      Remaining from the v0.40 "everyone" list: UIA provider
      prototype (ROADMAP #76/RI2 #184, L).
- [ ] Original v0.40 "everyone" items (UIA provider) move to a later wave after
      the plugin ladder (per-page language is v0.46.0, font cascade v0.47.0).
- [ ] Same cycle every wave: suite, regression, docs, composite shot (vision-read),
      release, gate on downloaded bytes, archive, playbook journal row, RU report.

## Phase 4 - v1.0.0 "platform"

Roadmap row in `ROADMAP-V1.md` (v1.0.0).

- [ ] ABI-freeze declaration + VERSIONING policy (ABI v1 guaranteed until 2.0).
- [~] Authenticode code signing - SignPath OSS or Azure Trusted Signing (the v0.35
      Defender `Bearfoos.A!ml` false positive is the business case; CI signs the
      artifact, zip stays canonical). **Apply early - approval takes time.**
      v0.56: signing steps wired into `.github/workflows/build.yml` (secrets-gated
      Azure Trusted Signing v2.0.0 / SignPath OSS v3 + `signtool verify /pa /v`);
      pending user-side approval + repository secrets (`AZURE_TENANT_ID`,
      `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `TS_ENDPOINT`, `TS_ACCOUNT`,
      `TS_PROFILE` OR `SIGNPATH_API_TOKEN`, `SIGNPATH_ORG_ID`, `SIGNPATH_PROJECT`,
      `SIGNPATH_POLICY`).
- [ ] Installer story: portable zip canonical + `winget` manifest PR + optional
      `install.ps1`.
- [ ] Docs site pass; E2E matrix (clean Win10/11, 96/150/200 % DPI, Win8.1 degrade
      check); `/update` weekly-consent check; `/perf` report card green on the 4b
      budgets; branding/release-notes polish; README comparison table gains CmdPal +
      Raycast columns.

## Known debt / small fixes (fold into the next docs wave)

- [x] `README.md` L89 stale v0.35 sentence fixed by v0.39 docs: `Working today
      (v0.39.0)` points to the v0.39.0 release; README Docs index now links
      ROADMAP-V1, RELEASE, VERSIONING, tests/README, TASKS, PROJECT_RULES,
      RESEARCH_PLAN, PLAYBOOK-AI-DEV, AGENTS and HANDOFF (PR #2 merge 88cb2506,
      main build run 51432221241 success).
- [x] `docs/ROADMAP-V1.md` §1 inventory refreshed after v0.39: 31 slash commands
      (`kInternalCmds` verified), ~9.1k LOC (`wc -l src/main.cpp` = 9100), verified
      absent list; §8 Suites points at tests/ layout (PR #2 merge 88cb2506).
- [~] Local release archive `C:\temp\opencode\TypeBox-releases` was gutted (exe-only);
      old assets remain on GitHub Releases. v0.39 archive layout rebuilt at
      `/home/shdp/content/TypeBox-releases/v0.39.0/` (zip, gate.ps1, logs, body, PNG,
      GATES-VERIFIED.txt); old Windows archive cleanup remains owner-side.
- [x] Old machine dev-file cleanup (2026-12-21): removed 56 items / 485.7 MB
      (`typebox`, `typebox-handoff`, `TypeBox-releases`, `mingw`, `typeandrun`,
      `rep*`/`i18ntest20`, 29 helper exes, empty dev dirs,
      `C:\utils\system\typebox`, `C:\temp\TypeBox-update`); no TypeBox processes,
      no `Run\TypeBox` value, no TypeBox files left in `C:\temp` / `C:\utils`.
- [ ] Old machine cleanup - remaining owner-side items (old OpenCode DB/logs with
      the old PAT, PAT rotation): see section below.

## Old machine cleanup - remaining (assigned 2026-12-22)

The TypeBox development files are gone from the old machine (see the done item
above; other projects in `C:\temp\opencode` were left untouched). What remains
cannot be done from inside a live OpenCode session and is the owner's task:

- [ ] Close OpenCode on the old machine, then delete the old session store that
      still holds the old PAT and transcripts:
      `C:\Users\shevc\.local\share\opencode\opencode.db*`,
      `opencode-.db*`, `log\`, `shell\`, `snapshot\`, `tool-output\`
      (verify nothing else needs those sessions first).
- [ ] Revoke the old GitHub PAT and issue a fresh fine-grained PAT for the new
      machine (`shevchukdp/TypeBox`, Contents: Read and write; Metadata: Read);
      keep it in `$env:GH_PAT` only - never in the repo, files or `.git/config`.
- [ ] After that verify once more on the old machine: `Get-Process TypeBox` empty,
      `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run` has no `TypeBox`,
      `C:\temp` / `C:\utils` have no TypeBox entries.
- [ ] Do not delete as part of this task: other projects in `C:\temp\opencode`
      (gcal, Tempora, ...) and the owner's Obsidian vault
      (`PLAYBOOK-AI-DEV.md` is mirrored in `docs/PLAYBOOK-AI-DEV.md`).

## Blocked / notes

- `[!]` Exact v0.39 source diff, `test-v0390.ps1`, `gate-v0390.ps1`, `shot-v0390.ps1`,
  docs drafts: **unrecoverable** (old `opencode.db` has no session parts for the
  2026-11-21 dev sessions; verified 2026-12-21). Re-implement from the spec.
- `[x]` v0.39.0 release shipped 2026-12-23: code + docs + QA stand done, suite
  35/35 twice + regression 10/10 in Windows CI, composite trust.png real captures,
  tag v0.39.0, release gate on downloaded bytes 12/12 + wave 35/35, archive and
  GATES-VERIFIED.txt in place.
- `[x]` v0.40.0 release shipped 2026-12-26 (cron); `[x]` v0.41.0 release shipped 2026-12-26
  (httpcode); `[x]` v0.42.0 release shipped 2026-12-26 (cleantemp); `[x]` v0.43.0 release shipped
  2026-12-26 (du); `[x]` v0.44.0 release shipped 2026-12-26 (port): all five waves passed
  downloaded-bytes gates (16/16 + waves 20/20, 18/18, 20/20, 21/21, 30/30), archives and
  GATES-VERIFIED.txt in place; Phase 4 remains planned.

## Phase 5 - v0.48.0 UIA provider (phantom removal)

UIA provider для painted drop-down (ROADMAP #76 / RI2 #184) — последний пункт «everyone» v0.40 (см. Phase 3, стр. 237–240).

- [x] phantom removal — done: причина найдена и устранена (Fix 8 сделала первую строку entry point — ListItem вместо List корня — и runtime-id префикс-коллизия `{TB,2}` vs `{TB,2,1000+idx}`; фикс: возврат корня как entry point + uniform 3-элементные runtime-id; `UiaHostProviderFromHwnd` в `get_HostRawElementProvider` корня; см. `docs/RESEARCH_PLAN.md` §3.1 и §6).
- [x] commit fix (CT conditional + remove Fix 8 entry-point hack).
- [x] CI green x2 + regression + aliases-browse + shot.
- [x] tag v0.48.0.
- [x] RU release body.
- [x] archive (`/home/shdp/content/TypeBox-releases/v0.48.0/` + `GATES-VERIFIED.txt`).
- [x] report.

Приёмка перед релизом: `docs/ACCESSIBILITY.md` актуальна; `tests/suites/test-v0480.ps1` (30 asserts) зелёный x2; `tests/harness/tbtest.c` (UIA-клиент) читает position / selection / invoke без регрессии `dd-title` geometry.

## Phase 6 - v0.49.0 shot plugin

- [x] shot plugin implemented (shot.c + shot.tbplugin.json)
- [x] CI green x2 + regression + aliases-browse + shot
- [x] tag v0.49.0
- [x] RU release body
- [x] archive + GATES-VERIFIED.txt
- [x] report

## Phase 7 - v0.50.0 color plugin

- [x] color plugin implemented (color.c + color.tbplugin.json)
- [x] suite test-v0500 green x2
- [x] gate-v0500 green
- [x] composite shot-color
- [x] tag v0.50.0
- [x] RU release body
- [x] archive + GATES-VERIFIED.txt
- [x] report

## Phase 8 - v0.50.1 headless law (host-hardening wave)

- [x] 10 RunLine fallback gates in src/main.cpp (alias/sysalias/websearch/snippet/url/email/file/path/script/stayawake) + MinGW -fsyntax-only clean
- [x] suite test-v0501 (28 asserts, p0-p6 incl. stayawake probe)
- [x] gate-v0501 (28 asserts, HL1-HL11) + shot-headless (composite contract) — verified ASCII/balance, carried laws identical to green gate-v0500
- [x] ci-wave v0501 config + VERSION 0.50.1 + RU docs
- [x] CI green x2 (push 53067979062 + tag 53071143445; two test-script-only fix cycles 53051749128/53059931694, product green throughout)
- [x] tag v0.50.1 on 2d0812d + RU release body (release id 506024949, patched)
- [x] release-gate on downloaded bytes (run 53073010683: gate-v0501 28/28, wave suite on bytes 28/28, digest MATCH 04980abb...)
- [x] archive + GATES-VERIFIED.txt (`/home/shdp/content/TypeBox-releases/v0.50.1/`: zip 2600273 B, 61 entries, 26 DLLs)
- [x] report

## Phase 9 - v0.51.0 perf report card (wave toward v1.0.0 "/perf green on §4b")

- [x] perf core in src/main.cpp: QPC timers, ET sample pool in PluginEtRows, PerfCollect/PerfFormat (6 gates), cache-defeating ET cycles, memory-DC dropdown paint measurement, `--perf` self-test (stdout + exit 0/1), `/perf` internal command, psapi link — MinGW -fsyntax-only clean (5f8b26d)
- [x] ci-wave v0510 config (Word='perf', Shot='perf') + VERSION 0.51.0 + RU docs
- [x] suite test-v0510 (30 asserts: --perf stdout parse + thresholds, /perf line, headless-law guards)
- [x] gate-v0510 (37 asserts, carried laws byte-identical to gate-v0501, P1-P6 perf laws, wave suite on bytes, baseline.perf informational) + shot-perf composite (126444 B)
- [x] CI green x2 (push 53093263183 + tag 53094881926; wave scripts green on the FIRST attempt — zero fix cycles; canary 53086299361 kept v0501 suite green on the modified main.cpp)
- [x] tag v0.51.0 on c729cc2 + RU release body (release id 506163487, patched)
- [x] release-gate on downloaded bytes (run 53095970611: gate-v0510 37/37, wave suite on bytes 30/30, digest MATCH e9201e45...)
- [x] archive + GATES-VERIFIED.txt (`/home/shdp/content/TypeBox-releases/v0.51.0/`: zip 2611058 B, 61 entries, 26 DLLs)
- [x] report + RESEARCH_PLAN row
- [x] baseline.perf seed (gate-v0510 always prints card values; seeded from gate run 53099482971: plugins_load=13, ws_warm=17 MB of the 40 MB §4b budget, growth=0, et_p50/p95=0, dropdown_redraw=0 — informational trend tracking)

## Phase 10 - v0.52.0 hotkeys cheat sheet (S-size parking-lot wave, Wox hotkey-overview parity)

- [x] product: `hotkeys` utility word in RunUtilityCommands (the pos/stayawake pattern) — cheat-sheet line from LIVE state (HotkeyText + g_hkModeText set in ApplyHotkey: RegisterHotKey / low-level hook / headless-not-registered / disabled), pure read, headless-safe by construction; audit-words roster += hotkeys (9 bare host words) — MinGW -fsyntax-only clean (ea1e7d9)
- [x] ci-wave v0520 config (Word='hotkeys', Shot='hotkeys') + VERSION 0.52.0 + RU docs (CHANGELOG Highlights-first, ROADMAP row)
- [x] suite test-v0520 (18 asserts: hotkeys line content from live state, extra-words ignored, headless-law guards, carried alias-suppression probe)
- [x] gate-v0520 (21 asserts, carried laws byte-identical to gate-v0510, H1-H3 hotkeys laws, wave suite on bytes) + shot-hotkeys composite (116801 B)
- [x] CI green x2 (push 53108875491 + tag 53109466358; wave scripts green on the FIRST attempt — second consecutive zero-cycle wave)
- [x] tag v0.52.0 on 17e07b1 + RU release body (release id 506251134, patched)
- [x] release-gate on downloaded bytes (run 53109847453: gate-v0520 21/21, wave suite on bytes 18/18, digest MATCH 6382d6e2...)
- [x] archive + GATES-VERIFIED.txt (`/home/shdp/content/TypeBox-releases/v0.52.0/`: zip 2613853 B, 61 entries, 26 DLLs)
- [x] report + RESEARCH_PLAN row

## Phase 11 - v0.53.0 keep-open (S-size parking-lot wave: Ctrl+Enter chord)

- [x] product: Ctrl+Enter keep-open mode — `g_keepOpenNext` one-shot (g_elevateNext pattern), consumed at the TOP of Submit (no early-exit leak), DdPick clears it on early returns, Submit tail skips HideBox + logs 'Ctrl+Enter: keep-open mode (console stays visible)'; lParam MK_CONTROL is the headless authority (the Shift+Enter trap); /help + hotkeys cheat sheet discover the chord — MinGW -fsyntax-only clean (af9f5a6)
- [x] ci-wave v0530 config (Word='keepopen', Shot='keepopen') + VERSION 0.53.0 + RU docs (CHANGELOG Highlights-first, ROADMAP row)
- [x] suite test-v0530 (15 asserts: plain-Enter hide path, keep-open log + visible=1, plugin-answer no-log, headless-law guards)
- [x] gate-v0530 (20 asserts, carried laws byte-identical to gate-v0520, K1-K3 keep-open laws, wave suite on bytes) + shot-keepopen composite (88853 B)
- [x] CI green x2 (push 53116805725 + tag 53119229719; wave scripts green on the FIRST attempt — THIRD consecutive zero-cycle wave)
- [x] tag v0.53.0 on 4c911fe + RU release body (release id 506315259, patched)
- [x] release-gate on downloaded bytes (run 53120689702: gate-v0530 20/20, wave suite on bytes 15/15, digest MATCH 65c7f657...)
- [x] archive + GATES-VERIFIED.txt (`/home/shdp/content/TypeBox-releases/v0.53.0/`: zip 2616223 B, 61 entries, 26 DLLs)
- [x] report + RESEARCH_PLAN row

## Phase 12 - v0.54.0 UX batch (user-reported buttons-bug + menu/Tab/distribution wave)

- [x] product: context-menu alias-from-line (IDCT_ALIAS_FROM_LINE, kCtxItems [16]->[17], 20 langs x 17 cols verified) + TrackPathUse frequent-path suggestion (HARD headless no-op: suppression returns EXC_NONE before TrackPathUse + `if (g_headless) return` second layer) + settings-dialog work-area clamp (buttons-bug: stale [Coordinates] SettingsX/Y no longer pushes OK/Apply/Cancel off-screen) + Tab nav (WS_EX_CONTROLPARENT + WS_TABSTOP + IsDialogMessageW) + distribution hygiene (no shipped INI — MaybeWriteStarterIni on first GUI run; docs user-docs allowlist) — MinGW -fsyntax-only clean (b1f333d)
- [x] ci-wave v0540 config (Word='uxbatch', Shot='uxbatch') + VERSION 0.54.0 + RU docs (CHANGELOG Highlights-first)
- [x] suite test-v0540 (8 asserts: TrackPathUse headless no-op law 5x path -> 0 'alias suggestion' + would-run + carried guards)
- [x] gate-v0540 (29 asserts: version pin, roster 26, carried laws L1/L11/L2/L3/L4/L5, D1 no-shipped-INI / D2 docs-allowlist 10x / D3 root-docs, zero-launch guards, wave suite on bytes) + shot-uxbatch composite (113165 B)
- [x] CI green x2 (push 53150876083 + tag 53153808877; wave scripts green on the FIRST attempt — FOURTH consecutive zero-cycle wave; suite/gate/shot by 3 parallel subagents, one review pass: Assert-Log -> Assert-LogWait poll fix)
- [x] tag v0.54.0 on 1cdf267 + RU release body (release id 506572062, patched; CI shot commit 72f5670 landed after tag — docs-only, zip unaffected)
- [x] release-gate on downloaded bytes (run 53154606887: dispatch 0.54.0 -> gate-v0540, gate-v0540 29/29, wave suite on bytes 8/8, digest MATCH 2357e86e...)
- [x] archive + GATES-VERIFIED.txt (`/home/shdp/content/TypeBox-releases/v0.54.0/`: zip 2436722 B, 43 files, 26 DLLs)
- [ ] user verification: buttons-bug clamp fix on the user's PC (screenshot evidence not available on this text-only server)
- [ ] follow-ups (logged, need user go-ahead): TypeAndRun-inspired menu re-grouping, Explorer-verb/`--add=`, QuickSearch, dead-alias check; 'search add'/'snippet add' INI writes not gated under headless; gate-v0490 latent false-positive class; TrackPathUse suggestion message hardcoded Ukrainian (i18n key)

## Phase 13 - v0.55.0 jumpto + quicksearch + --add= (go-ahead wave)

- [x] product: `jumpto` host word (RunJumpTo + TryFillFileDialogPath, #32770/Edit/WM_SETTEXT via SendMessageTimeout, headless dry-run only), `/quicksearch` read-only multi-source console answer + tray toggle (`[Type] QuickSearch`), `--add=<target>` Explorer-verb/second-instance alias writer (headless dry-run), dead-alias audit header, console menu wiring (IDCT_QUICKSEARCH/IDCT_JUMPTO, dispatch guard fix) + i18n STR_TRAY_QUICKSEARCH/STR_CTX_JUMPTO (20 langs x 18 cols)
- [x] VERSION 0.55.0 + RU CHANGELOG (Highlights-first) + ci-wave v0550 config + suite test-v0550 + gate-v0550 (W1-W4 headless laws)
- [x] local verification: MinGW cross-compile `TypeBox.exe` clean (`-Wall -Wextra`, no new warnings), i18n table alignment verified (STR_LAST=248 / kKeyNames=248 / kExItems=93 / kCtxItems=18), word-law audit OK (52 words, 27 owners, 0 collisions)
- [x] Windows CI green (main 53287472992, tag 53287813539: test-v0550 14/14 x2, aliases 25/25 x2, regress 10/10, shot-jumpto.png 93d00fd) — ONE fix cycle: shot-uxbatch.ps1 version pin made VERSION-driven, gate-v0550 escaped version pin corrected
- [x] tag v0.55.0 on 3597746 + RU release body (id 507517690, patched Highlights-first) + release-gate on downloaded bytes (53288599974: gate-v0550 35/35, test-v0550 14/14, digest MATCH fbf09fe7...)
- [x] archive (`/home/shdp/content/TypeBox-releases/v0.55.0/`: zip 2444810 B, 43 entries, 26 DLLs, GATES-VERIFIED.txt)
- [ ] manual UAT on user's PC for real cross-process file-dialog fill (UIPI integrity-level is the known risk) + code signing (RELEASE.md v1.0 exit criteria)
- [x] remaining follow-ups landed in v0.56.0 (see Phase 14)

## Phase 14 - v0.56.0 headless config-write laws + platform prep

- [x] product: `search add|del` + `snippet add|del` headless gates (last config-write gap), TypeAndRun-inspired console menu re-grouping (4 groups, IDs/dispatch unchanged), `TrackPathUse` hardcoded UA → `STR_PATH_SUGGEST` (EN/RU/UK, kExItems [94])
- [x] CI signing wiring: secrets-gated Azure Trusted Signing v2.0.0 / SignPath OSS v3 + `signtool verify /pa /v` before Package (`.github/workflows/build.yml`)
- [x] `gate-v0490.ps1` latent false-positive class fixed (`-ccontains`, tolerant manifest regex, type `/plugdebug` before assert, typed-line shot probes, 4b headless evidence)
- [x] VERSION 0.56.0 + RU CHANGELOG (Highlights-first) + ci-wave v0560 config + suite test-v0560 + gate-v0560 (W5 byte-identical INI law)
- [x] local MinGW cross-compile clean (166 warnings = HEAD baseline, 0 errors), YAML valid, i18n tables aligned (STR_LAST=249 / kKeyNames=249 / kExItems=94)
- [x] Windows CI green FIRST TRY (main 53293213496, tag 53293599071: test-v0560 18/18 x2, aliases 25/25 x2, regress 10/10, shot-headless-laws.png c7b43d1, audit-words OK)
- [x] tag v0.56.0 on 984cbaf + RU release body (id 507563821) + release-gate on downloaded bytes (53293929819: gate-v0560 43/43, test-v0560 18/18, digest MATCH 29bbccbb...)
- [x] archive (`/home/shdp/content/TypeBox-releases/v0.56.0/`: zip 2446064 B, 43 entries, 26 DLLs, GATES-VERIFIED.txt)
- [ ] code signing approval + repository secrets (user-side), then verify signed exe on downloaded bytes

## Phase 15 - v0.57.0 fixpack (console right-click menu + Settings buttons + autostart UI)
- [x] product: EditProc `WM_CONTEXTMENU` intercept -> ShowConsoleMenu (TypeBox menu instead of stock Windows Edit menu; keyboard `(-1,-1)` via GetCursorPos; headless suppresses the popup but keeps menu build + item dispatch for tests); `IDCT_ALIAS_FROM_LINE` (=9117) opens the Aliases page pre-filled
- [x] product: Settings OK/Apply/Cancel clickability root fix — buttons SetWindowPos'd to the bottom-right of the dialog client (below page containers, z-order), `DialogButtonWidth` sized to the localized caption (min 75 logical px)
- [x] product: Settings -> Appearance autostart checkbox (`IDT_AUTOSTART`=130, `Settings::autoStart` draft, registry-backed via shared `AutoStartEnabled()`/`AutoStartApply()` with the `autostart` word; OK/Apply apply, Cancel doesn't; headless = dry-run log only)
- [x] i18n: STR_AP_AUTOSTART (col 97, EN/RU/UK), kExItems [98]; fixed UK-row escape `\040` + "за частотою" typo; tables verified (STR_LAST=254, en/ru/uk=98 cols, other 17=14)
- [x] harness: tbtest `btninfo` / `setcheck` / `getcheck` / `editctx` / `ctxid` probes
- [x] wave: suite test-v0570 (p0 boot, p1 editctx+ctxid alias flow, p2 btninfo hit-test+flows, p3 autostart registry round-trip+headless dry-run, p4 guards), gate gate-v0570 (W6-W9), shot-fixpack, ci-wave v0570 config, VERSION 0.57.0, RU/UA docs (CHANGELOG Highlights-first, README v0.57 row, CONFIG autostart/ctxmenu bullets)
- [x] local MinGW cross-compile clean (166 warnings = HEAD baseline, 0 errors)
- [ ] Windows CI green (suite x2, regress, shot) on push
- [ ] tag v0.57.0 + RU release body + release-gate on downloaded bytes + archive + GATES-VERIFIED.txt
- [ ] (blocked, user-side) SignPath secrets -> signed exe verification (Phase 14 carry-over)
