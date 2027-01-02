# TypeBox - research plan & findings log

Living document: open questions, test matrix, benchmarks and an append-only findings
log. It complements [ROADMAP-V1.md](ROADMAP-V1.md) (release ladder),
[ROADMAP-50.md](ROADMAP-50.md) (item backlog #1-300),
[IDEAS-RESEARCH.md](IDEAS-RESEARCH.md) / [IDEAS-RESEARCH-2.md](IDEAS-RESEARCH-2.md) /
[IDEAS-RESEARCH-3.md](IDEAS-RESEARCH-3.md) (idea research) and
[TASKS.md](TASKS.md) (actionable checklist).

Rule: a decision that matters for the next machine/session goes into a file in the
repository, not into chat memory.

---

## 1. Verified baseline (2026-12-21)

| Item | Value | Evidence |
|---|---|---|
| Latest release | **v0.38.0** (`v0.38.0`, release id `453891258`) | GitHub API, 2026-12-21 |
| Tag / commit | `3b73c4bffff46367367397ec5a8261ffb7245b54` (`main` @ v0.38.0) | git / API |
| Release zip | `TypeBox-0.38.0-windows-x64.zip`, 1,957,279 B, sha256 `cf0d2b9d083ed402e0849d16eda85b8dcfe8ec43d3e44b03202828bbb172e4a7` | API digest + size match |
| Release image | `first-run.png`, 133,767 B | API |
| CI | `build` success on `main` and on tag `v0.38.0` (head_sha `3b73c4b`) | Actions API |
| Roster | 24 plugins shipped in the zip (skeleton not in zip), 20 UI languages | build.yml / README |
| v0.39 oracle binary | `TypeBox-0.39.0-oracle.exe` 3,572,711 B, sha256 `2ab253c280ca68eab640167eab7d3672f61dba34d115d470bc9a971625663cc9` | branch `handoff-artifacts-2026-12-21` |
| v0.39 oracle probes | `hygiene` doubleext/bidi/trusted, `trustedit`, `trustlamp`, `dangercheck` (`danger: v39 bcd=1 nsh=1 rgim=1 msix=1 evt=1 ben=0`), `--check-i18n` exit 0 | sandbox run 2026-12-21 |

Release-quality history (from the playbook journal, for calibration of the next
gates):

| Wave | Wave suite | Download-bytes gate | Zip size (B) |
|---|---|---|---|
| v0.35.0 | 48/48 | 16/16 | 1,917,289 |
| v0.36.0 | 30/30 | 23/23 | 1,939,557 |
| v0.37.0 | 25/25 | 27/27 | 1,948,003 |
| v0.38.0 | 25/25 | 40/40 | 1,957,279 |
| v0.39.0 | 35/35 x2 (lost suite, not released) | not run | - |

## 2. Open questions - v0.39 redo

- [ ] Does the re-implemented hygiene verdict order match the oracle for mixed names
      (bidi + double extension in one token)? Use the oracle logs as ground truth;
      document the precedence in `HANDOFF-2026-12-21.md` §2 if it differs from the
      spec text.
- [ ] Trusted-root edge cases to pin in the suite: trailing slash, `%ENV%` expansion,
      lowercase/mixed case, `..\..\` escape, sibling prefix (`C:\bin` vs `C:\binx`),
      whole-drive root (`C:\`) - `/checkconfig` counts it as broad.
- [ ] Settings round-trip: `g_edTrust` text -> `WriteDraftIni` -> `/reread` ->
      `g_trustedRoots` count and lamp; empty value clears the key.

## 3. Open questions - v0.40.0 "everyone"

### 3.1 UIA provider (ROADMAP #76 / RI2 #184)

- The dropdown is a painted list (owner-drawn in `src/main.cpp`), not a real list
  control. Goal: NVDA and Windows Narrator read the current candidate, its position
  ("2 of 5") and selected state, and can invoke a row through UIA.
- Candidate approaches to prototype (time-boxed, before committing to the wave):
  1. `WM_GETOBJECT` on the main window -> `IRawElementProviderSimple` /
     `IRawElementProviderFragmentRoot` with child fragments for the visible rows
     (UIA provider API, `UiaCore`/`uiautomationcore` COM interfaces). Check whether
     the project can compile against `uiautomationcore.h` in the MinGW path and in
     CI MSVC.
  2. MSAA bridge (`IAccessible` + `LVM_*`/`NotifyWinEvent`) as a fallback for older
     screen readers; verify Narrator still picks it up on Win11.
  3. Hybrid: expose the painted dropdown as a real child window with
     `WC_LISTVIEW` in virtual mode - bigger change, needs pixel/layout parity.
- Phantom root cause (v0.48.0 fix): Fix 8 made the first row the entry point
  (ListItem instead of List root) and caused a runtime-id prefix collision
  {TB,2} vs {TB,2,1000+idx}. Fixed by returning the root as entry point and using
  uniform 3-element runtime-id. Detail logged in §6 findings log.
- Acceptance prototype (status: green Phase 1 after fix commit 9d784cb): NVDA
  (and Narrator) announce the first row on dropdown open, arrow keys announce the
  new selection, Enter selects/invokes; zero regression in `dd-title` geometry and
  headless behavior (no provider calls under headless).
- Decision gate: if the prototype does not fit v0.40, split UIA honestly into v0.41
  and ship font cascade + per-page language in v0.40 (note it in ROADMAP-V1).

### 3.2 Font fallback cascade (RI3 #217)

- Problem: CJK/Cyrillic/emoji rows render as tofu boxes when `[Font] Face` lacks the
  glyphs.
- Approach: `[Font] Cascade=` (semicolon-separated face names) - for each missing
  glyph pick the first cascade face that has it (GDI `GetGlyphIndicesW` /
  `GetFontUnicodeRanges` or `GetTextExtentExPointW` probing), or GDI font linking
  (`SystemLink` registry) - prefer an app-local solution (no registry writes).
- Tests: CJK sample (e.g. `日本語`), Cyrillic, emoji, mixed string; measure row width
  and height; verify fallback is disabled when the key is empty (old behavior exact);
  verify no crash when a cascade face is missing.
- Must be documented in `docs/CONFIG.md` with default and empty = off.

### 3.3 Per-page language override (RI3 #222)

- `[Language] Console=ru` (and other pages) override the global `[UI] Language=`.
- Questions: precedence (per-page > `[UI] Language` > system/English default); which
  surfaces accept an override (console page, settings pages, tray, dialogs); what
  happens on unknown language code (fallback to `[UI] Language`, log once); INI
  migration (optional key, no migration -> minor bump).
- Tests: console in `ru` while settings stay `en`; unknown code falls back; empty
  clears; existing 20-language parity untouched.

## 4. Open questions - v1.0.0 "platform"

- [ ] **Code signing provider**: SignPath OSS (free for OSS projects, application +
      review queue) vs Azure Trusted Signing (paid, identity validation). Apply
      early; record eligibility, cost, turnaround and CI integration in this file.
- [ ] **Installer**: portable zip stays canonical; `winget` manifest PR flow
      (`microsoft/winget-pkgs`) and optional `install.ps1`; verify `/update` against
      a signed build.
- [ ] **Docs site**: pick static generator / GitHub Pages; reuse `docs/*.md` without
      duplicating truth.
- [ ] **E2E matrix**: clean Win10/11, 96/150/200 % DPI, Win8.1 degrade check.
- [ ] **`/perf` report card**: define the 4 budgets and measure before/after.

## 5. Test matrix

| Dimension | Values | Notes |
|---|---|---|
| OS | Windows 10 x64, Windows 11 x64 | Win8.1 degrade check only at v1.0 |
| DPI | 100 %, 150 %, 200 % (96/144/192) | row height from `ddrow` dump, never hardcode y |
| UI languages | en, ru (gate); all 20 via `--check-i18n` | compiled literals must survive MSVC `/utf-8` |
| Mode | headless (`TYPEBOX_HEADLESS=1`, `TB_QUIET=1`) | all automated suites; no real program launch |
| Plugins | 24 shipped DLLs + local skeleton for manifest tests | pristine snapshot before manifest probes |
| Network | off by default | only user-typed network commands; gate must not require network |

## 6. Findings log (append-only)

| Date | Wave | Finding / decision | Evidence |
|---|---|---|---|
| 2026-12-21 | audit | Local workspace wipe 2026-11-29 destroyed source, `.git` metadata and release archives; GitHub v0.38.0 is the source of truth. | API + filesystem audit (HANDOFF §1) |
| 2026-12-21 | audit | `opencode.db` has no session parts for 2026-11-21 dev sessions; v0.39 source/scripts are unrecoverable. | read-only SQLite query (HANDOFF §1.2) |
| 2026-12-21 | audit | Surviving v0.39.0 binary behaves per spec (hygiene, trust, danger, i18n) -> usable as an oracle. | sandbox run (HANDOFF §1.3) |
| 2026-12-21 | handoff | QA stand was never tracked in git; Phase 1 moves `tests/` into the repository. | TASKS.md Phase 1 |
| 2026-12-22 | v0.39.0 | v0.39 re-implemented from the oracle + HANDOFF §2 spec: `src/main.cpp` + `src/i18n.h` (hygiene/bidi/doubleext, trusted roots + green lamp, danger refresh, /checkconfig tail, probes COPYDATA 39/41 + WM_APP 41/42); clean MinGW build with `-DTYPEBOX_VERSION=0.39.0`. | disassembly cross-check vs `TypeBox-0.39.0-oracle.exe`; EN strings via `strings -el`, RU via UTF-16 search |
| 2026-12-22 | v0.39.0 | `tests/harness/tbtest.c` restored from the surviving `tbtest.exe` (89-command surface; the S3 contract subset + support commands implemented, verified string-for-string; legacy-only commands documented in `tests/README.md`). | `tbtest-mine.exe` vs reference: full contract string surface present |
| 2026-12-22 | v0.39.0 | QA stand rebuilt in git: `tests/lib/common.ps1`, `tests/suites/test-v0390.ps1` (35 asserts), `tests/gate/gate-v0390.ps1`, `tests/regress/regress.ps1`; all scripts pure ASCII (PS 5.1 reads non-BOM as ANSI); suite/gate/regress runs pending a Windows box. | tests/README.md |
| 2026-12-23 | v0.39.0 release | Windows CI `qa-v0390` run 51381362075 success: suite twice 35/35, regression 10/10; real PrintWindow captures composed into `docs/screenshots/trust.png`; tag v0.39.0 created on merge commit 729103e2bb34769212aa542a497f5d08e0c3cd9e; release id 494934742; tag build run 51389562843 success. First two `release-gate` attempts failed for workflow/gate defects, fixed forward: PR #3 created `build\` before `cl` (run 51411536957 failed C1083), PR #4 changed version pin to assert headless startup log `TypeBox 0.39.0 started;` because GUI-subsystem `--version` stdout capture in PowerShell was empty. Final gate on downloaded bytes run 51425462325 success: `gate-v0390 : 12/12`, `test-v0390 : 35/35`, `audit-words: OK`; zip 2023714 B sha256 c5494a941846afef0a714e547a84dbfe88f065e0c0b3b2287eeb2ef62eadcaac matches API digest; archive `/home/shdp/content/TypeBox-releases/v0.39.0/`. | runs 51381362075, 51411536957, 51425462325; gate-evidence-v0390-3 logs; release API id 494934742 |
| 2026-12-23 | docs claims | README Docs index links completed; ROADMAP-V1 §1 refreshed with verified counts (31 slash commands, ~9.1k LOC, absent list) and §8 tests layout; TASKS/research/playbook journal updated. | PR #2 merge 88cb25062467d710880b12b32376681b0acdfac1, main build run 51432221241 success |
| 2026-12-26 | v0.40.0 | cron plugin + manifest (`cron`, `words=1`), 20-plugin roster; CMake-integrated audit-words + wave_qa gate: configure audit-words OK, wave suite 20/20 x2, regression 10/10, composite cron.png committed from CI build run 51861889531; screenshot visually read (left PrintWindow console capture, right read-back answer + manifest/handled/plugdebug log evidence). | build run 51861889531 logs; tests/suites/test-v0400.ps1; docs/screenshots/cron.png sha256 3c222c02... |
| 2026-12-26 | v0.40.0 release | tag v0.40.0 on 576ff99adc496e093779d520f0718eb09dad2662; tag build 51865825451 success; release id 497838752; zip asset re-uploaded with cron.tbplugin.json sidecar (2049422 B, sha256 00dba1287c6dba2d2d13451eb367ddef4649af9450ea78f368f37241cf049169, API digest match); PNG cron.png asset 102972 B sha256 e374155b...; downloaded-bytes gate release-gate run 51867647270 success: gate-v0400 16/16, wave test-v0400 20/20, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.40.0/`. Lessons: PAT lacked workflow scope so build.yml frozen and gates wired via CMake configure/wave_qa; old release-gate workflow invokes gate-v0390.ps1 which dispatches newer tags by startup-log version; tag zip lacked sidecar manifest so asset was re-uploaded corrected before gate. | release API id 497838752, run 51867647270, artifact 17879877698; archive GATES-VERIFIED.txt |
| 2026-12-26 | v0.41.0 | httpcode plugin + manifest (`httpcode`, `words=1`), 21-plugin roster; CI build run 51873214314 success: audit-words OK (47 unique words / 22 owners), wave suite test-v0410 18/18 x2, regression 10/10, composite httpcode.png committed (107087 B); visually read (left PrintWindow console capture, right answer `httpcode: 404 Not Found - ...` + manifest/handled/plugdebug log evidence). Hardware gate/release pending. | build run 51873214314 logs; tests/suites/test-v0410.ps1; docs/screenshots/httpcode.png sha256 d5c6ec87... |
| 2026-12-26 | v0.41.0 release | tag v0.41.0 on e03c072716678f4c8fb88c72639a1a322a6828d0; tag build 51875737938 success; release id 497905027; zip re-uploaded with cron.tbplugin.json + httpcode.tbplugin.json sidecars (2108220 B, sha256 d3dcb26643c6b4f04e898e052c33173e0936f4c8fb5ee666b5b9ba8f5ae01db3, API digest match); PNG httpcode.png asset 107087 B sha256 d5c6ec87...; downloaded-bytes gate release-gate run 51876675375 success: gate-v0410 16/16, wave test-v0410 18/18, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.41.0/`. | release API id 497905027, run 51876675375, artifact 17884015925; archive GATES-VERIFIED.txt |
| 2026-12-26 | v0.42.0 | cleantemp plugin + manifest (`cleantemp`, `words=1`), 22-plugin roster; CI build run 51882826331 success: audit-words OK (48 unique words / 23 owners), wave suite test-v0420 20/20 x2, regression 10/10, composite cleantemp.png committed (107994 B); visually read (left PrintWindow console capture shows inventory 235 files / 412466236 bytes, right answer `cleantemp: temp inventory: 235 file(s), 412466236 byte(s)` + manifest/handled/plugdebug log evidence); hardware gate/release pending. Lesson: Windows GetTempPathW prefers TMP env; suite pins both TEMP/TMP to its scratch temp folder. | build run 51882826331 logs; tests/suites/test-v0420.ps1; docs/screenshots/cleantemp.png sha256 fa7b5c9e... |
| 2026-12-26 | v0.42.0 release | tag v0.42.0 on b6abf169dfa67338dd53eeeff7a1e6de0ebcd464; tag build 51885004637 success; release id 497966052; zip re-uploaded with cron/httpcode/cleantemp manifests (2185110 B, sha256 52f54533ef450da641fc23d43bec8c22972a588710d33e98e534760ca9af3158, API digest match); PNG cleantemp.png asset 107994 B sha256 fa7b5c9e...; downloaded-bytes gate release-gate run 51885850220 success: gate-v0420 16/16, wave test-v0420 20/20, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.42.0/`. | release API id 497966052, run 51885850220, artifact 17886948688; archive GATES-VERIFIED.txt |
| 2026-12-26 | v0.43.0 | du plugin + manifest (`du`, `words=1`), 23-plugin roster; CI build run 51889479239 success: audit-words OK (49 unique words / 24 owners), wave suite test-v0430 21/21 x2, regression 10/10, composite du.png committed (107731 B); visually read (left PrintWindow console capture, right answer `du: 27 file(s), 2935350 byte(s) | top 5: units.dll 168448, weather.dll 166400, cliphist.dll 144896, cleantemp.dll 141824, du.dll 141312` + manifest/handled/plugdebug log evidence); hardware gate/release pending. Lesson: PowerShell 5.1 strips inner quotes from native argv, so the quoted space-path case is delivered through setmainhex. | build run 51889479239 logs; tests/suites/test-v0430.ps1; docs/screenshots/du.png sha256 114b6868... |
| 2026-12-26 | v0.43.0 release | tag v0.43.0 on 0bc7231a0e3315a18cf5ac1e3858f91bc9289336; tag build 51890370817 success; release id 497999169; zip re-uploaded with cron/httpcode/cleantemp/du manifests (2261684 B, sha256 97542d67e095944bc4bbcdbbe543169b66410ac7c535c3b82eb4d11665c487f4, API digest match; 54 zip entries, zip test ok); PNG du.png asset 107731 B sha256 114b6868...; downloaded-bytes gate release-gate run 51890740578 success: gate-v0430 16/16, wave test-v0430 21/21, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.43.0/`. | release API id 497999169, run 51890740578, artifact 17889777120; archive GATES-VERIFIED.txt |
| 2026-12-26 | v0.44.0 | port plugin + manifest (`port`, `words=1`), 24-plugin roster; CI build run 51893741610 success: audit-words OK (50 unique words / 25 owners), wave suite test-v0440 30/30 x2, regression 10/10, composite port.png committed (115804 B); visually read (left PrintWindow console capture, right answer `port: 36 socket(s): TCP 22 pid=3848, TCP 53 pid=3724, UDP 53 pid=3724, TCP 80 pid=4, UDP 123 pid=3908, TCP 135 pid=1076, UDP 137 pid=4, UDP 138 pid=4, TCP 139 pid=4, TCP 445 pid=4, TCP 1801 pid=3920, TCP 2103 pid=3920 (+24 more)` + manifest/handled/plugdebug log evidence); hardware gate/release pending. Lesson: loopback TCP listener in suite proves owning PID via GetExtendedTcpTable; headless kill dry-run keeps listener alive. | build run 51893741610 logs; tests/suites/test-v0440.ps1; docs/screenshots/port.png sha256 95350325... |
| 2026-12-26 | v0.44.0 release | tag v0.44.0 on 660f884786e776b9b79a8652c229dd5a6d2d3b8f; tag build 51895960559 success; release id 498034924; zip re-uploaded with cron/httpcode/cleantemp/du/port manifests (2339096 B, sha256 87d890f8402afb3a9b1d0c1c42089084f00a97a93a30cb289b066bdb4bc411ec, API digest match; 56 zip entries, zip test ok); PNG port.png asset 115804 B sha256 95350325...; downloaded-bytes gate release-gate run 51896559021 success: gate-v0440 16/16, wave test-v0440 30/30, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.44.0/`. | release API id 498034924, run 51896559021, artifact 17892360890; archive GATES-VERIFIED.txt |
| 2026-12-26 | v0.45.0 release | tag v0.45.0 on 990812e; release id 498999087; tag build 52029035595; zip re-uploaded with the five sidecar manifests (2343598 B, sha256 1ca795d9..., 56 zip entries; first gate run 52029411220 failed 18/20 on missing sidecars - the standard Package step missed them, build.yml fixed at f403e8a so future tag zips ship sidecars automatically); PNG aliases-browse.png 146590 B sha256 a11569f9...; downloaded-bytes gate run 52030068307 success: gate-v0450 20/20, wave test-v0450 25/25, audit-words OK; archive `/home/shdp/content/TypeBox-releases/v0.45.0/`. | release API id 498999087, run 52030068307, artifact 17943554945; archive GATES-VERIFIED.txt |
| 2026-12-27 | v0.46.0 | lang-console host implementation (RI3 #222, everyone wave step 1): `[Language] Console=<code>` INI slot - `g_consoleLang` + `Lc()` resolver (mirror of `L()`, tiers indexed by the console-page language, EN backstop unchanged), `ConsoleLangFromCode` exact-match kLangs only (no auto-detect tail, unknown -> inherit + one log line per apply), `ApplyConsoleLang()` at boot and Settings apply; 83 console-surface call sites L(->Lc( (RunInternal/RunUtilityCommands/PaintStatusBar/Submit/DdUpdate/ShowConsoleMenu/EditProc cue); Settings/tray/updater keep L(; TypeBox.ini `[Language]` section documented (key commented = off); VERSION 0.45.0 -> 0.46.0. Cross-compile clean (same 159-warning baseline). §3.3 spec questions resolved: precedence per-page > global, surfaces = console page only, unknown code inherits + log-once, optional key = minor bump, no migration. Independent review (nim-code, diff 9f4ab87): SAFE TO PROCEED, 80/80 converted lines, no non-console Lc( sites. | host commit 9f4ab87; cross-compile x86_64-w64-mingw32-g++ baseline-equal; CI wave green (suite 19/19 x2, regression 10/10, composite shot 150183 B) |
| 2026-12-27 | v0.46.0 release | tag v0.46.0 on eb860d4 (lightweight, via API); tag build 52108446893 success; release id 499529626 (image-led RU body); zip auto-carried the five sidecars (build.yml f403e8a Package fix; 2407928 B, sha256 260e5284..., 56 zip entries, 24 DLLs); PNG lang-console.png 150183 B sha256 eecca2bc... (CaretAt composite fix 670d9a4 - single-line ES_AUTOHSCROLL edit parks at line end); downloaded-bytes gate run 52120724274 success: gate-v0460 22/22, wave test-v0460 19/19, audit-words OK; L12 root cause: GLOBAL TypeBox_SingleInstance mutex makes a probe box exit after its first log line when another instance is alive - probe moved after main box stops (d899281); archive `/home/shdp/content/TypeBox-releases/v0.46.0/`. | release API id 499529626, run 52120724274, artifact 17980990535; archive GATES-VERIFIED.txt |
| 2026-12-27 | v0.47.0 | font-cascade host implementation (RI3 #217, everyone wave step 2): `[Font] Cascade=<faces>` INI slot - `SplitCascade()` (`;`/`,`-split, trim, CI-dedupe, cap 8), `LoadSettings` parse + roster log + per-missing-face `not installed - GDI will substitute` (forward-declared `FontFamilies()`); `CascadeFaceInfo` pool (HFONT + sorted UCS-4 ranges + tmHeight) with a private ABI shim resolving the Vista+ `GetFontUnicodeRanges` export by name (MinGW-w64 wingdi.h still carries the pre-Vista `WCRANGE` shape; the debug cycle proved the export returns a SIZE in bytes, not a pointer - two-call pattern: size query, LocalAlloc, fill); dd pool rebuilt in `DdEnsureFont` / freed at dd `WM_DESTROY` (same lifecycle as `g_ddFont`), preview pool rebuilt in `UpdateFontPreview`; `PaintDropDown` switches font per codepoint run (surrogate-pair aware) only when the pool is non-empty - empty cascade = the exact v0.29 loop and metrics; row height = max(primary, cascade) tmHeight + Sc(dpi,8); Font studio preview becomes `SS_OWNERDRAW` sample `Привет 世界 🙂 AaBb0123` (WM_DRAWITEM branch in SettingsProc, PageProc already forwards WM_DRAWITEM); console edit stays a standard control (GDI font linking) - documented honestly in CONFIG.md; TypeBox.ini commented example; VERSION 0.46.0 -> 0.47.0. Offline-first: coverage probed app-local at pool build, no registry writes. | cross-compile clean x86_64-w64-mingw32-g++ (full link -lwinmm); CI wave 52192607751 success (suite 26/26 x2, regression 10/10, shot vision-read PASS); crash root-caused + fixed (f9cb9e6: GetFontUnicodeRanges returns SIZE not pointer, two-call pattern); shot capture fixed (3fc1af4: dense 3x5 grid + WM_PRINTCLIENT); released 2026-12-28: tag f1a0f34, tag build 52195784563, release 500172638, gate 52196741657 (gate-v0470 24/24 + wave 26/26 + audit OK), zip 2418515 B sha256 787128ece..., 56 entries |
| 2026-12-30 | v0.48.0 | UIA provider phantom: Fix 8 made the first row the entry point (ListItem instead of List root) and runtime-id prefix collision {TB,2} vs {TB,2,1000+idx}; fixed by returning root as entry point and uniform 3-element runtime-id; acceptance — expect green Phase 1 after commit. | RESEARCH_PLAN §3.1; tests/suites/test-v0480.ps1 (30 asserts); tbtest UIA client |
| 2026-12-31 | v0.49.0 release | shot wave shipped: tag v0.49.0 on 07e0f19; tag run 52967882777 success (test-v0490 14/14 x2, aliases 25/25 x2, regress 10/10, composite shot-v0490.png 115475 B); release id 505360933 RU body patched 2026-12-31 (Highlights + details); zip 2516106 B sha256 69c46ff2...; archive `/home/shdp/content/TypeBox-releases/v0.49.0/` + GATES-VERIFIED.txt. Lesson: plugin answers land in maintext, NOT in TypeBox.log - composite must parse maintext, never Wait-LogLine the answer. | release API id 505360933, run 52967882777, archive GATES-VERIFIED.txt |
| 2026-12-31 | v0.50.0 | color plugin (26-plugin roster) + HEADLESS-LAW LEAK FOUND AND FIXED: the wave suite zero-new-PID guard caught the host executing an unmatched typed line via `cmd.exe /c color #FF0000` from a HEADLESS box (tag run 53013727824 diagnostics: CommandLine + parent PID). Root cause: RunLine fallback 5) shell mode (`execShell` defaults true, src/main.cpp ~3855) had no `g_headless` gate. Fix 5f79aac: shell mode logs `headless: would run (shell mode suppressed)` under headless instead of executing; suite +1 assert (p2_headless_shell_suppressed, 14 total). Guard hardened same cycle: network regex narrowed (httpcode manifest line false-positive), host History.dat/Usage.dat filtered from plugin file checks, PID scan fails only on box-linked cmd (parent PID in {box PIDs} or cmdline matches tb-qa-/TypeBox/tbtest), runner noise becomes GUARD-NOTE. KNOWN GAP (follow-up wave, NOT fixed): alias/file/path/script fallbacks (RunLine 1/4/4b/4c) also lack a g_headless gate - same class of leak, no suite caught them yet. | tag run (v0.50.0), run 53013727824 log line 508 (cmd=[...cmd.exe /c color #FF0000] parent=2356), commit 5f79aac, tests/suites/test-v0500.ps1 |
| 2026-12-31 | v0.50.0 | release-gate downloaded-bytes run 53022866433: 7 false FAILs, ALL gate-script bugs (product green: gate-5 wave suite 15/15 on the same bytes). Class: (1) PowerShell `-contains` is case-INSENSITIVE - word-law literal scans must use `-ccontains` (host L"Color" INI section false-positived); (2) manifest log regex must tolerate the ` author=...` suffix the host appends inside `(words=N)`; (3) a gate must TYPE a line before asserting its log line (/plugdebug was never typed); (4) tbtest has no plugin-word commands - probes must use setmain+Enter+maintext, never `tbtest <word>`. Fix b6a547f + new 4b_color_headless_suppressed positive evidence. gate-v0490.ps1 carries the same latent bug class (shipped, NOT fixed - out of scope). RESULT: rerun 53028434437 SUCCESS - gate-v0500 27/27, digest MATCH, wave suite on bytes 15/15. v0.50.0 SHIPPED. | release-gate runs 53022866433 (failure) / 53028434437 (success), commit b6a547f, GATES-VERIFIED.txt |

| 2027-01-01 | v0.50.1 | headless-law wave first CI run 53051749128: two TEST-script bugs, product green (all HL suppression probes + version pin passed on the new gates). (1) zero-launch guards used the broad pattern `websearch:` which also matches the BOOT info line `websearch: 3 keywords` (main.cpp:10177 - three built-in g/yt/gh default rows logged in EVERY box at startup) -> p6_zero_launch_log failed x2; guards must use the launch signature `websearch: .* ->` (fixed: suite p2/p6 + gate HL_no_launch_log/L8). (2) shot-headless.ps1 Wait-LogLine'd `/checkconfig`, but its head report goes to the console edit + dialog and NEVER to TypeBox.log (same class as the v0.49.0 maintext lesson) -> fixed to a Tb maintext read (SendMessageTimeoutW - no hang risk). Coverage closed: suite p5 + gate HL11_stayawake now probe all 10 new gates directly. | run 53051749128 log lines 500/540/629; tests/suites/test-v0501.ps1, tests/gate/gate-v0501.ps1, tests/shot-headless.ps1 |

| 2027-01-01 | v0.50.1 | HEADLESS LAW SHIPPED: tag v0.50.1 on 2d0812d; release id 506024949 RU body (Highlights + details); CI green x2 (push 53067979062 + tag 53071143445: test-v0501 28/28 x2, aliases 25/25 x2, regress 10/10, composite shot-headless 106496 B committed, audit-words OK 52 words); release-gate 53073010683 SUCCESS on downloaded bytes (digest MATCH sha256 04980abb..., gate-v0501 28/28 incl. HL1-HL11 all ten new gates + carried shell-mode + stayawake, wave suite on bytes 28/28); zip 2600273 B / 61 entries / 26 DLLs archived `/home/shdp/content/TypeBox-releases/v0.50.1/` + GATES-VERIFIED.txt. Two test-script-only fix cycles (53051749128: 'websearch:' guard vs boot line "websearch: 3 keywords" -> launch signature 'websearch: .* ->'; 53059931694: /checkconfig modal blocks maintext read-back -> decorative block removed) - product green throughout. | release API id 506024949, runs 53067979062/53071143445/53073010683, archive GATES-VERIFIED.txt |

| 2027-01-01 | v0.51.0 | PERF REPORT CARD SHIPPED: tag v0.51.0 on c729cc2; release id 506163487 RU body; CI green x2 FIRST-TRY (push 53093263183 + tag 53094881926: test-v0510 30/30 x2, aliases 25/25 x2, regress 10/10, composite shot-perf 126444 B committed, audit-words OK) — suite+gate+shot written by 3 parallel DeepSeek subagents, zero fix cycles; canary run 53086299361 proved the perf core additive (v0501 suite 28/28 x2 stayed green on modified main.cpp; one C4456 warning fixed in ac154c4); release-gate 53095970611 SUCCESS on downloaded bytes (digest MATCH sha256 e9201e45..., gate-v0510 37/37 incl. P1-P6 perf laws + carried laws byte-identical to gate-v0501, wave suite on bytes 30/30); zip 2611058 B / 61 entries / 26 DLLs archived `/home/shdp/content/TypeBox-releases/v0.51.0/` + GATES-VERIFIED.txt. Design: QPC core (GetTickCount64 too coarse), ET sample pool in PluginEtRows, memory-DC dropdown paint measurement (globals borrowed+restored), cache-defeating ET cycles for warm/growth, --perf pipe-safe WriteFile stdout + exit 0/1, /perf live card (/help headless law); idle_cpu dropped deliberately (60 s sampling CI-hostile). Follow-up CLOSED: baseline.perf seeded from gate re-run 53099482971 (plugins_load=13, ws_warm=17 MB of 40 §4b, growth=0, et_p50/p95=0, dropdown_redraw=0). | release API id 506163487, runs 53086299361/53093263183/53094881926/53095970611/53099482971, archive GATES-VERIFIED.txt |

| 2027-01-01 | v0.52.0 | HOTKEYS CHEAT SHEET SHIPPED (second consecutive zero-cycle wave): tag v0.52.0 on 17e07b1; release id 506251134 RU body; CI green x2 FIRST-TRY (push 53108875491 + tag 53109466358: test-v0520 18/18 x2, aliases 25/25 x2, regress 10/10, composite shot-hotkeys 116801 B committed, audit-words OK 9 host words) — suite+gate+shot written by 3 parallel DeepSeek subagents, zero fix cycles; canary push run 53105386117 proved the product additive (v0510 wave stayed green on modified main.cpp); release-gate 53109847453 SUCCESS on downloaded bytes (digest MATCH sha256 6382d6e2..., gate-v0520 21/21 incl. H1-H3 hotkeys laws + carried laws byte-identical to gate-v0510 — diff-verified, wave suite on bytes 18/18); zip 2613853 B / 61 entries / 26 DLLs archived `/home/shdp/content/TypeBox-releases/v0.52.0/` + GATES-VERIFIED.txt. Design: bare host word `hotkeys` (RunUtilityCommands, pos/stayawake pattern) — cheat sheet ONE line from LIVE state (HotkeyText + g_hkModeText set in ApplyHotkey: RegisterHotKey/low-level hook/headless/disabled); pure read, headless-safe by construction; audit-words roster += hotkeys (no plugin collision possible). Wox hotkey-overview parity from the parking lot. | release API id 506251134, runs 53105386117/53108875491/53109466358/53109847453, archive GATES-VERIFIED.txt |

| 2027-01-01 | v0.53.0 | KEEP-OPEN SHIPPED (third consecutive zero-cycle wave): tag v0.53.0 on 4c911fe; release id 506315259 RU body; CI green x2 FIRST-TRY (push 53116805725 + tag 53119229719: test-v0530 15/15 x2, aliases 25/25 x2, regress 10/10, composite shot-keepopen 88853 B committed, audit-words OK) — suite+gate+shot written by 3 parallel DeepSeek subagents, zero fix cycles; release-gate 53120689702 SUCCESS on downloaded bytes (digest MATCH sha256 65c7f657..., gate-v0530 20/20 incl. K1-K3 keep-open laws + carried laws byte-identical to gate-v0520 — diff-verified, wave suite on bytes 15/15); zip 2616223 B / 61 entries / 26 DLLs archived `/home/shdp/content/TypeBox-releases/v0.53.0/` + GATES-VERIFIED.txt. Design: Ctrl+Enter chord (no new word), g_keepOpenNext one-shot consumed at the TOP of Submit (no early-exit leak), DdPick clears on early returns, lParam MK_CONTROL is the headless authority (the Shift+Enter trap), plain Enter unchanged, auto-hide timer untouched, /help + cheat-sheet discoverability (v0520 Contains-asserts stay green). | release API id 506315259, runs 53116805725/53119229719/53120689702, archive GATES-VERIFIED.txt |

| 2027-01-01 | v0.54.0 | UX BATCH SHIPPED (fourth consecutive zero-cycle wave; user-reported buttons-bug wave): tag v0.54.0 on 1cdf267; release id 506572062 RU body; CI green x2 FIRST-TRY (push 53150876083 + tag 53153808877: test-v0540 8/8 x2, aliases 25/25 x2, regress 10/10, composite shot-uxbatch 113165 B committed as 72f5670, audit-words OK) — suite+gate+shot written by 3 parallel subagents, ONE review pass (suite Assert-Log -> Assert-LogWait poll fix), zero CI fix cycles; release-gate 53154606887 SUCCESS on downloaded bytes (digest MATCH sha256 2357e86e..., gate-v0540 29/29 incl. D1 no-shipped-INI + D2 docs-allowlist 10x + D3 root-docs distribution laws + carried laws + wave suite on bytes 8/8); zip 2436722 B / 43 files / 26 DLLs archived `/home/shdp/content/TypeBox-releases/v0.54.0/` + GATES-VERIFIED.txt. Design (b1f333d, no new word): context-menu alias-from-line (IDCT_ALIAS_FROM_LINE, kCtxItems [16]->[17], 20 langs x 17 cols verified, Aliases page pre-filled via g_draftAliases) + TrackPathUse frequent-path suggestion (ALIAS_THRESHOLD=5, one-shot/session; HARD headless no-op: suppression branches return EXC_NONE so TrackPathUse — called only when t != EXC_NONE — is never reached; second layer `if (g_headless) return`; suite locks the law) + settings-dialog work-area clamp (SPI_GETWORKAREA; stale [Coordinates] SettingsX/Y — the user's buttons-bug — can no longer push OK/Apply/Cancel off-screen) + Tab nav (WS_EX_CONTROLPARENT + WS_TABSTOP + IsDialogMessageW) + distribution hygiene (zip ships no TypeBox.ini — MaybeWriteStarterIni(false) on first GUI run, headless boxes never get one so L1 stays green; docs/*.md -> explicit 6-file user-docs allowlist). Buttons-bug fix is code-verified; final visual check belongs to the user's PC. | release API id 506572062, runs 53150876083/53153808877/53154606887, archive GATES-VERIFIED.txt |

| 2027-01-02 | v0.55.0 | SHIPPED (one CI fix cycle): tag v0.55.0 on 3597746; release id 507517690 RU body (Highlights-first); MinGW cross-compile clean + word audit OK (52 words / 27 owners / 11 host words); main build 53287472992 + tag build 53287813539 (test-v0550 14/14 x2, aliases 25/25 x2, regress 10/10, shot-jumpto.png committed as 93d00fd, audit-words OK); first main CI failed only on shared shot-uxbatch.ps1 hardcoded `0.54.0` pin → made VERSION-driven; first release-gate 53288301319 failed only on escaped `0\.54\.0` pin in gate-v0550.ps1 → fixed; release-gate 53288599974 SUCCESS on downloaded bytes (gate-v0550 35/35, test-v0550 14/14, digest MATCH fbf09fe7..., zip 2444810 B / 43 entries / 26 DLLs / no shipped INI / 6 user docs); archive `/home/shdp/content/TypeBox-releases/v0.55.0/` + GATES-VERIFIED.txt. Design: `jumpto` host word (11th word in `$hostWords`/`kHostWords`, 52 words / 27 owners / 0 collisions); cross-process #32770 Edit fill via `SendMessageTimeoutW(WM_SETTEXT, SMTO_ABORTIFHUNG, 400)`, skip own PID, hard headless dry-run (`headless: would fill ...`), no SendInput; `/quicksearch` read-only alias/plugin-word/history console answer + tray toggle `[Type] QuickSearch` (ID 7 quicksearch, ID 8 next-theme restored); `--add=<target>` alias writer in `TryAddTarget` (Submit + wWinMain arg), headless dry-run with zero INI writes; `/checkconfig` dead-alias audit header; i18n STR_TRAY_QUICKSEARCH + STR_CTX_JUMPTO appended at enum tail (STR_LAST=248, kKeyNames=248, kExItems [93], kCtxItems [18] x 20 langs), dispatch guard extended to IDCT_JUMPTO (fixes unreachable IDCT_ALIAS_FROM_LINE). Local MinGW cross-compile clean; test-v0550 + gate-v0550 + ci-wave v0550 config added; awaiting Windows CI + tag/release gate. | local MinGW compile exit 0; word audit OK; UAT/code-signing pending |

| 2027-01-02 | v0.56.0 | READY FOR CI (user asked 3+2): closed the last headless config-write gap (`search add|del`, `snippet add|del` gated with `headless: would ...`, zero INI writes), TypeAndRun-inspired 4-group console menu re-grouping (no ID/dispatch change), `TrackPathUse` hardcoded UA → `STR_PATH_SUGGEST` (EN/RU/UK, STR_LAST=249, kExItems [94]); fixed `gate-v0490.ps1` latent false-positive class (`-ccontains`, tolerant ` author=` manifest regex, type `/plugdebug` before assert, typed-line shot probes + 4b headless evidence); wired optional Authenticode signing into `.github/workflows/build.yml` (Azure Trusted Signing v2.0.0 or SignPath OSS v3, secrets-gated + `signtool verify /pa /v`), awaiting user-side approval/secrets. Local MinGW compile clean, YAML valid; suite test-v0560 + gate-v0560 + ci-wave v0560 added. | local compile exit 0 (166 warnings = HEAD baseline); word law unchanged (11 host words) |

Template for new rows:

```
| YYYY-MM-DD | vX.Y.Z | one-line finding or decision | command / log / API / screenshot |
```
