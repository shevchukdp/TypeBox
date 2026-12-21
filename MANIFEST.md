# Artifact manifest - handoff-artifacts-2026-12-21

Collected from the old build machine on 2026-12-21 before cleanup. All paths on
the old machine were under `C:\temp\opencode\`. Verify sha256 before use.

| File | Bytes | SHA-256 | Provenance / notes |
|---|---:|---|---|
| `TypeBox-0.39.0-oracle.exe` | 3,572,711 | `2ab253c280ca68eab640167eab7d3672f61dba34d115d470bc9a971625663cc9` | `typebox\build\TypeBox.exe`, built 2026-11-21 20:57 (identical copy at `build-test390\TypeBox.exe`). v0.39.0 host, source lost before commit. Verified oracle 2026-12-21. |
| `TypeBox-0.38.0-release.exe` | 1,112,064 | `6575cac840484901be37ae1dacb02b4c414b31247f4a1d1bd530ef13d08cfc27` | `TypeBox-releases\v0.38.0\run\TypeBox\TypeBox.exe`; identical to the exe inside the official v0.38.0 release zip. |
| `tbtest.exe` | 171,078 | `7b9015ce511886cb7f7362625e020c2489b73f6b6abadbff16bf5f319894b296` | v0.39 test harness, built 2026-11-21 21:09; contains `hygiene`, `hygienerlo`, `trustedit`, `trustlamp`, `dangercheck` probes. Source lost. |
| `shot.exe` | 83,988 | `e98ea73e5d819882dab67ce02e3570fb9de1cf29f83bf2ff8bcf8d959b2fff7d` | window screenshot helper (PrintWindow), 2026-11-17. Source lost. |
| `cbprobe.exe` | 80,590 | `0044b55a671adc3deb83e63f462a660dfa2515d0cf9b1d92b7ba301c415641a8` | clipboard probe helper, 2026-11-16. Source lost. |
| `typepad.exe` | 83,293 | `a3e5e3a7df5a9a797a5cbc43344c1f09317133acf32627af5f8d493bcf9f3f6f` | typing helper, 2026-11-21. Source lost. |
| `cbget.exe` | 81,118 | `a693050f8f566561930b254bd32dd0d0d181b8ee8ce0c0e92d9642b544e1ada9` | clipboard get helper, 2026-11-17. Source lost. |
| `cbset.exe` | 80,613 | `2729fbe0e550d71d2537acfc65f895aceb737bdc849b196b918916c953deb4ab` | clipboard set helper, 2026-11-16. Source lost. |
| `findwin.exe` | 78,100 | `c8b6459761ade69bc970e7844caaab5ade8cd5e16808749d68f9219b3272c20f` | window-finder helper, 2026-11-16. Source lost. |
| `findwin3.exe` | 78,952 | `9e11273e605b875c995272173ab3daf69e189eeec471ca5bd81afd6b44020c7f` | window-finder helper, 2026-11-16. Source lost. |

Notes:

- All binaries are unsigned MinGW-w64 x64 builds from the old machine.
- Nothing else survived the 2026-11-29 wipe: the v0.39 source diff, `tbtest.c`,
  `test-v0390.ps1`, `gate-v0390.ps1`, `shot-v0390.ps1`, docs drafts and local
  release archives are gone; `opencode.db` has no session parts for 2026-11-21.
- The v0.38.0 release zip with host + 19 plugins + docs is the canonical release
  asset on the GitHub Releases page (not on this branch).
