---
name: sbox-ai-dev
description: "Distilled, build-verified S&box patterns for host-authoritative C# netcode and async safety, pointer-safe Razor/SCSS HUDs and modals, VideoPlayer/.srt media handling, and safe sbox-cli Play-mode/editor verification. Use when implementing or reviewing S&box gameplay, UI, media, or editor tooling tasks."
---

# S&box AI Development

Use this skill for S&box C# components, Razor/SCSS UI, networked gameplay, media playback, and Editor/Play-mode verification. It is a compact index; load only the reference files needed for the task.

> Verified against s&box (Dec 2026) -- verify signatures if engine APIs change.

## References

| Need | Read |
| --- | --- |
| Host-authoritative RPCs, untrusted input, cooldowns, disconnect cleanup, async `.IsValid()` and stale requests | [Netcode and async](references/netcode-and-async.md) |
| Passive HUD pointer hygiene, `BuildHash()` render discipline, modal input/focus/cursor safety | [UI, Razor, and SCSS](references/ui-razor-scss.md) |
| `dotnet build` vs `sbox-cli` Play-mode verification, detached Editor launch, single-Editor lock | [Editor verification](references/editor-verification.md) |
| Optional: `VideoPlayer` streaming, `.webm` vs `.mp4`/AV1, stale first-play frame, glow sampling, spatial audio, async `.srt` subtitles | [Media playback](references/media-playback.md) |

## Core Rules

- **Verify Before Mutating:** Confirm unfamiliar signatures against the installed engine docs/source or your project API notes before writing code.
- Use `namespace Sandbox;` and `public sealed class ... : Component` for runtime components so IL hotloading stays clean.
- Use s&box lifecycle overrides (`OnAwake`, `OnStart`, `OnUpdate`, `OnFixedUpdate`, `OnEnabled`, `OnDisabled`, `OnDestroy`), not Unity or Godot idioms.
- Respect the sandboxed API whitelist: `Log.Info` instead of `Console.WriteLine`, `FileSystem.Data`/`FileSystem.Mounted` instead of raw `System.IO.File`, no `System.Reflection` in runtime code.
- Guard local input, camera, viewmodel, HUD, and cursor logic with `if ( IsProxy ) return;`; route scene-object mutations to the host via `[Rpc.Host]` and apply results with `[Rpc.Broadcast( NetFlags.HostOnly )]` plus `[Sync]`.
- Validate every `[Rpc.Host]` parameter as untrusted input on the host and key per-connection state by `Connection.Id` (`Guid`).
- Check `.IsValid()` after every `await` and pair it with a request-id plus current-key/url check.
- Verify runtime behavior after gameplay, UI, media, camera, physics, or networking edits; compilation alone is not proof.
- Respect the Single-Editor S&box Lock: attach to a running Editor before launching one, and never invoke `sbox-cli.exe` or edit scenes/prefabs concurrently.
- Stop Play mode before mutating or saving scene state, and never hand-edit `.scene` JSON when the Editor/CLI can do it safely.

## Verified Engine & Asset Pitfalls

- **`Cloud.Model` (SB2000):** requires a raw string literal argument (e.g. `Cloud.Model( "author.asset" )`), NOT a `const string` identifier.
- **`Sandbox.Time`:** exposes `Now`, `NowDouble`, and `Delta`; there is no `Time.Frame` counter.
- **Multiplayer scene switches:** use the host-only `Game.ChangeScene( SceneLoadOptions )`, which auto-broadcasts the scene change to clients. Never call `Scene.Load*` for multiplayer switches.
- **WorldPanel facing +X:** identity rotation `(0,0,0,1)` renders upright/unmirrored. `Sandbox.UI` `Image.DrawTexture` defaults to `background-repeat: repeat` unless overridden.
- **FBX materials:** never apply palette-atlas materials (such as pack-specific soft/colormap palette materials) onto unrelated FBX meshes; mismatched UV expectations cause wrong UVs or checkerboards. Use generic surface materials instead.
- **Standalone first-person arm rigs:** drive animation with frozen model sequences and place props in camera space. Keep viewmodel checks in separate worker tasks from scene-building work.
- **Parallel blueprint building:** fan out parallel workers to author standalone `run_csharp` builder scripts first, then execute them in one fast single-lock Editor pass.

If a fix fails twice, stop editing blindly: prove the root cause from live state or engine/reference source before changing code again.
