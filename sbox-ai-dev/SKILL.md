---
name: sbox-ai-dev
description: "Distilled, build-verified S&box patterns for host-authoritative C# netcode and async safety, pointer-safe Razor/SCSS HUDs and modals, VideoPlayer/.srt media handling, and safe sbox-cli Play-mode/editor verification. Use when implementing or reviewing S&box gameplay, UI, media, or editor tooling tasks."
---

# S&box AI Development

Use this skill for S&box C# components, Razor/SCSS UI, networked gameplay, media playback, and Editor/Play-mode verification. It is a compact index; load only the reference files needed for the task.

## References

| Need | Read |
| --- | --- |
| Host-authoritative RPCs, untrusted input, cooldowns, disconnect cleanup, async `.IsValid()` and stale requests | [Netcode and async](references/netcode-and-async.md) |
| Passive HUD pointer hygiene, `BuildHash()` render discipline, modal input/focus/cursor safety | [UI, Razor, and SCSS](references/ui-razor-scss.md) |
| `dotnet build` vs `sbox-cli` Play-mode checks, detached Editor launch, single-Editor lock, video/`.srt` gotchas | [Media and editor](references/media-and-editor.md) |

## Core Rules

- **Verify Before Mutating:** Before changing code, check the task-relevant s&box API notes (`docs/SBOX_API_NOTES.md`, engine docs/source). Avoid retry loops; after two failed attempts, stop and prove the root cause from live state. Before finishing, verify the build, `.IsValid()` guards, and HUD `pointer-events`.
- Use `namespace Sandbox;` and `public sealed class ... : Component` for runtime components (`sealed` keeps IL hotloading clean). Override `OnAwake`, `OnStart`, `OnUpdate`, `OnFixedUpdate`, `OnEnabled`, `OnDisabled`, `OnDestroy`.
- Do not use Unity or Godot idioms (`MonoBehaviour`, `Update`, `SerializeField`, `Instantiate`, `GetComponent<T>()`). Verify unfamiliar signatures against the installed engine docs/source or project API notes before writing code.
- Respect the sandboxed API whitelist: use `Log.Info` instead of `Console.WriteLine`, `FileSystem.Data`/`FileSystem.Mounted` instead of raw `System.IO.File`, and no `System.Reflection` in runtime gameplay code. Keep temporary probe scripts outside the project folder and delete them plus any `.meta` files afterward.
- Guard local input, camera, viewmodel, HUD, and cursor logic with `if ( IsProxy ) return;`. Never let `IsProxy` block non-host interaction on scene objects; route mutations through `[Rpc.Host] Request*` and apply results with `[Rpc.Broadcast( NetFlags.HostOnly )]` plus `[Sync]`.
- Call `.IsValid()` on components and GameObjects after every `await` before touching state. Pair it with a monotonically increasing request id and current-key/url check so stale async results cannot overwrite newer state or raise old toasts.
- Validate every parameter arriving in a `[Rpc.Host]` method as untrusted input. The host re-checks ranges, lengths, control characters, URI schemes, engine allow-lists, ownership, and null callers; never trust client-side validation.
- Key per-connection cooldowns and cached state by `Connection.Id` (`Guid`), not by a `Connection` object. Remove entries in `INetworkListener.OnDisconnected` and clear containers in `OnDisabled`/`OnDestroy`.
- On HUD roots and passive overlays, set `pointer-events: none`; opt in with `pointer-events: all` only on rendered active modal backdrops/dialogs. Any visible HUD panel with `pointer-events: all` can unlock the cursor and steal first-person look input.
- Treat `BuildHash()` as a cheap, deterministic snapshot of every value rendered by the Razor tree. Cache component references, re-resolve only when invalid, avoid per-frame scene scans/allocations, and include modal/input/status/list/visibility state in the hash.
- Never call `Mouse.Visible = false` (obsolete and maps to Auto, not Hidden). Use `Mouse.Visibility = MouseVisibility.Hidden` with `Mouse.CursorType = "none"` for gameplay, and `Mouse.Visibility = MouseVisibility.Visible` with `Mouse.CursorType = "default"` for modal UI; restore `Auto`/empty in `OnDisabled` and `OnDestroy`.
- Prefer `.webm` (VP9/VP8) for direct video playback. Dispose and recreate `VideoPlayer` when changing URLs or formats; gate frames on `Width > 1 && Height > 1 && Texture is { IsLoaded: true }`; call `Present()` every frame; re-assert the renderer material override while powered on.
- Verify runtime behavior after gameplay, UI, media, camera, physics, or networking edits. Compilation alone is not proof: inspect live `Game.ActiveScene` state, `read_console` for zero errors, `asset_search` with `compileFailedOnly: true` for zero failures, and screenshots when visual output matters.
- Never hand-edit `.scene` JSON or read raw scene/prefab files when the Editor/CLI can query them. Stop Play mode before mutating or saving scene state; mark scenes dirty through Editor scripting before `save_scene`.
- Respect the Single-Editor S&box Lock: at most one tool or process invokes `sbox-cli.exe` or holds Play mode/scene/prefab edits at a time. Attach to an already-running Editor first; only launch a detached `sbox-dev.exe` when none is running.

## Working Loop

1. Pick the smallest verification path: static compile for pure C# checks, or `sbox-cli` Play-mode verification for anything that runs in-engine. Do not run a redundant `dotnet build` immediately before Play-mode verification.
2. For Editor work, run `editor_status`; confirm the project, active scene, `IsPlaying`, compile state, and unsaved state. Stop Play mode before any scene or prefab mutation.
3. Query or edit through the Editor (`switch_scene` for already-open tabs, `run_csharp` for scoped changes). Put temporary scripts outside the project and delete them afterward.
4. Start Play mode, wait for `IsPlaying` and spawned `Game.ActiveScene` objects, then probe with explicit named properties or read screenshots. Check console warnings/errors and failed asset compiles.
5. Stop Play mode, verify the scene is not left dirty when it should be clean, clean up temporary files, and report concrete Pass/Fail evidence.

If a fix fails twice, stop editing blindly: dump live object/scene state, inspect engine/reference source, and prove the root cause before changing code again.

## Quick Pitfalls

- `[Rpc.Broadcast]` runs on both the host/sender and clients and is reliable by default; use `[Rpc.Broadcast( NetFlags.HostOnly )]` on state-apply methods so clients cannot spoof them.
- `[Sync]` carries late-join/authoritative state; RPCs are ephemeral events. Apply `[Sync]` changes locally on `OnStart`/`OnUpdate` as needed and make broadcast apply methods idempotent.
- Do not store `Connection` objects in networked component dictionaries or synced state: this triggers analyzer warning SB3002 (host-migration/stale-reference hazard). Store `Guid` ids instead.
- Static timers and UI caches can survive Play-session resets because `Time.Now` restarts near zero. Guard timestamp math with `age >= 0f && age < window` and clear static state in `OnAwake`/`OnStart`/`OnDisabled`.
- Newly added `Input.config` actions do not hotload until the Editor restarts. Prefer existing actions or built-ins such as `Input.EscapePressed`; consume Escape and clear click-through gameplay input when closing modals.
- `Time.Now` / `Time.Delta` are the runtime clocks; avoid `DateTime.Now` in gameplay and keep per-frame work allocation-free.
