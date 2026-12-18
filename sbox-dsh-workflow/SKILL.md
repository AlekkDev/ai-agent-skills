---
name: sbox-dsh-workflow
description: Thin glue skill for routing s&box tasks across parallel dsh workers, enforcing the Single-Editor S&box Lock, and gating work on dotnet build plus detached Play-mode verification. Companion to dsh-orchestrator and sbox-ai-dev.
---

# S&box + DSH Workflow (Thin Glue Skill)

This skill connects **`dsh-orchestrator`** (parallel worker dispatch, file ownership, telemetry) with **`sbox-ai-dev`** (engine patterns, API safety, runtime verification). It duplicates neither skill's full text; load both companions for their details.

## 1. Prerequisites

- **`dsh-orchestrator`** installed in `.agents/skills/dsh-orchestrator/` (with `scripts/dsh_tab.ps1` and `scripts/watch_tps.ps1`) and a working `dsh` CLI profile.
- **`sbox-ai-dev`** installed in `.agents/skills/sbox-ai-dev/` (engine patterns and pitfalls).
- An s&box project (`.sbproj`), .NET SDK for `dotnet build`, and `sbox-cli.exe` from the installed s&box Editor.

## 2. Routing S&box Tasks Across Parallel DSH Workers

Apply `dsh-orchestrator`'s Parallel-by-Default, Explicit File Ownership, and 2-Strike Circuit Breaker rules with an s&box-aware split:

- **Split by file ownership, not by feature layer.** A typical wave:
  - **Worker A — C# gameplay/netcode:** owned `Code/Gameplay/**`, `Code/Networking/**` (components, `[Sync]`, `[Rpc.Host]`/`[Rpc.Broadcast]`).
  - **Worker B — Razor/SCSS UI:** owned `Code/UI/**`, `UI/**` (`.razor`, `.scss`, HUD/modal layout and cursor hygiene).
  - **Worker C — read-only QA / verification:** no owned files, takes the S&box lock only during verification.
- Put the shared contract (component names, `[Sync]` property names, RPC signatures, UI event/state shape) in both prompts so parallel workers do not invent mismatched APIs.
- Keep shared/central files (single interface file, `.sbproj`, project settings, `Input.config`) owned by exactly one worker per wave.
- **Fast Mode** (use the verbatim prefix from `dsh-orchestrator`): mechanical cleanups, `.md`/doc edits, routine read-only QA/diff audits, simple single-file fixes, and verification-only probes.
- **Full Thinking** (omit Fast Mode prefix): new features, C# netcode/networking changes, architecture, complex async/concurrency debugging, and UI/UX design passes.
- Reference `sbox-ai-dev/references/netcode-and-async.md` for netcode tasks and `sbox-ai-dev/references/ui-razor-scss.md` for UI tasks instead of repo-wide searches.

## 3. Single-Editor S&box Lock

- **Maximum one worker** may touch `sbox-cli.exe`, the live Editor, scene/prefab edits, or Play mode at any time. Never run concurrent `sbox-cli.exe` calls.
- Other workers may edit non-overlapping source files or run read-only audits while the lock is held; they must wait before invoking the Editor/CLI.
- Attach to an already-running Editor first; launch a detached `sbox-dev.exe` only when none is running. Use `sbox-ai-dev/references/media-and-editor.md` for the exact launch/probe recipe.
- Stop Play mode before any scene/prefab mutation or `save_scene`; release the lock when the verification worker finishes.

## 4. Final Gate: Build + Detached Play-Mode Verification

Nothing is complete on compile success alone.

1. **Static gate:** run `dotnet build` on the project and require zero errors.
2. **Runtime gate (detached Play-mode):** with the Editor lock held, launch/attach the Editor, start Play mode, and verify live state per `sbox-ai-dev` (`Game.ActiveScene` probe, `read_console` zero errors, `asset_search` with `compileFailedOnly: true` zero failures, screenshots for visual work). Do not run a redundant `dotnet build` immediately before the Play-mode check when the Play-mode launch already compiles.
3. **Cleanup gate:** stop Play mode, confirm no out-of-scope files changed, and delete temporary probe scripts and `.meta` files.
4. Report concrete Pass/Fail evidence per task, then end with `dsh-orchestrator`'s mandatory 3-line Telemetry Block.

## 5. Companion Skills

- **`dsh-orchestrator`** — thin orchestrator rules, worker dispatch scripts, routing/Fast Mode/Full Thinking policy, file ownership contract, review checklist, and telemetry format.
- **`sbox-ai-dev`** — S&box C# netcode/async patterns, Razor/SCSS UI rules, media/editor recipes, and hard-won engine pitfalls.
