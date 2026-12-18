# Media and Editor Verification

Use this reference for build-vs-runtime verification, safe S&box Editor launch/attachment, and video/subtitle playback work.

## dotnet build vs sbox-cli Play Mode

`dotnet build` is a static compile and analyzer check. It proves C# syntax/types and can surface analyzer warnings, but it does **not** prove runtime behavior, asset loading, rendering, or networking. Use it when you need a fast compile check or a warning audit; when Play-mode verification follows immediately, skip the redundant build and let the running Editor compile/load the project.

- Use `dotnet build --no-incremental` when auditing a previously built project for warnings; incremental builds can skip analyzers and hide warnings such as SB3002.
- A successful build is not acceptance for gameplay, UI, media, camera, physics, or networking changes.

`sbox-cli.exe --call ...` drives the running Editor and is the runtime ground truth:

```powershell
$cli = '<SBOX_INSTALL>\bin\managed\sbox-cli.exe'

& $cli --call editor_status
& $cli --call play_start
& $cli --call read_console '{\"minimumLevel\":\"Warn\"}'
& $cli --call asset_search '{\"compileFailedOnly\":true}'
& $cli --call run_csharp '{\"path\":\"<ABSOLUTE_TEMP_PROBE_PATH>\"}'
& $cli --call play_stop
```

PowerShell 5.1 strips double quotes from native arguments; escape embedded JSON quotes as shown (`'{\"minimumLevel\":\"Warn\"}'`). Invoke the CLI with its full path, not via `PATH` search.

Play-mode verification loop:

1. Confirm `editor_status` (project, active scene, `IsPlaying`, compile state, unsaved state) and stop Play mode before any scene/prefab mutation.
2. Call `play_start` and poll `editor_status` until `IsPlaying == true`; wait until `Game.ActiveScene` has spawned objects before probing.
3. Write a short read-only probe script outside the project folder and pass its absolute path to `run_csharp`. Use explicit named properties in returned anonymous objects (for example `Name = go.Name`) and use `Connection.Local` for the local connection.
4. Read the console (`read_console`) and expect zero errors. Check `asset_search '{\"compileFailedOnly\":true}'` for zero failed asset compiles.
5. For UI, camera, rendering, or gameplay changes, inspect live state and screenshots visually in addition to numeric probes. Probe `Game.ActiveScene`, not just editor state.
6. Call `play_stop`, confirm `IsPlaying` is false and the scene was not unintentionally left dirty, then delete temporary probe scripts, screenshots you created only for debugging, and any `.meta` files.

Avoid blind retry loops: if a fix fails twice, stop editing, dump live object/scene state, and inspect engine/reference source to prove the root cause.

## Editor Launch, Attachment, and Lock

### Single-Editor Lock

- First attach to any already-running Editor with `sbox-cli.exe --call editor_status` (or the CLI's instance listing) and reuse it.
- Only launch S&box if no Editor is running. Never run concurrent `sbox-cli.exe` calls or simultaneous scene/prefab edits.
- At most one tool or process may invoke `sbox-cli.exe`, hold Play mode, or touch scene/prefab state at a time. Read-only audits should not invoke `sbox-cli.exe`.
- Serialize Play-mode verification and scene edits; a Play-mode verifier should not edit source files concurrently.

### Detached Editor Launch

Launch `sbox-dev.exe` detached through `Invoke-CimMethod` so the launching process's job object (`KILL_ON_JOB_CLOSE`) cannot terminate the Editor when the shell exits:

```powershell
$sbox   = '<SBOX_INSTALL>\sbox-dev.exe'
$sbproj = '<UPPERCASE_DRIVE>:\<PROJECT_DIR>\<PROJECT>.sbproj'
$cmd    = '"{0}" -mcp -project "{1}"' -f $sbox, $sbproj

Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = $cmd
}
```

Launch rules:

- Pass the **exact `.sbproj` file path**, never the parent project folder; passing the folder causes a blocking "Couldnt open project file" popup.
- Use the canonical uppercase drive letter (for example `C:\...`, never lowercase `c:\...`). Lowercase drive paths have caused Windows asset-staging bugs (`staging\1\c:\...`) that block generated texture compilation.
- Keep `-mcp` and `-project` in the command line; poll `editor_status` until the Editor is connected before issuing further calls.
- Use `switch_scene` for scenes already open in tabs (`open_scene` only when the scene is not open), and never hand-edit `.scene` JSON.
- Stop Play mode before mutating or saving scene state; mark the edited scene dirty through Editor scripting before `save_scene`. Clean up temporary `run_csharp` scripts and their `.meta` files after use.

## Video and Media Playback Gotchas

### Format and URL Handling

- Prefer direct **`.webm` (VP9/VP8)** media URLs. `.mp4`/AV1 streams may stall, freeze, or fail to decode reliably; surface this as a UI hint and validate that URLs are direct HTTP(S) media links.
- Validate host/stream/subtitle URLs before use: trim/normalize, cap total length, reject control characters, require absolute `http`/`https` with a host, and call `Http.IsAllowed( uri )` inside `try/catch`.
- `VideoPlayer.Play( url )` can throw `InvalidOperationException` if `Http.IsAllowed` rejects the URL. Catch playback exceptions and report a failed/standby state instead of leaving a black screen.
- If direct browser surfaces or embedded web players are considered: `WebSurface.ExecuteJavascript` is internal, and WebSurface lacks the 3D spatial audio/mute controls available through `VideoPlayer`. Use `VideoPlayer` for direct media streaming and synchronized playback.

### Stale Frames, Format Switches, and Rebinding

- **Dispose and recreate** the `VideoPlayer` whenever the URL or media format changes. Reusing one instance across formats (for example MP4 to WebM) can leave stale decoder frames until a second play.
- Before disposing, clear event handlers (`OnLoaded`, `OnAudioReady`, `OnFinished`), then call `Stop()`/`Dispose()` inside `try/catch` and null the field. Increment a generation/request token so late callbacks or load-timeout checks from the old player cannot touch the new one.
- Call `Present()` every frame on the main thread while the player is active.
- Treat the initial texture as a black `1x1` placeholder. Gate rendering on:

```csharp
bool hasFrames = player is not null
    && player.Width > 1
    && player.Height > 1
    && player.Texture is { IsLoaded: true };
```

- Track both the bound texture width and the bound texture instance. Rebind the material whenever **either** changes so the placeholder never sticks.
- Re-assert the renderer's `MaterialOverride` every frame while the screen is powered on. Relying only on a playback-state helper can leave the renderer on the off/standby material after an early `OnLoaded` or an IL hotload, even while frames are decoding.
- Cache a standby/artwork material for buffering/loading and swap to a plain off material when powered off or failed.
- For a self-illuminated screen, a `simple_color` material is lit and goes dark in dark rooms. Clone a self-illuminated material, bind the player texture with `mat.Set( "g_tColor", player.Texture )` (not `"Color"`), set self-illum brightness, and rebind after dimensions exceed `1`. Rebind/restore off material when playback stops.
- If driving a glow light from video pixels, sample a small grid from `Texture.GetBitmap()` on the main thread at a low rate (for example ~8 Hz); avoid full-resolution per-frame bitmap work.
- Audio: set `player.Audio.ListenLocal = false` for true 3D spatial audio (the default may be `true`), then set `Audio.Position`, `Audio.Volume`, and `Audio.Distance`. For local UI/first-person sounds, use `SoundFile.Load` + `Sound.PlayFile` and set the handle's `ListenLocal = true`, `SpacialBlend = 0f`.
- Dispose the player and clear playback state in `OnDisabled`/`OnDestroy`; reset the applied URL so re-enabling reloads cleanly.

## Async `.srt` Subtitles

Subtitles are media metadata: host-validate the subtitle URL, sync it with `[Sync]` alongside the media URL, and apply it through the host-authorized broadcast path (`[Rpc.Host]` request -> `[Rpc.Broadcast( NetFlags.HostOnly )]` apply). Each machine loads/parses its local copy from the applied URL.

### Load and Stale-Request Flow

```csharp
int _loadVersion;
string _activeSubtitleUrl;

void SetSubtitleSource( string rawUrl )
{
    if ( !TryNormalizeUrl( rawUrl, out var url ) )
    {
        ShowSubtitleError( "Subtitle URL is not allowed." );
        return;
    }

    if ( string.Equals( url, _activeSubtitleUrl, StringComparison.Ordinal ) )
        return;

    _activeSubtitleUrl = url;
    var version = ++_loadVersion;
    _entries.Clear();
    _loading = false;

    if ( url.Length == 0 )
    {
        _status = string.Empty;
        _statusIsError = false;
        return;
    }

    _loading = true;
    _status = "Loading subtitles...";
    _statusIsError = false;
    _ = LoadSubtitleSourceAsync( url, version );
}

async Task LoadSubtitleSourceAsync( string url, int version )
{
    string text = null;
    var failed = false;

    try
    {
        text = await Http.RequestStringAsync( url );
    }
    catch
    {
        failed = true;
    }

    if ( !this.IsValid() )
        return;

    if ( version != _loadVersion
        || !string.Equals( url, _activeSubtitleUrl, StringComparison.Ordinal ) )
        return;

    _loading = false;

    if ( failed || string.IsNullOrWhiteSpace( text ) )
    {
        _status = "Subtitles are unavailable.";
        _statusIsError = true;
        return;
    }

    var entries = TryParseSrt( text );
    if ( entries is null || entries.Count == 0 )
    {
        _status = "Subtitle file is empty or invalid.";
        _statusIsError = true;
        return;
    }

    _entries.Clear();
    _entries.AddRange( entries );
    _status = $"Subtitles loaded ({entries.Count} cues).";
    _statusIsError = false;
}
```

Rules and gotchas:

- Validate the subtitle URL with the same rules as media URLs: length cap, no control characters, absolute HTTP(S), `Http.IsAllowed` inside `try/catch`; empty URL clears cues/status.
- Increment `_loadVersion` on every URL change, explicit clear/stop, `OnDisabled`, and `OnDestroy`. Clear cues/loading/status and invalidate in-flight requests on stop/disable/destroy.
- After the `await`, check `this.IsValid()` **first**, then the load version and applied URL before parsing results into live state or showing status/toast. A stale failure must not toast or overwrite the new subtitle track.
- Parse SRT tolerantly: strip UTF-8 BOM, normalize CRLF/LF, skip malformed blocks without throwing, parse timestamps with `CultureInfo.InvariantCulture`, sort cues by start time, and ignore empty cue text. Wrap parsing in `try/catch`.
- A simple URL-early-return means re-applying the exact same failed URL will not retry. Provide an explicit retry/force path (or clear the applied key on failure) if retries are expected.
- Hide/ignore subtitle output when the player is null, media is stopped/powered off, no cue is active, or any blocking UI is open. The subtitle overlay is passive HUD: use `pointer-events: none` on both its container and pill (see [UI, Razor, and SCSS](ui-razor-scss.md)).
- Clear subtitle cues/status and bump `_loadVersion` when the media URL is cleared or the screen stops/disables so a late fetch cannot resurrect subtitles on a stopped stream.

### Media/Editor Checklist

- [ ] Static compile verified when needed; runtime verified in Play mode for gameplay/UI/media changes.
- [ ] Console has zero errors; `asset_search` with `compileFailedOnly: true` reports zero failures.
- [ ] Only one Editor/CLI instance; detached launch uses exact uppercase `.sbproj` path.
- [ ] `VideoPlayer` is recreated on URL/format switch, callbacks cleared, frames gated on width/height/loaded texture, material re-asserted.
- [ ] `.webm` VP9/VP8 guidance shown; direct URLs validated with `Http.IsAllowed`.
- [ ] `.srt` fetch has `.IsValid()` after `await` plus load-version/url stale guards and clears on stop/disable/destroy.
- [ ] Play mode stopped, scene clean as expected, temp probes and `.meta` files removed.
