# handoff-artifacts-2026-12-21 - TypeBox binary artifacts (NOT a release)

This orphan branch carries the surviving TypeBox binaries from the old build
machine (wiped 2026-11-29) so development can continue on another computer.
It is **not** a product release and is not merged into `main`.

- Latest shipped release: **v0.38.0** (tag/commit `3b73c4b`; assets on GitHub
  Releases, canonical zip `TypeBox-0.38.0-windows-x64.zip`).
- `TypeBox-0.39.0-oracle.exe` is the compiled v0.39.0 "trust" host whose source was
  lost before commit. Use it only as a **behavioural oracle** when re-implementing
  v0.39 per `docs/HANDOFF-2026-12-21.md` on `main`. It was never gated or released.
- See `MANIFEST.md` for sizes, sha256 and provenance.

## Download

Raw URLs (`<file>` = any file in `MANIFEST.md`):

```
https://raw.githubusercontent.com/shevchukdp/TypeBox/handoff-artifacts-2026-12-21/<file>
```

or fetch the branch with git:

```
git fetch origin handoff-artifacts-2026-12-21:handoff-artifacts-2026-12-21
```

Verify sha256 against `MANIFEST.md` / `MANIFEST.sha256` before use.

## Safety when running the oracle or harness

- Always set `TYPEBOX_HEADLESS=1` and `TB_QUIET=1` before launching.
- Work in a fresh scratch directory (copy the exe there); never run from the repo.
- The oracle and `tbtest.exe` are unsigned MinGW builds. If Defender flags them
  (v0.35 once got a `Bearfoos.A!ml` behavioural false positive during mass test
  runs), verify the sha256 above; real releases are built by CI from source.
- Never press Enter on an executable path in tests; use the hygiene probe and props
  only (see `docs/HANDOFF-2026-12-21.md` §2.5).
- `tbtest.exe` commands (v0.39 build): `visible`, `hotkey`, `maintext`, `mainkey`,
  `setmainhex`, `okclick`, `ddrows`, `dragmove`, `dropfiles`, `dd`, `setsearch`,
  `trustlamp`, `dangercheck`, `hygiene`, `hygienerlo`, `trustedit` and older probes
  (31-42 / COPYDATA 38, 39, 41 - list in `docs/HANDOFF-2026-12-21.md` §3).
- Verified 2026-12-21 in a sandbox: `TypeBox 0.39.0 started`, `hygiene` verdicts
  (doubleext/bidi/trusted), `trustedit` + `security: trusted list saved (1 roots)`,
  `trustlamp` (`trust: roots=2 anchor=off`), `dangercheck`
  (`danger: v39 bcd=1 nsh=1 rgim=1 msix=1 evt=1 ben=0`), `--check-i18n` exit 0,
  zero new `cmd`/`notepad` processes.
