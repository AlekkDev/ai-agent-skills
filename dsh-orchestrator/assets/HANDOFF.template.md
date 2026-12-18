# Session Handoff — <project-name>

> Clean template. Copy to your project's handoff location (e.g. `<agents-dir>/HANDOFF.md`).
> Keep it concise: current state, constraints, verification baseline, next up.

## Tooling & Workflow

- **Project entry:** `<path/to/project>` (entry point / primary command: `<...>`).
- **Orchestrator:** `<profile/rules file>` defines Thin Orchestrator / worker dispatch
  and file-ownership rules. Do not duplicate that boilerplate here.
- **Ground truth:** `<always-on instructions file>` holds hard constraints. On-demand
  docs: `<docs paths>`.
- **Worker dispatch:** `scripts/dsh_tab.ps1` (OpenKodo-first; `headless` fallback).
- **Lock safety:** `<single-tool / single-resource / single-writer locks>`.

## Current Working State

### <Subsystem A>
- <Implemented behavior, key classes/files, notable constraints.>
- <Known limitations or follow-ups.>

### <Subsystem B>
- <Implemented behavior, key classes/files, notable constraints.>

### Concurrency / Integration (if applicable)
- **Coordination model:** `<locking/queue pattern>`.
- **Verification baseline:** `<tests/compile/live runtime or integration probe results>`.

### Active Batch
- `none` / `<batch id and linked tasks>`.

## Key Active Files & Paths

- **<Subsystem A>:** `<paths>`
- **<Subsystem B>:** `<paths>`
- **Config/Resources:** `<paths>`

## Next Up

- <Next concrete task or "Awaiting user direction".>
