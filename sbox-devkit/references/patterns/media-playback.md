# Media Playback (Optional)

Optional guide for projects that stream video through `VideoPlayer` and handle subtitles. Skip this reference when the task does not involve media playback.

## Format and URL Handling

- Prefer direct **`.webm` (VP9/VP8)** media URLs. `.mp4`/AV1 streams may stall, freeze, or fail to decode reliably; surface this as a UI hint and validate that URLs are direct HTTP(S) media links.
- Validate host/stream/subtitle URLs before use: trim/normalize, cap total length, reject control characters, require absolute `http`/`https` with a host, and call `Http.IsAllowed( uri )` inside `try/catch`.
- `VideoPlayer.Play( url )` can throw `InvalidOperationException` if `Http.IsAllowed` rejects the URL. Catch playback exceptions and report a failed/standby state instead of leaving a black screen.
- If direct browser surfaces or embedded web players are considered: `WebSurface.ExecuteJavascript` is internal, and WebSurface lacks the 3D spatial audio/mute controls available through `VideoPlayer`. Use `VideoPlayer` for direct media streaming and synchronized playback.

## Stale First-Play Frames, Format Switches, and Rebinding

- **Dispose and recreate** the `VideoPlayer` whenever the URL or media format changes. Reusing one instance across formats (for example MP4 to WebM) can leave a stale frame on the first play until a second play.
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

## Ambient Glow Sampling

If driving a glow light from video pixels, sample a small grid from `Texture.GetBitmap()` on the main thread at a low rate (for example ~8 Hz); avoid full-resolution per-frame bitmap work.

## Spatial Audio

- For true 3D spatial audio, set `player.Audio.ListenLocal = false` (the default may be `true`), then set `Audio.Position`, `Audio.Volume`, and `Audio.Distance`.
- For local UI/first-person sounds, use `SoundFile.Load` + `Sound.PlayFile` and set the handle's `ListenLocal = true`, `SpacialBlend = 0f`.

## Lifecycle Cleanup

Dispose the player and clear playback state in `OnDisabled`/`OnDestroy`; reset the applied URL so re-enabling reloads cleanly.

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
- **Keep stream/subtitle modals open while async fetches run.** Do not close the modal as soon as `Http.RequestStringAsync` is started; keep it open (show a loading state) until the `await` completes and validate/parse the result, so non-2xx responses and parse errors surface in-modal instead of the dialog closing early with no feedback.

## Personal Comfort Settings

- Persist per-viewer comfort preferences (for example subtitle font size, opacity, or background) locally with `Game.Cookies` (`Game.Cookies.Get/Set`, clamped to the UI's allowed range on read and write). These are client-side preferences only: **never** mark them `[Sync]` or route them through RPCs, or one player's readability choice will overwrite everyone else's.

## Media Playback Checklist

- [ ] `VideoPlayer` is recreated on URL/format switch, callbacks cleared, frames gated on width/height/loaded texture, material re-asserted.
- [ ] `.webm` VP9/VP8 guidance shown; direct URLs validated with `Http.IsAllowed`.
- [ ] Glow light samples a small grid at a low rate off the main-thread bitmap path; spatial audio uses `ListenLocal = false` with `Audio.Position`/`Volume`/`Distance`.
- [ ] `.srt` fetch has `.IsValid()` after `await` plus load-version/url stale guards and clears on stop/disable/destroy.
