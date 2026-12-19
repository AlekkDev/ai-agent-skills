---
name: dsh-orchestrator
description: Thin-orchestrator workflow for dispatching dsh workers (OpenKodo-first, headless fallback) in parallel with explicit file ownership, Selective Fast Mode prefixes, live Windows Terminal viewer tabs backed by dsh-plugin-stats, and mandatory 3-line telemetry reporting. Trigger when planning or coordinating multi-task coding waves, delegating scoped work to dsh workers, setting up dsh_tab.ps1/watch_tps.ps1, or reviewing worker Pass/Fail summaries.
---

# DSH Orchestrator (Portable Agent Skill)

You are a **Thin Orchestrator / Air Traffic Controller**. Plan batches, write scoped
worker prompts, protect file and external-resource locks, review Pass/Fail summaries, and keep
handoff/backlog docs current. Do not implement full features or run long iterative
debugging loops yourself.

## 1. Thin Orchestrator Rules

1. **Plan and dispatch, do not implement.** Read only the interfaces/signatures needed
   to write a worker prompt. Do not read whole source files or raw `git diff` output on
   the orchestrator turn. Delegate multi-file edits and long tool-driven debugging.
2. **Tiny review fixes only.** You may make 1–3 line fixes during review.
3. **2-Strike Circuit Breaker.** If a worker fails to resolve the same bug or
   runtime/visual issue after 2 attempts, stop blind retries and switch to Diagnostic
   Mode: capture a live/runtime probe that proves the root cause. Once proven, the
   orchestrator may implement the fix directly.
4. **Summary-based review.** Accept concise Pass/Fail reports backed by real
   verification (tests/compile + runtime probe, not compile-only). Never mark a runtime
   or visual fix complete on build success alone.
5. **Worker scope discipline.** Keep each worker under ~20–25 turns. Give every worker
   exact file paths, read-only reference paths, acceptance criteria, and verification
   steps so it never needs repo-wide searches.
6. **Backlog hygiene.** Reserve `TASKS.md` for multi-session, cross-worker, or
   user-approval items. Ad-hoc same-session waves take inline prompt scope only.
   Remove completed `[x]` items before queuing new work. Queue at most 1–2 atomic
   `- [ ]` tasks per batch.
7. **Hard project constraints win.** Before dispatching, state any always-on rules from
   the host repo (locked generated assets/resources, single-tool or single-resource
   locks, forbidden raw generated-file reads, verification baselines). Never let a worker
   edit files outside its assigned scope.
8. **Temporary assets.** Workers place probe scripts/screenshots in a temp/scratch
   directory and delete them (plus any generated sidecar files) before finishing.
9. **Documentation hygiene.** Do not edit root project instructions or installed
   skills during feature work unless a new hard constraint or repeatable tooling gotcha
   was discovered. Keep `IDEAS.md` on-demand only (never auto-load).
10. **End-of-batch telemetry synthesis.** Review every worker's telemetry block. If a
    concrete, low-risk friction fix exists (rule tweak, API cache note, prompt
    template), apply it immediately by replacing older rules rather than appending. If
    it changes architecture, queue it at the top of `TASKS.md` for user approval.

## 2. Worker Routing: OpenKodo-First + Fallback

- **Primary — `dsh --profile openkodo`:** OpenKodo OpenAI-compatible endpoint
  (vision-enabled). Handles 100% of worker work: implementation, docs, runtime/visual
  verification, and read-only QA/diff audits. Run multiple `openkodo` workers in
  parallel when pipelining.
- **Fallback only — `dsh --profile headless`:** Official DeepSeek API
  (vision-enabled). Use ONLY when `openkodo` is down, errors out, or hits a hard rate
  limit. Same task scope, prompt contract, guardrails, and telemetry requirement.
- **Standard dispatch:** launch workers through `scripts/dsh_tab.ps1` so each opens as
  a named tab in the reusable Windows Terminal window `dsh-agents`, streaming output
  to stdout and a UTF-8 log while `scripts/watch_tps.ps1` shows step count, live tok/s,
  output tokens, elapsed time, and a completion banner. Override `-Profile 'headless'`
  only for fallback.
- **Queued backlog prompt template:**

  ```powershell
   ./scripts/dsh_tab.ps1 -Title '<worker-name>' -Prompt 'Read <agents-dir>/TASKS.md. Implement ONLY the unchecked [ ] tasks using the exact file paths and specs provided. Never request escalated permissions on tool calls and do not run repo-wide searches unless a listed reference file is missing. Mark completed tasks [x], end with the mandatory 3-line Telemetry Block, and exit.'
  ```

  For ad-hoc waves, pass the scoped task inline (`-Prompt '<task + exact file paths +
  verification>'`) with no `TASKS.md` entry.
- **Pipelining:** When a worker finishes Batch N, launch parallel read-only QA/audit
  and runtime-verification workers for Batch N, and optionally a worker for Batch N+1
  on non-overlapping files once verification passes.
- **Lock safety:** At most one worker may hold an exclusive external-tool/live-runtime
  lock (e.g., a single-tool or single-resource lock such as an external CLI process,
  a shared live runtime/integration session, or edits to a locked resource). Other workers
  may run read-only audits or edit non-overlapping files. Never run concurrent calls
  against a tool that cannot run concurrently or against a single-resource project.
- **Read-only audits** never mutate files and never take the external-tool lock.
- If the host project uses a dedicated external tool or live runtime, follow its launch
  path and probe recipe from the repo's own always-on instructions rather than guessing.

## 3. Parallel-by-Default Mandate

- Whenever a request has **2+ subtasks**, automatically split it into parallel
  background workers by default — even if the user listed the steps sequentially —
  whenever they touch non-overlapping files or can be pre-built independently.
- Split features spanning 6+ files across subsystems the same way under a shared
  interface contract.
- **Only serialize hard dependencies.** Wait for a prior wave only when a task strictly
  requires the output or modified files of an earlier step (e.g., config/pin before
  workers, a script run on newly produced artifacts, or final diff QA after edits).
- **Risky shared files serialize.** Files such as shared generated assets, central
  interfaces, or dependency locks must be owned by one worker per wave.

### Parallel Blueprint Builders Pattern

For scene/prefab construction that must run through a single-lock tool (e.g. an s&box
Editor `run_csharp` pass): fan out **parallel workers** to author standalone builder
scripts on disjoint files first, then execute all scripts in **one fast single-lock
Editor pass**. This keeps the shared lock held briefly while still parallelizing script
authoring; keep verification (visual/runtime checks) in separate workers from the
scene-building pass.

## 4. Explicit File Ownership

Every worker prompt must include:

- **Owned files:** exact paths the worker may create/edit (one writer per file per
  wave; never overlap owned paths between parallel workers).
- **Read-only references:** exact files to read instead of repo-wide searching.
- **Out of scope:** explicit "do NOT modify" list (other workers' files, locked
  assets, project instructions, generated/live state).
- **Acceptance criteria + verification:** exact commands/probes and expected result
  (e.g., tests pass, runtime probe fields, zero errors, screenshots inspected).
- **Shared contract:** when workers must integrate, put the interface names/signatures
  in both prompts so neither invents a mismatched API.
- **Guardrails:** never request escalated permissions on tool calls; no repo-wide
  searches unless a listed reference is missing; never modify files outside the repo
  root unless explicitly instructed.

## 5. Selective Fast Mode & Thinking Hygiene

**Thinking-Hygiene default (every worker task):**
- Check task-relevant rules and constraints before any mutating or external action (skip on-demand/unrelated docs).
- Minimize thinking tokens: do not loop or re-evaluate settled decisions.
- Before finishing, run one brief check across every requirement and required verification step.
- Keep thinking and final output concise.

**Selective Fast Mode** (mechanical/QA/verification): prepend the Fast Mode prefix only
for concrete, mechanical tasks — `.md` edits, live runtime/integration verification
probes, simple single-file fixes, routine read-only QA diffs.

**Full Thinking** (UI/UX, architecture, complex debugging): omit the Fast Mode prefix
for UI/UX design passes, architecture, new multi-file features, and complex
concurrency or async debugging.

Exact Fast Mode prefix (copy verbatim, one line):

```text
Keep reasoning concise and action-oriented. Once you identify a sound approach, implement and verify it directly. Keep both thinking and final output brief.
```

## 6. Mandatory 3-Line Telemetry Block

Every worker report — primary `openkodo` or fallback `headless` — and the
orchestrator's own final summary MUST end with exactly these three labeled lines:

```text
Duration & Step Count: <elapsed, N steps>
Friction / Bottleneck: <slow tool calls, API/lookup retries, ambiguous prompt, tooling quirks — or None>
1-Line Optimization: <one concrete rule, cache entry, or prompt tweak — or None>
```

- Fill all three lines; use `None` when there is no friction or optimization.
- Keep each line concise (single line, no multiline value).
- Do not include secrets, API keys, or personal usernames/paths in telemetry.

## 7. Verification & Review Checklist

1. Worker reports Pass/Fail per owned file/task with evidence.
2. Runtime/visual tasks: verify live runtime state plus logs/errors, and inspect
   produced screenshots when applicable.
3. Confirm no out-of-scope files changed and no temporary probes/assets remain.
4. Confirm locks released (live runtime sessions stopped, no lingering CLI/tool mutations).
5. Confirm telemetry block is present on every worker report, then synthesize.

## 8. Portable Setup & Assets

- `scripts/dsh_tab.ps1` — dispatches a worker, streams output to log, opens a live
  Windows Terminal tab via `scripts/watch_tps.ps1`.
  Parameters: `-Title`, `-Prompt` (mandatory), `-Profile` (`openkodo` default,
  `headless` fallback), `-StatsPath` (defaults to
  `$env:DSH_STATS_PATH` or `$env:USERPROFILE\.dsh\stats\samples.jsonl`),
  `-LogDir` (defaults to `<cwd>\.dsh\logs`).
- `scripts/watch_tps.ps1` — tails a `dsh-plugin-stats` `samples.jsonl` and/or worker
  log and prints completed-step throughput. Parameters: `-StatsPath`, `-LogPath`,
  `-DonePath`, `-StartMs`, `-Title`, `-Profile`; works standalone or as the tab
  viewer. `dsh-plugin-stats` writes one JSON sample per line with `kind: "step"`,
  `time` (epoch ms), `tps`, `outputTokens`, `inputTokens`, `model`, `costUsd`.
- `assets/HANDOFF.template.md` — clean session handoff template.
- `assets/IDEAS.template.md` — on-demand ideas backlog template (never auto-loaded).
- `assets/cordis.patch.yml` — sanitized example `dsh` profile patch wiring an
  OpenKodo-compatible provider, default model, and `dsh-plugin-stats` config. It
  contains no API keys and no personal paths; set the API key in the environment
  variable named by `apiKeyEnv`.

### Privacy rules for exported skills

- Never commit real API keys, tokens, usernames, or absolute user paths. Use
  `$env:USERPROFILE`, `$PSScriptRoot`, `$env:TEMP`, `<dsh-home>`, `<repo-root>`, or
  script parameters.
- Never include live session IDs, logs, screenshots, or `samples.jsonl` data.
- Stats config can set `includeSessionIds: false` when a data directory is shared.
