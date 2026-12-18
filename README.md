# Portable Agent Skills

Two sanitized, ready-to-use Agent Skills for orchestrating parallel AI coding workflows and developing multiplayer **s&box** games with C#, Razor/SCSS, and the Source 2 editor.

## Included Skills

### 1. [`dsh-orchestrator`](dsh-orchestrator/SKILL.md)
A lightweight orchestration workflow for dispatching parallel headless `dsh` workers while keeping your main agent focused on planning, review, and coordination.
- **What's inside:**
  - `SKILL.md` — Thin Orchestrator rules, OpenKodo-First + fallback routing, Selective Fast Mode prefix, Parallel-by-Default mandate, explicit file ownership, and the 3-line Telemetry Block.
  - `scripts/dsh_tab.ps1` — Launches `dsh` workers in named tabs inside a reusable Windows Terminal window (`dsh-agents`), teeing logs safely.
  - `scripts/watch_tps.ps1` — Live throughput (`tok/s`) and log viewer powered by `dsh-plugin-stats` (`samples.jsonl`).
  - `assets/HANDOFF.template.md`, `assets/IDEAS.template.md` (on-demand only), and `assets/cordis.patch.yml` (sanitized example profile config).

### 2. [`sbox-ai-dev`](sbox-ai-dev/SKILL.md)
Distilled engineering patterns and hard-won gotchas for AI-assisted **s&box** game development.
- **What's inside:**
  - `SKILL.md` — Core workflow overview linking to three focused reference docs.
  - `references/netcode-and-async.md` — Host-authoritative `[Rpc.Host]` → `[Rpc.Broadcast(NetFlags.HostOnly)]` + `[Sync]`, untrusted input validation, `Guid`-keyed per-connection cooldowns (avoiding `SB3002`), `INetworkListener.OnDisconnected` cleanup, and post-`await` `.IsValid()` + stale-request guards.
  - `references/ui-razor-scss.md` — `pointer-events: none` cursor hygiene for passive HUDs, `BuildHash()` render discipline, and modal input/focus safety.
  - `references/media-and-editor.md` — `dotnet build` vs. `sbox-cli --call` Play-mode verification, detached `Invoke-CimMethod` editor launches with exact `.sbproj` paths, single-Editor lock, `.webm` (VP9/VP8) vs. `.mp4`/AV1 playback gotchas, stale first-play frame handling, and async `.srt` subtitle loading.

## Prerequisites

- **For `dsh-orchestrator`:** Windows PowerShell 5.1+ (or PowerShell 7+), `dsh` CLI configured with your preferred provider profile, optional Windows Terminal (`wt.exe`) for tabbed monitoring, and optional `dsh-plugin-stats` for live `tok/s` tracking.
- **For `sbox-ai-dev`:** An s&box project (`.sbproj`), .NET SDK for `dotnet build`, and `sbox-cli.exe` (included with s&box) for live Play-mode verification.

## Installation

Copy either (or both) skill folder into your workspace's `.agents/skills/` directory:

```powershell
# Install dsh-orchestrator
Copy-Item -Recurse -Path ".\dsh-orchestrator" -Destination "<your-repo>\.agents\skills\dsh-orchestrator"

# Install sbox-ai-dev
Copy-Item -Recurse -Path ".\sbox-ai-dev" -Destination "<your-repo>\.agents\skills\sbox-ai-dev"
```

If you use `dsh-orchestrator`, copy `assets/cordis.patch.yml` into your `dsh` profile directory (`$env:USERPROFILE\.dsh\profiles\<profile>\cordis.patch.yml`) and set your API key via the environment variable referenced by `apiKeyEnv` (never commit keys to Git).

## License & Notes

These skills contain **only** generalized workflows, templates, and engine patterns—no private game source code, scene files, or credentials.
