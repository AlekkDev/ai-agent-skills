---
name: sbox-devkit
description: "Combined s&box development skill: battle-tested production patterns for host-authoritative netcode, async safety, pointer-safe Razor/SCSS UI, media playback, and editor verification, plus a 17-file engine API encyclopedia covering scenes, components, UI, multiplayer, input/physics, editor tooling, services, avatars, rendering, audio, ActionGraph, VR/voice, examples, API schemas, and console. Use when implementing, reviewing, or debugging s&box gameplay, UI, assets, or editor workflows."
---

# s&box Devkit

Combined public-safe Agent Skill for s&box development: production patterns and gotchas layered over an engine API encyclopedia.

> **Version & attribution:** Verified patterns Dec 2026. Engine references under `references/engine/` are derived from the MIT-licensed [fobiat/sbox-skill](https://github.com/fobiat/sbox-skill) at s&box 26.08.05. See [THIRD_PARTY_LICENSE.txt](THIRD_PARTY_LICENSE.txt).

> **API drift (s&box 26.12.18):** `ProjectConfig.GetCompileSettings` was removed; `Project.LoadMinimal` now takes a `bool registering` parameter; `HitboxTags` was removed in favor of `SyncFlags`. Check these signatures against current engine docs before use.

**Progressive loading:** There are 21 reference files total (4 production patterns + 17 engine references). Read only the reference file needed for the current task; never load all 21 files at once.

**Official engine docs:** [https://sbox.game/llms.txt](https://sbox.game/llms.txt) · installed engine skills: `sbox-cli --skill` and `sbox-cli --skill <name>`.

## Part A: Production Patterns & Gotchas

| Need | Read |
| --- | --- |
| Host-authoritative RPCs, untrusted input, cooldowns, disconnect cleanup, async `.IsValid()` and stale requests | [Netcode and async](references/patterns/netcode-and-async.md) |
| Passive HUD pointer hygiene, `BuildHash()` render discipline, modal input/focus/cursor safety | [UI, Razor, and SCSS](references/patterns/ui-razor-scss.md) |
| `dotnet build` vs `sbox-cli` Play-mode verification, detached Editor launch, single-Editor lock | [Editor verification](references/patterns/editor-verification.md) |
| Optional: `VideoPlayer` streaming, `.webm` vs `.mp4`/AV1, stale first-play frame, glow sampling, spatial audio, async `.srt` subtitles | [Media playback](references/patterns/media-playback.md) |

## Part B: Engine API Encyclopedia

| Need | Read |
| --- | --- |
| Scene, GameObject, and Component fundamentals | [01_SCENE.md](references/engine/01_SCENE.md) |
| Component library and lifecycle API surface | [02_COMPONENTS.md](references/engine/02_COMPONENTS.md) |
| Panels, Razor, and the UI layer | [03_UI.md](references/engine/03_UI.md) |
| Multiplayer networking APIs and replication | [04_NETWORKING.md](references/engine/04_NETWORKING.md) |
| Input, traces, and physics | [05_INPUT_PHYSICS.md](references/engine/05_INPUT_PHYSICS.md) |
| Editor tooling | [06_EDITOR.md](references/engine/06_EDITOR.md) |
| Services and persistence | [07_SERVICES.md](references/engine/07_SERVICES.md) |
| Avatar and clothing systems | [08_AVATARS.md](references/engine/08_AVATARS.md) |
| Shaders and rendering | [09_RENDERING.md](references/engine/09_RENDERING.md) |
| Audio and localization | [10_AUDIO.md](references/engine/10_AUDIO.md) |
| ActionGraph | [11_ACTIONGRAPH.md](references/engine/11_ACTIONGRAPH.md) |
| VR and voice | [12_VR_VOICE.md](references/engine/12_VR_VOICE.md) |
| Worked examples | [13_EXAMPLES.md](references/engine/13_EXAMPLES.md) |
| Editor MCP server and live verification ledger | [14_VERIFICATION.md](references/engine/14_VERIFICATION.md) |
| API schema: core classes | [15_API_CORE.md](references/engine/15_API_CORE.md) |
| API schema: extended reference index | [16_API_INDEX.md](references/engine/16_API_INDEX.md) |
| Console surface | [17_CONSOLE.md](references/engine/17_CONSOLE.md) |

## Core Rules

- **Verify before writing:** Confirm unfamiliar signatures against the installed engine docs/source, `sbox-cli --skill`, or the relevant engine reference before coding.
- **S&box idioms:** Use `namespace Sandbox;` and `public sealed class ... : Component`; prefer `OnAwake`/`OnStart`/`OnUpdate`/`OnFixedUpdate`/`OnEnabled`/`OnDisabled`/`OnDestroy` over Unity or Godot lifecycle methods.
- **Sandboxed API whitelist:** Use `Log.Info` instead of `Console.WriteLine`, `FileSystem.Data`/`FileSystem.Mounted` instead of raw `System.IO.File`, and no `System.Reflection` in runtime code.
- **Validity and async safety:** Check `.IsValid()` on GameObjects/Components and after every `await`; pair async work with a request-id plus current-key/url check so stale results cannot apply.
- **Networking authority:** Guard local input, camera, viewmodel, HUD, and cursor logic with `if ( IsProxy ) return;`. Route scene mutations to the host via `[Rpc.Host]`, validate every RPC parameter as untrusted input, key state by `Connection.Id`, and replicate results with `[Rpc.Broadcast( NetFlags.HostOnly )]` plus `[Sync]`.
- **UI pointer hygiene:** Set the HUD root and every passive layer to `pointer-events: none`; only an active modal backdrop and its dialog may use `pointer-events: all`.
- **Build is not runtime proof:** Treat `dotnet build` as a static check. After gameplay, UI, media, camera, physics, or networking changes, verify Play-mode state via `Game.ActiveScene`, `read_console` with zero errors, `asset_search` with `compileFailedOnly`, and screenshots for visual changes.
- **Single-Editor lock:** Never run concurrent `sbox-cli.exe` calls or edit scenes/prefabs simultaneously. Attach to a running Editor before launching one, invoke `sbox-cli.exe` by its full path, stop Play mode before mutating or saving, and never hand-edit `.scene` JSON when the Editor/CLI can do it safely.
- **Two-strike rule:** If a fix fails twice, stop editing blindly and prove the root cause from live state or engine/reference source before changing code again.

## Verified Engine & Asset Pitfalls

- **`Cloud.Model` (SB2000):** pass a raw string literal (e.g. `Cloud.Model( "author.asset" )`), never a `const string` identifier.
- **`Sandbox.Time`:** exposes `Now`, `NowDouble`, and `Delta`; there is no `Time.Frame` counter.
- **`GameObject` paths:** `GameObject` has no `GetPath()` helper in s&box.
- **Cloud weapon models:** they populate legacy `Model.AnimGraph` while `Model.AnimationGraph` is `null`.
- **Multiplayer scene switches:** always use the host-only `Game.ChangeScene( SceneLoadOptions )` (auto-broadcasts to clients); never use `Scene.Load*` for multiplayer switches.
- **Edit-mode `run_csharp` builders:** use `Editor.SceneEditorSession.Active.Scene` (`Game.ActiveScene` is `null` outside Play mode).
- **No `new_scene` MCP tool (s&box 26.12.18):** `new_scene` does not exist in s&box 26.12.18. Create a blank in-memory scratch scene tab via `Editor.SceneEditorSession.CreateDefault()` and `.MakeActive(true)`, then close it without saving.
- **Inch-scale interiors with `PointLight`:** `PointLight` using default quadratic attenuation produces crushed near-black floors in inch-scale interiors unless paired with a subtle cool `AmbientLight` fill.
- **WorldPanel facing +X:** identity rotation `(0,0,0,1)` renders upright/unmirrored (e.g. `PanelSize 960×640`, `RenderScale 0.5`, scale `(2,2,2)` → `96×64` world units). WorldPanel CSS axis mapping is `+x → +Y`, `+y → +Z`, with `screenRot * Rotation.FromAxis( Vector3.Forward, 180f )`. `Sandbox.UI` `Image.DrawTexture` defaults to `background-repeat: repeat` unless overridden.
- **FBX materials:** never apply palette-atlas materials (such as pack-specific soft/colormap palette materials like `ci_soft_*`) onto unrelated FBX meshes; wrong UV assumptions cause checkerboards. Use generic surface materials (e.g. `stylized_fabric_*`) instead.
- **Standalone first-person arm rigs:** use frozen model sequences with camera-space prop placement, and keep viewmodel verification separate from scene-building workers. Enumerate bones via `model.Bones.AllBones` (not direct `BoneCollection` foreach); hiding one arm works with world-space bone transform overrides.
- **Editor offscreen PNG capture:** `Texture.CreateRenderTarget()` → `camera.RenderToTexture( target )` → `target.GetBitmap()` → `bitmap.ToPng()`. Dispose `Texture`/`Bitmap` with `using`, destroy the temp `CameraComponent` in `finally`, and place an indoor top-down ortho camera just below ceiling height so the ceiling slab does not occlude the floorplan.
- **Local camera setup broadcasts:** always broadcast `ICameraSetup.Post` for the local camera even if a shared camera object reports `IsProxy`; gating it on `IsProxy` skips first-person viewmodel setup and makes FP weapons invisible. Visually verify FP weapon presentation in Play mode.
- **Parallel blueprint building:** fan out parallel workers to author standalone `run_csharp` builder scripts first, then execute them in one fast single-lock Editor pass.
- **Remote web images (s&box 26.12.18):** `Texture.LoadFromUrl` does not exist; use `await Texture.LoadAsync( string url, bool warnOnMissing )` or `Texture.Load( string pathOrUrl, bool warnOnMissing )`, and guard with `.IsValid()` after `await`.
- **Audio mixers:** `Sandbox.Audio.Mixer` has `Master`, `Default` (name `Game`), and `Voice` only — there is no `SFX` mixer; drive SFX with `Mixer.Default.Volume` and voice with `Mixer.Voice.Volume`.
- **Networking lobbies:** `Networking.QueryLobbies( CancellationToken )`, `CreateLobby( LobbyConfig { Name, MaxPlayers, Privacy, Hidden, DestroyWhenHostLeaves } )`, `Connect( ulong )`; `LobbyPrivacy { Public, Private, FriendsOnly }`; `LobbyInformation { LobbyId, OwnerId, Members, MaxMembers, Name, Map, Game, Ping, IsFull, IsPasswordProtected, Data }`; `SteamId.ValueUnsigned`.
- **`Sandbox.Voice`:** `WorldspacePlayback` (not `WorldSpace`), `Mode` (`Voice.ActivateMode`: `AlwaysOn`/`PushToTalk`/`Manual`), `Distance` (default `15000`); `Preferences.VoiceMode` setter is internal.
- **Component `Task` property clash:** `Component` defines `Task`, so field initializers inside a `Component` must use fully qualified `System.Threading.Tasks.Task.CompletedTask`.
- **`Input.Keyboard.Pressed`** takes a string key name (e.g. `"O"`), not a `KeyCode` enum.
- **Dev primitive sizes:** `models/dev/box.vmdl` and `models/dev/sphere.vmdl` are 50 units (`scale 0.02` = 1u).
- **Pixel sampling:** `Texture.GetPixel( x, y )` avoids `Bitmap` allocations from `GetBitmap()` + `bmp.GetPixel`.
- **Avatar prefab safety:** never save `player.prefab` from an Editor tab with `Dresser.Source = LocalUser`.
- **Razor `TextEntry` attributes must be capitalized:** use `Value=@...`, `OnTextEdited=@Handler`, `Placeholder=...` — lowercase `value`/`onvaluechanged` causes a runtime `InvalidCastException` (`TextEntry -> System.String`) in `BuildRenderTree` that silently truncates the modal after the `TextEntry`.
- **Dynamic runtime textures on `ModelRenderer`:** never use `Material.Create(..., simple_color)` (missing shader → magenta checkerboard); clone a working complex/stylized `.vmat` via `Material.Load(...).CreateCopy()` and set `g_tColor` + `g_flSelfIllumBrightness`.
- **`Texture.LoadAsync` failure placeholder:** returns a non-null 1×1 placeholder on HTTP 404/failure — preflight HTTP or reject `<= 1×1` textures.
- **Streaming HTTP reads:** `Http.RequestStreamAsync( url, cancellationToken: cts.Token )` supports true streaming byte-capped reads with timeout.
- **`[Rpc.Broadcast( NetFlags.HostOnly )]`:** silently drops direct client calls — route client triggers through `[Rpc.Host] Request*` first.
- **Edit-mode `run_csharp` scripts:** omit top-level `using` directives and set `Editor.SceneEditorSession.Active.HasUnsavedChanges = true`.
- **Procedural `Sandbox.Bitmap` (`Sandbox.Graphics.dll`):** paint with `SetFill`/`SetPen`/`DrawPolygon`/`DrawText` (`TextRendering.Scope`), then `bitmap.ToTexture( true )`; bind via `Material.Load( vmat ).CreateCopy()` + `material.Set( "g_tColor", texture )` and dispose the `Bitmap` afterward.
- **Private per-peer RPCs:** wrap a `[Rpc.Broadcast( NetFlags.HostOnly )]` call in `using ( Rpc.FilterInclude( connection ) ) { ... }` while keeping shared `[Sync]` state masked (counts/placeholders only).
- **`ModelRenderer.ShadowRenderType`** is a nested enum (`On`/`Off`); for bone-attached 3P props set `body.CreateBoneObjects = true`, parent to `body.GetBoneObject( "hold_R" )`, and tag local FP-only visuals `"viewer"` vs FP viewmodels `"viewmodel"`.
- **Editor MCP:** `camera_screenshot` accepts a `camera` `Guid` parameter; use filtered `scene_spatial_dump` (bounds/type/tag/name) instead of full-scene dumps on large rooms.
- **`MaterialAccessor`:** indexed enumeration exposes `Count`, `GetOriginal( int index )`, and `GetOverride( int index )` for inspecting `ModelRenderer` material slots/overrides.
- **`Sandbox.Bitmap` pen/fill order:** `SetPen` overwrites `SetFill` before filled shapes — call `SetFill` immediately before each filled primitive and `SetPen` only before strokes; `DrawFittedText` centering can drift on engine `MeasuredWidth` (center manually if needed).
- **Razor `PanelComponent` nesting fails:** mount child HUD overlays as plain `@inherits Panel` using `Game.ActiveScene` (never bare `Scene` in Panel markup).
- **`run_csharp` RPC probes:** direct `[Rpc.Host]` calls reset `Rpc.Caller` to local — use host-state key aliasing + mock `ConnectionInfo` for multi-player probes and refresh static caches (e.g. `BuiltInDecks`) after hotload.
- **Play-mode probes:** disabling `PlayerController` freezes `MainCamera`.
- **SB500 & `Array.Clone()`:** the sandboxed compiler prohibits `Array.Clone()` — use an explicit copy (`new T[len]` + `Array.Copy`, or `new List<T>(...)`).
- **`MathF.Approximately` is absent:** compare with an epsilon (`MathF.Abs( a - b ) > eps`).
- **Default `Input.config` `Chat` binding:** `enter`; new `Input.config` actions do not hotload until an Editor restart.
- **Timed screenshot captures:** pause Play mode (`play_pause true`) right after state setup, capture, then resume.
