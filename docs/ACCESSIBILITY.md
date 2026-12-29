# TypeBox accessibility - screen readers (UIA)

Shipped in **v0.48.0** as the UIA provider prototype (ROADMAP #76 / RI2 #184,
RESEARCH_PLAN §3.1). The drop-down is a painted, owner-drawn window - not a real
list control - so before v0.48 NVDA and Narrator could only read the focused
edit (the typed line). The provider exposes the painted rows to UIA clients.

This document is the **manual** half of the acceptance: CI (`tests/suites/
test-v0480.ps1`, `tests/shot-uia-provider.ps1`) proves the provider's structure
and the headless law with a real UIA client process; a human with real ears
still has to confirm the reader experience on a desktop. Run this checklist
once per release that touches `src/main.cpp`'s UIA section.

## What the provider exposes (GUI mode only)

| Element | ControlType | What a reader gets |
|---|---|---|
| Console window root | Window (50032) | `Name` = the typed line; while the drop-down is open, the rows appear as its children |
| Drop-down window root (`TypeBoxDropDown`) | List (50008) | the row list |
| Each row | ListItem (50007) | `Name` = the row text, `IsSelected`, on-screen `BoundingRectangle`, **Invoke** pattern (data rows), **SelectionItem** pattern (data rows) |

- Invoke posts `WM_APP+43` back to the window thread: same path as Enter on the
  row (runs the row). Select posts `WM_APP+44`: moves the highlight, runs
  nothing.
- Section-header rows (the `favs` board) carry **no** patterns by design.
- Every provider read goes through a critical-section-protected snapshot, so a
  racing client can never touch live list memory.

## Known limits (decision-gate facts, honest list)

1. **Focus never moves to the drop-down.** The dd window keeps
   `WS_EX_NOACTIVATE` (by design - the edit keeps the caret), so a screen
   reader keeps reading the focused edit unless the reader is explicitly
   navigated into the drop-down's tree. Announce-on-open rides on
   `StructureChanged`/`PropertyChanged` events raised from `DdUiaSync()` - a
   best-effort nudge, **not** a guarantee that NVDA/Narrator speaks the first
   row unprompted. §3.1's "announce the first row on open" is exactly what
   this checklist must verify by ear, not assume.
2. **No Text/Value pattern.** Rows are read by `Name` only.
3. **MSAA is untouched.** The provider answers `WM_GETOBJECT` only for
   `UiaRootObjectId`; the old MSAA behaviour falls through to `DefWindowProc`
   exactly as before.
4. **Headless law (§3.1):** under `TYPEBOX_HEADLESS=1` the provider never
   exists - `WM_GETOBJECT` is not answered and the Invoke path logs
   `uia invoke: would run row N` and runs nothing. A screen reader on a
   headless box sees only the default window provider.

## Preparation (same seeding as the suite)

1. Build the host (`build/TypeBox.exe` + the 24-plugin `Plugins/` roster).
2. Make a scratch box: copy `build/` to a temp dir and write `TypeBox.ini`
   (UTF-16LE+BOM) with two aliases sharing a prefix:

   ```ini
   [UI]
   Language=en
   [Aliases]
   nihon 日本語 = notepad.exe
   nihome = calc.exe
   ```

3. Start the box **without** `TYPEBOX_HEADLESS` (`TB_QUIET=1` optional).
4. Optional but recommended: set `TYPEBOX_UIA_DBG=1` in the box's
   environment - the host then logs the UIA snapshot truth (`uia root
   main|dd: open= items= sel= hdr=[...]`) at every `WM_GETOBJECT` hand-out,
   which turns most "the reader saw nothing" reports into a log read.

## Structural check (no ears needed)

With **Inspect.exe** (Windows SDK) or **Accessibility Insights for Windows**:

- [ ] Focus the console window: root `Name` = the typed line, ControlType
      Window; while the dd is open its rows are children.
- [ ] The `TypeBoxDropDown` window: root ControlType **List**.
- [ ] Each row: ControlType **ListItem**, `Name` = the row text (the CJK
      alias reads correctly), `IsSelected` false while nothing is selected.
- [ ] A data row exposes **Invoke** and **SelectionItem** patterns; a `favs`
      section header exposes none.
- [ ] Row `BoundingRectangle` matches the painted row (not 0x0, not off-screen).

## NVDA checklist

Keys follow the current NVDA user guide (NVDA key = Insert or CapsLock); the
**outcome** is what the checklist gates on.

- [ ] With NVDA running, open the box and type the prefix (`ni` + the last
      char, the suite's trick): the dd opens. NVDA does not crash, stutter or
      repeat-spam (the provider raised structure/property events).
- [ ] NVDA reads the typed line from the focused edit (unchanged behaviour).
- [ ] Navigate into the drop-down's tree (object navigation): both rows are
      reachable, each read as "list item <name>", the CJK row included.
- [ ] Position/selection: with nothing selected no row reports selected; move
      the highlight with the host's own arrows (`g_ddSel`) and re-read - the
      selected row now reports selected, the other does not.
- [ ] **Invoke by ear:** invoke the `nihome` (calc) row through NVDA's invoke
      command. calc.exe must open - and the box log must show the pick, i.e.
      the Invoke went through `WM_APP+43`, not around it.
- [ ] `nihome`/`nihon` aliases are the safe test targets: Invoke runs them.
      Never test Invoke with a destructive alias.

## Narrator checklist

- [ ] `Win+Ctrl+Enter` starts Narrator; open the box, type the prefix: the dd
      opens, Narrator stays stable.
- [ ] Narrator reads the typed line from the edit.
- [ ] Narrator's window/object navigation reaches the drop-down tree: rows
      read as list items, names intact (CJK included).
- [ ] Invoking the `nihome` row opens calc.exe (Narrator's "invoke/default
      action" command on the row).

## Headless law (re-verify after any UIA change)

- [ ] Start a box with `TYPEBOX_HEADLESS=1`: `tbtest uia` / `tbtest uia dd`
      show the **default** window provider (root Name = the window title,
      never the typed line; dd root Name = `TypeBoxDropDown|...`).
- [ ] `tbtest uia43 0` on the headless box logs `uia invoke: would run row 0`
      and starts nothing (zero-new-PID).

## Debugging aids

- `TYPEBOX_UIA_DBG=1` - snapshot-at-hand-out log lines (see Preparation).
- `tbtest ddrows` - dumps the live rows (`ddrow[i] ...` + `ddrow[dbg]` with
  text/aliases/items/open/sel/hdr) into `TypeBox.log`.
- `tbtest uia` / `uia dd` - a real UIA client read-back (fresh CUIAutomation
  in its own process); `uiselect <n>` / `uainvoke <n>` act on the dd rows
  (`phr=` = pattern-fetch result, `hr=` = action result, `n=` = rows walked).
- `/plugdebug` in the host lists loaded plugins; the UIA provider is host-side
  (no plugin, no command word - the v0.48 word law is unchanged).

## References

- `docs/RESEARCH_PLAN.md` §3.1 - goal, candidate approaches, acceptance,
  decision gate.
- `docs/ROADMAP-50.md` #76 / RI2 #184.
- `docs/screenshots/uia-provider.png` - the wave's evidence composite (real
  dd capture + real UIA read-back + box log).
- `tests/suites/test-v0480.ps1` - the automated half (29 asserts, run twice).
- `src/main.cpp` - the provider section (`DdUiaSnap`/`DdUiaRow`/`DdUiaRoot`/
  `DdUiaAnswer`) and the `WM_APP+43/44` handlers.