---
name: Cross-Machine Multi-Agent Collaboration
description: Universal skill and operating rule for sharing work, progress and knowledge between independent AI agents and machines through Git - worktree ownership, union-merge conflict resolution, pre-push gates, model dispatch conventions, session-only disk hygiene, and a handoff/teaching framework.
---

# Cross-Machine Multi-Agent Collaboration
*Universal skill & operating rule for sharing work and teaching others across independent AI agents and machines.*

**Skill ID:** `collab-cross-machine`  
**Version:** 1.0 (2026-12-21)  
**Origin:** distilled from a multi-day, multi-machine (Windows x64 ↔ Linux ARM64) development wave — 34 merged PRs in 3 days, 600+ Rust tests, 4 locales (en/ru/uk/de), 6 model endpoints.

---

> **Кратко по-русски.** Единственный канал синхронизации между машинами и агентами — Git-репозиторий: всё знание и прогресс должны быть в коммитах, ветках и документах (`AGENTS.md`, `TASKS.md`, `RESEARCH_PLAN.md`). Работа изолируется через отдельные worktree (`wt-*`). Конфликты решаются union-стратегией (сохраняем обе стороны и **перекомпилируем**). Push — только после гейтов (тесты/линт/отсутствие маркеров). Модели распределяются по надёжности: максимум 2 подагента на модель, на 429 — пауза и смена модели. Удалять можно только созданное текущей сессией (кэши `target/` завершённых веток, логи), каждая чистка фиксируется отчётом. Всё, что не закоммичено и не задокументировано в репозитории, для другой машины не существует.

---

## 1. When to use this skill

Use when **two or more** of these are true:

- Work is split across **machines** (e.g., Windows host + Linux ARM64), each running its own agent instance.
- Several **subagents / models** work in parallel on the same repository.
- An unfinished session must be **handed off** so another agent continues from the exact point.
- A team needs to be **taught** to collaborate this way with minimal collisions.

Do **not** use when a single developer on a single machine works sequentially — plain Git branches are enough.

---

## 2. The One Core Rule

> **Git is the only sync layer.** If it is not committed, pushed and documented in the repository, it does not exist for the other machine or agent.

Consequences:

- No shared memory, no direct session transfer, no network shares, no chat-only decisions.
- Every piece of knowledge (decisions, gotchas, benchmarks, status) lives in files inside the repo.
- Both sides operate on the same `origin`; they never write into each other's working trees.

```
Machine A  ──push/pull──▶  [ GitHub repo = single source of truth ]  ◀──push/pull──  Machine B
```

---

## 3. The Five Universal Patterns

### 3.1 Worktree isolation and ownership

| Rule | Detail |
|---|---|
| One task = one worktree | `wt-<task>` per branch; machine-local path (`C:\temp\opencode\wt-*`, `~/wt-*`) |
| Exclusive ownership | An agent edits only its own worktree; never another agent's files |
| File-scoped scope | Declare the files the agent may touch; no two agents on one file without coordination |
| Never finish dirty | Commit per section; gates pass before push; `git status` clean at handoff |
| Handoff via Git only | The next agent does `git worktree add ~/wt-<task> origin/<branch>` |

### 3.2 Union merge strategy (conflicts)

For text/catalog/i18n files where **both sides added content**:

1. `git merge origin/main` (or `git pull`).
2. `git grep -l "<<<<<<<"` — find conflicted files.
3. Remove the marker lines (`<<<<<<<`, `=======`, `>>>>>>>`) and **keep the content of both sides**.
4. **Re-run the compiler/tests** — this catches an eaten shared closing brace `}`.
5. If compilation fails: restore the markers and re-resolve deliberately.

Anti-patterns: blindly taking one side; pushing with markers left in; skipping the recompile.

```text
# BEFORE (markers)
use crate::{
<<<<<<< HEAD
    GridDragState, QuickAddMode,
=======
    AgendaScope, GridDragState,
>>>>>>> origin/main
};

# AFTER (union: both sides preserved)
use crate::{
    AgendaScope, GridDragState, QuickAddMode,
};
```

### 3.3 Pre-push gate checklist

Run **before every push**; any red → fix locally, never push failing gates.

```bash
cargo test --workspace --locked        # all Rust tests
cargo test -p gcalendar-i18n --locked  # locale parity (de stays complete)
npx vitest run                         # front-end tests
npm run check                          # TypeScript / lint — 0 errors
cargo check --workspace --locked       # compiles cleanly
git grep -q "<<<<<<<" && exit 1        # no merge markers
git status --porcelain                 # clean tree (or only reported session artifacts)
```

Adapt command names to the project; the *discipline* is universal.

### 3.4 Model roster & dispatch convention

Maintain a documented roster ordered by **measured reliability**:

| Tier | Role | Rule |
|---|---|---|
| Primary | reliable (local if possible) | first choice for all real work |
| Fallback | reliable free tier | when primary is busy |
| Sparse | CSS/docs only | max 1 concurrent, have fallback ready |
| Blocklist | degraded / 429-prone | do not use |

Dispatch rules:

- Max **2 concurrent subagents per model**.
- On 429 / timeout: wait 30 s, then retry with the next model in the roster.
- Never saturate all endpoints at once.
- Record reliability findings in the repo (`RESEARCH_PLAN.md`), so both machines benefit.

### 3.5 Disk hygiene — the session-created boundary

- **Default: delete nothing.** Cleanup is opt-in under disk pressure, not routine.
- **May delete only** files/folders **created by the current session** (or its subagents):
  - build caches (`target/`) of worktrees whose branch is already merged/pushed;
  - agent scratch logs (`*_log.txt`, `ui_diff.txt`, etc.);
  - session temp files (`d*_test*.txt`, `*.out` in the shell output dir).
- **Never delete:** repo source, user data, IDE/config files, pre-existing artifacts the session merely *modified* (modified ≠ created).
- Under disk pressure: delete `target/` of **already-merged/pushed** worktrees first — never while work is in flight.
- **Report every deletion** (what, why, size, provenance) in the turn it happens.
- When in doubt — back up instead of deleting.

---

## 4. Sharing knowledge and teaching others

### 4.1 The documentation trio (+ handoff file)

Every repository using this skill should contain:

| File | Content |
|---|---|
| `AGENTS.md` | Architecture, module map, build/cross-compile rules, platform gotchas, conventions, model roster |
| `TASKS.md` | `[x]` done · `[~]` in progress (exact step + blocker) · `[ ]` backlog; release checklist |
| `RESEARCH_PLAN.md` | Benchmarks, open questions, test matrix, findings log (append-only template) |
| `HANDOFF_<TARGET>.md` | Temporary: bootstrap commands, ready-to-paste agent prompt, token-migration checklist |

**Secrets rule:** documents may name **paths and env-var names only** (e.g. `%USERPROFILE%\.config\opencode\opencode.json`) — never token/PAT values.

### 4.2 The handoff recipe

1. Commit and push the doc trio + handoff file on a dedicated branch.
2. Put a **ready-to-paste prompt** inside the handoff file: names the docs to read and the immediate tasks.
3. The receiving agent clones, checks out the handoff branch, reads the docs, recreates worktrees, runs gates, continues.
4. Ongoing sync: after each finding update the docs → commit → push → the other side pulls.

### 4.3 The 3-lesson teaching framework

| Lesson | Core idea | Exercise |
|---|---|---|
| **1. Git is the sync layer** | Not just version control — the *only* inter-agent channel | Two agents on separate branches exchange progress only via push/pull |
| **2. Conflicts are data** | A conflict is two valid additions; merge both | Create a deliberate conflict; apply union strategy; recompile |
| **3. Document to continue** | Undocumented state does not survive a handoff | End a session; another agent continues from committed docs alone |

### 4.4 Onboarding checklist (new machine or agent)

- [ ] Clone repo; enforce LF line endings (`.gitattributes` → `* text=auto eol=lf`); `git config core.autocrlf false`
- [ ] Install toolchain, including cross-compile prerequisites if the target differs from host
- [ ] Copy OpenCode config (paths only; update endpoints/keys out-of-band; never commit secrets)
- [ ] Read `AGENTS.md`, `TASKS.md`, `RESEARCH_PLAN.md`
- [ ] Recreate worktrees: `git worktree add ~/wt-<task> origin/<branch>`
- [ ] Run the full gate suite — must be green before any work
- [ ] Verify `.gitignore` excludes `target/`, `.env*`, `*.pem`, token/secret files, local per-machine configs

---

## 5. Anti-patterns observed in practice

| Anti-pattern | Why it hurts | Do instead |
|---|---|---|
| Pushing with merge markers | Breaks compilation for everyone | Strip markers, **recompile** |
| Editing another agent's worktree | Untracked collisions | Handoff via commit + push |
| Blind `git checkout --theirs` | Loses the other side's additions | Union merge |
| "I'll commit everything at the end" | Dirty tree; total loss if session dies | Commit per section |
| `rm -rf` a whole folder under pressure | Data loss | Delete only session-created caches; report |
| Firing all model dispatches at once | 429 cascade | ≤2 per model, stagger |
| Putting secrets into docs/repo | Leak | Paths/env-var names only |
| Relying on chat memory for handoff | Not available on the other machine | Write it into the repo |
| Duplicate work on same file by 2 agents | Conflict churn | File-scoped ownership + worktree |

---

## 6. Skill mastery checklist

A person/agent masters this skill when they can consistently:

1. Set up and keep updating the documentation trio.
2. Pass all pre-push gates with no regressions.
3. Resolve any conflict via union merge without breaking the build.
4. Dispatch parallel agents within concurrency limits and with fallbacks.
5. Clean disk strictly by the session-created boundary and report every deletion.
6. Onboard a new machine/agent who continues **solely from committed docs**.

---

## 7. Final creed

> Treat the repository as the only synchronization layer. If it is not committed, pushed and documented, it does not exist for anyone else. Isolate with worktrees, preserve both sides on conflicts (then recompile), gate every push, stagger models by reliability, and delete only what this session created — reporting each deletion. The committed docs are the onramp for the next person and the next machine.

---

## Appendix A — Concrete command reference

### A.1 Push / pull with a PAT (no `gh` CLI)

```powershell
$t = $env:GH_PAT
git -c credential.helper= push "https://${t}@github.com/<owner>/<repo>.git" <branch>
git fetch "https://${t}@github.com/<owner>/<repo>.git" main:refs/remotes/origin/main
```

### A.2 Open a PR and merge via REST

```powershell
$h = @{ Authorization = "token ${t}"; "User-Agent" = "agent" }
# create PR
Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/<owner>/<repo>/pulls" `
  -Headers $h -ContentType "application/json" `
  -Body (@{ head = "<branch>"; base = "main"; title = "..."; body = "..." } | ConvertTo-Json)

# merge (after CI is green)
Invoke-RestMethod -Method Put -Uri "https://api.github.com/repos/<owner>/<repo>/pulls/<n>/merge" `
  -Headers $h -ContentType "application/json" -Body '{"merge_method":"merge"}'

# CI status
Invoke-RestMethod -Uri "https://api.github.com/repos/<owner>/<repo>/actions/runs?per_page=15" -Headers $h
```

### A.3 Cascade main into every in-flight worktree

```powershell
foreach ($d in @("wt-a","wt-b","wt-c")) {
  git -C "C:\temp\opencode\$d" fetch "https://${t}@github.com/<owner>/<repo>.git" main:refs/remotes/origin/main
  git -C "C:\temp\opencode\$d" merge origin/main -m "$d: merge main post-<prev>"
  git -C "C:\temp\opencode\$d" grep -l "<<<<<<<"   # fix markers if any
}
```

### A.4 Session-only disk cleanup (PowerShell)

```powershell
$targets = "wt-a","wt-b"   # only merged/pushed worktrees
foreach ($d in $targets) {
  $p = "C:\temp\opencode\$d\target"
  if (Test-Path $p) { Remove-Item $p -Recurse -Force }
}
Get-PSDrive C | Select-Object Free   # report freed space
```

---

## Appendix B — Case-study evidence (gcalendar, Dec 2026)

- **Throughput:** 34 merged PRs in 3 days; ~100 commits; ~9,000+ net LOC added; all CI runs green (~3 min each).
- **Quality:** 600+ Rust tests across the workspace, `0 failed`; vitest 104–105/105; `npm run check` 0 errors / 0 warnings; i18n 4 locales, `de` complete.
- **Union merge pitfall realised 3×:** marker-strip ate a shared closing `}` — caught every time by the mandatory recompile.
- **Disk crisis:** C: dropped to 0 bytes (ENOSPC) mid-wave → freed ~30 GB by deleting only `target/` of merged/pushed worktrees + session logs; no repo or user file was touched.
- **Model reliability learned:** local DeepSeek endpoint 100% reliable; free-tier ~95%; a local Qwen ~70%; two endpoints 429-prone; one degraded (2× timeouts) → blocklisted. Rule "≤2 per model, wait 30 s, switch" kept error rate near zero.
- **Handoff:** 4 committed docs (AGENTS/TASKS/HANDOFF/RESEARCH_PLAN) + 12 recreated worktrees let a second machine continue without any session transfer.

---

*This document is self-contained and portable to any repository or team. Built to be copied, taught and improved — append your own findings to the case-study appendix.*
