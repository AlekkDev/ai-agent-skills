# Portable Agent Skills

Four sanitized, ready-to-use Agent Skills for orchestrating parallel AI coding workflows, developing multiplayer **s&box** games (C#, Razor/SCSS, Source 2 editor), and combining the two safely.

## Included Skills

| Skill | Who it's for | What's inside | Install into `.agents/skills/` |
| --- | --- | --- | --- |
| [`dsh-orchestrator`](dsh-orchestrator/SKILL.md) | Agent leads coordinating multi-worker coding waves | Thin Orchestrator rules, OpenKodo-first + fallback routing, Selective Fast Mode, Parallel-by-Default, explicit file ownership, `scripts/dsh_tab.ps1`, `scripts/watch_tps.ps1`, `assets/` templates and sanitized profile patch, 3-line Telemetry Block | `Copy-Item -Recurse ".\dsh-orchestrator" "<repo>\.agents\skills\dsh-orchestrator"` |
| [`sbox-ai-dev`](sbox-ai-dev/SKILL.md) | Developers and AI agents building or reviewing s&box gameplay, UI, media, or editor tooling | Core s&box C# rules and pitfalls plus `references/netcode-and-async.md`, `references/ui-razor-scss.md`, `references/media-and-editor.md` | `Copy-Item -Recurse ".\sbox-ai-dev" "<repo>\.agents\skills\sbox-ai-dev"` |
| [`sbox-devkit`](sbox-devkit/SKILL.md) | Developers and AI agents needing a full s&box development reference | 4 production pattern guides (netcode/async, UI Razor/SCSS, editor verification, media playback) plus a 17-file engine API encyclopedia, core rules, and s&box 26.12.18 API drift notes | `Copy-Item -Recurse ".\sbox-devkit" "<repo>\.agents\skills\sbox-devkit"` |
| [`sbox-dsh-workflow`](sbox-dsh-workflow/SKILL.md) | Agent leads running parallel `dsh` workers on an s&box project | Thin glue: task routing across C# netcode vs Razor/SCSS UI workers, Fast Mode vs Full Thinking split, Single-Editor S&box Lock, `dotnet build` + detached Play-mode final gate, companion-skill prerequisites | `Copy-Item -Recurse ".\sbox-dsh-workflow" "<repo>\.agents\skills\sbox-dsh-workflow"` |

## Prerequisites

- **For `dsh-orchestrator`:** Windows PowerShell 5.1+ (or PowerShell 7+), `dsh` CLI configured with your preferred provider profile, optional Windows Terminal (`wt.exe`) for tabbed monitoring, and optional `dsh-plugin-stats` for live `tok/s` tracking.
- **For `sbox-ai-dev`:** An s&box project (`.sbproj`), .NET SDK for `dotnet build`, and `sbox-cli.exe` (included with s&box) for live Play-mode verification.
- **For `sbox-dsh-workflow`:** Both companion skills above installed in `.agents/skills/` plus the prerequisites they need.

If you use `dsh-orchestrator`, copy `assets/cordis.patch.yml` into your `dsh` profile directory (`$env:USERPROFILE\.dsh\profiles\<profile>\cordis.patch.yml`) and set your API key via the environment variable referenced by `apiKeyEnv` (never commit keys to Git).

## License & Notes

These skills contain **only** generalized workflows, templates, and engine patterns—no private game source code, scene files, or credentials.

- **Attribution:** `sbox-devkit` engine references are derived from the MIT-licensed [fobiat/sbox-skill](https://github.com/fobiat/sbox-skill) by Kyle Tarff (fobiat); see `sbox-devkit/THIRD_PARTY_LICENSE.txt` for the full license and Facepunch Studios attribution.
- **Sanitization note:** Two minor lines in `sbox-devkit/references/engine/14_VERIFICATION.md` (lines 40 and 42) were sanitized to generic wording with no functional change.
