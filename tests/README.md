# tests/ - the TypeBox QA stand

Rebuilt 2026-12-22 after the 2026-11-29 workspace wipe (the originals lived
only in `C:\temp\opencode`; see `docs/HANDOFF-2026-12-21.md` S1.2/S3).
Everything here runs on a Windows box (CI `windows-latest` or the local
MinGW/MSVC machine), headless, in a scratch box.

## Layout

```
tests/
  harness/tbtest.c        one-command-per-run probe harness (restored from the
                          surviving tbtest.exe behavioral reference)
  lib/common.ps1          shared helpers: scratch box, headless start/stop,
                          log read/clear, assert counters, PID guard
  suites/test-v0390.ps1   v0.39.0 "trust" wave suite - 35 asserts (HANDOFF S2.5)
  gate/gate-v0390.ps1     release-bytes gate: version pin + roster + carried
                          laws + the wave suite on downloaded bytes
  suites/test-v0400.ps1    v0.40.0 "cron" wave suite - 20 asserts
  gate/gate-v0400.ps1      release-bytes gate: version pin + roster 20 + manifest +
                          carried laws + the wave suite on downloaded bytes
  suites/test-v0410.ps1    v0.41.0 "httpcode" wave suite - 18 asserts
  gate/gate-v0410.ps1      release-bytes gate: version pin + roster 21 + manifest +
                          carried laws + the wave suite on downloaded bytes
  suites/test-v0420.ps1    v0.42.0 "cleantemp" wave suite - 20 asserts (confirm+headless wipe)
  gate/gate-v0420.ps1      release-bytes gate: version pin + roster 22 + manifest +
                          carried laws + the wave suite on downloaded bytes
  suites/test-v0430.ps1    v0.43.0 "du" wave suite - 21 asserts (totals/top-N/quoted paths/validation)
  gate/gate-v0430.ps1      release-bytes gate: version pin + roster 23 + manifest +
                          carried laws + the wave suite on downloaded bytes
  suites/test-v0440.ps1    v0.44.0 "port" wave suite - 30 asserts (loopback listener lookup/confirm/headless kill/validation)
  gate/gate-v0440.ps1      release-bytes gate: version pin + roster 24 + manifest +
                          carried laws + the wave suite on downloaded bytes
  suites/test-v0450.ps1    v0.45.0 "aliases browse" wave suite - delegates to
                          test-aliases-browse.ps1 (the wave adds no command word)
  gate/gate-v0450.ps1      release-bytes gate: version pin + roster 24 (no new dll) +
                          browse probe (picked line + Action filled) + carried laws +
                          the wave suite on downloaded bytes
  suites/test-v0460.ps1    v0.46.0 "lang-console" wave suite - 19 asserts in 4 phases
                          (console RU while settings stay EN; full-inherit RU;
                          unknown-code EN fallback + log-once line; explicit
                          ru-on-ru); RU literals from UTF-16 units, RU maintext
                          via a UTF-8 .NET redirect (PS 5.1 console codepage)
  gate/gate-v0460.ps1      release-bytes gate: version pin + roster 24 (no new dll,
                          five sidecar manifests) + carried laws + unknown-code
                          log-once probe on the downloaded bytes + the wave suite
  suites/test-v0470.ps1    v0.47.0 "font-cascade" wave suite - 25 asserts in 4 phases
                          (installed-faces roster log + CJK alias row + row geometry;
                          off-phase exact-old-behavior with no cascade log;
                          missing-face named-once + no crash; /reread picks up an
                          edited roster); CJK literals from UTF-16 units, box INI
                          written UTF-16LE+BOM so GetPrivateProfile* reads it
  gate/gate-v0470.ps1      release-bytes gate: version pin + roster 24 (no new dll,
                          five sidecar manifests) + carried laws + cascade roster
                          and missing-face probes on the downloaded bytes + the
                          wave suite (probe boxes run after the main box stops -
                          v0.46 L12 GLOBAL single-instance mutex lesson)
  suites/test-aliases-browse.ps1
                          Settings > Aliases Browse button - RU/EN labels, headless
                          TYPEBOX_BROWSE_PATH injection into Action, INI writeback,
                          invalid-path rejection, suppressed dialog without env
  ../tests/shot-wave.ps1   generic two-panel composite shot (PrintWindow capture
                          + read-back answer + log evidence)
  ../tests/shot-aliases-browse.ps1
                          v0.45 composite: Settings > Aliases capture with the
                          probe-filled Action edit + real log evidence (no plugin
                          word in this wave, so shot-wave does not apply)
  ../tests/shot-lang-console.ps1
                          v0.46 composite: headless console PrintWindow capture
                          (RU /help answer under Console=ru) + read-back answer
                          + log evidence (unknown-code log-once, EN /help
                          suppression line, plugdebug roster line)
  ../tests/shot-font-cascade.ps1
                          v0.47 composite: headless drop-down PrintWindow capture
                          (CJK alias row across [Font] Cascade= faces) + ddrows
                          readback + log evidence (cascade roster line, ddrow
                          line with rowh, plugdebug roster line)
  ../tools/ci-wave.ps1     CI wave gate invoked from CMake wave_qa target (suite x2,
                          regression, shot; commits PNG on main pushes)
  regress/regress.ps1     v0.17.0...v0.38.0 carried-contract regression on the
                          final exe (the per-version suites themselves are lost;
                          the contracts they protected are re-run, the documented
                          baseline of the lost suites is printed as INFO)
```

## Build the harness

Same toolchains as the host:

```
MinGW-w64:  x86_64-w64-mingw32-gcc -O2 -o tbtest.exe tests\harness\tbtest.c -luser32
MSVC:       cl /O2 /Fe:tbtest.exe tests\harness\tbtest.c user32.lib
```

Place the binary at `tests\harness\tbtest.exe` (the scripts default to that
path; `-TbTest` overrides).

## Run

```
powershell -ExecutionPolicy Bypass -File tests\suites\test-v0440.ps1 [-ExeDir build]
powershell -ExecutionPolicy Bypass -File tests\regress\regress.ps1   [-ExeDir build]
powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0440.ps1   -ReleaseDir <extracted zip>
# gate-v0390.ps1 dispatches newer tags to gate-vNNNN by startup-log version
```

Release law: the wave suite runs TWICE (green 35/35 twice), regression runs on
the FINAL exe, the gate runs on the DOWNLOADED release bytes.

## Inviolable laws (encoded in the scripts)

- every host run is `TYPEBOX_HEADLESS=1` + `TB_QUIET=1`, in a scratch box
  under `%TEMP%`; one GUI run at a time (tbtest finds windows by class,
  system-wide - the scripts refuse to start if any `TypeBoxMain` exists);
- probes never launch real programs: the zero-new-PID guard watches
  `cmd`/`notepad`; a trusted executable is NEVER Enter-tested (ShellExecute
  law) - gate-off paths are proven via timer `would run` instead;
- the suite only ever stops the instance IT started;
- logs are read with `-Encoding UTF8` and cleared before no-chatter asserts;
- `.ps1` files stay pure ASCII: Windows PowerShell 5.1 reads non-BOM files as
  ANSI, so any Cyrillic would need a UTF-8 BOM. Localized strings are matched
  by locale-neutral fragments instead (e.g. the off-law answer matches
  `[headless]` + `HKCU Run`, which both the en and ru strings contain).

## Contracts the stand verifies

- dd-title: `TypeBoxDropDown|count|sel|top|row...` (+ `|s=N` headless). The
  title only syncs while the console is VISIBLE (`DdUpdate` early-returns on
  `!g_visible` -> `DdClose`), and Enter hides the console unless the line was
  an internal answer or plugin output - a suite that asserts dd after an Enter
  must re-summon first (tbtest `hotkey` probe, idempotent via `visible`);
- headless dialogs: `[headless] dialog suppressed: [<title>] <body>` (titles
  use an em-dash; regexes match it with `.`);
- `/plugdebug`: `plugdebug: N | <key> ok <hits>/<avg>ms et <et>/<etavg>ms c<n>`
  (ET fields appended only; the log keeps the full roster);
- `/checkconfig`: prefix `checkconfig: ini ...` (append-only tail OK), v0.39
  tail ` | trusted %d (%d missing, %d broad) | hygiene %s`;
- headless laws: power commands, WOL, scheduled timers, registry writes never
  execute (`would run/send/write ...` answers only); drags log `would drag:`;
  a fresh headless box writes no `TypeBox.ini`;
- v0.39 probes: `WM_COPYDATA` dwData 38 `setsearch`, 39 `hygiene`,
  41 `trustedit`; `WM_APP` 31 dpichg, 32 fontinfo, 33 dropfiles, 34 dragself,
  35 ddrows, 36 obstate/obconfetti, 37 open settings, 39 followlog, 40 dwmtint,
  41 trustlamp, 42 dangercheck;
- harness commands: `visible`, `hotkey`, `killlast`, `setfg`, `settings`,
  `ctx`, `ddmove`, `dd`, `dropfiles`, `dragself`, `dragrow`, `ddrows`,
  `dragmove`, `clickrow`, `obstate`, `obconfetti`, `setsearch`, `followlog`,
  `dwmtint`, `hygiene`, `hygienerlo`, `trustedit`, `trustlamp`, `dangercheck`,
  `setmain`, `setmainhex`, `mainhome`, `maintext`, `mainkey`, `okclick`,
  `settextid`, `clickid`, `gettextid`, `dpichg`, `fontinfo`, `rect`.

## Note on the legacy command surface

The lost `tbtest.exe` reference carries 89 dispatch commands; the suites that
used the extra ones (menu/dlgclick/note/plugins/pad/... families) are lost with
it. The restored harness above implements the full S3 contract surface plus
the support commands the rebuilt suites need - verified string-for-string
against the reference binary. If a future wave needs a legacy command again,
restore it from the same reference (`handoff-artifacts-2026-12-21` branch,
`tbtest.exe`, sha256 in that branch's MANIFEST.md) - the disassembly notes are
no longer needed, the binary itself is the spec.
