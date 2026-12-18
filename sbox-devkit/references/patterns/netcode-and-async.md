# Netcode and Async Safety

Use this reference for host-authoritative S&box components, RPC handlers, per-client rate limits, disconnect cleanup, and any `async`/`await` code in runtime components.

## Authority Pattern

`[Sync]` properties carry replicated state. Client actions go to the host with `[Rpc.Host]`, the host validates and mutates authoritative state, then applies visuals locally and announces the result with `[Rpc.Broadcast( NetFlags.HostOnly )]`.

```csharp
[Sync] public bool IsOn { get; set; }

public void Toggle()
{
    if ( Networking.IsActive )
    {
        RequestToggle();
        return;
    }

    IsOn = !IsOn;
    ApplyLocalState();
}

[Rpc.Host]
void RequestToggle()
{
    if ( !TryConsumeCooldown( _toggleCooldowns, 0.25f ) )
        return;

    IsOn = !IsOn;
    BroadcastState( IsOn );
}

[Rpc.Broadcast( NetFlags.HostOnly )]
void BroadcastState( bool on )
{
    IsOn = on;
    ApplyLocalState();
}
```

Key points:

- `[Sync]` already replicates `IsOn`, so passing it to `BroadcastState` is only for immediate ordered event/visual application; late joiners still rely on the synced value.
- `[Rpc.Broadcast]` runs on both the host/sender and connected clients and is reliable by default. `NetFlags.HostOnly` restricts a broadcast to the host/sender, preventing clients from spoofing state-apply messages.
- **`[Rpc.Broadcast]` also executes on the host.** When calling an apply/broadcast method (`ApplyAuthoritative` + `[Rpc.Broadcast]`), either apply only inside the broadcast or add `if ( Networking.IsHost ) return;` to the local apply path, otherwise the host restarts/fetches twice per action.
- RPCs are events, not durable state. Late joiners rely on `[Sync]` values and `OnStart`/`OnUpdate` reconciliation, so broadcast apply methods must be idempotent and `[Sync]` must hold everything needed to reconstruct visuals.
- Guard local-only work (input, camera, HUD, viewmodel, cursor) with `if ( IsProxy ) return;`. Do not use `IsProxy` to block interaction on scene objects for non-host players; route the request to the host instead.
- If the host mutates `[Sync]` state and then calls the broadcast, the broadcast may apply the same state on the host too. Make the apply path safe to run twice.
- Validate in `[Rpc.Host]` even when the client UI already checked. Only the host's validation is security-relevant.

## Untrusted Input Validation

Treat every RPC argument as hostile input:

- **Strings:** trim/normalize first, enforce a maximum length, reject control characters, and reject missing/empty values unless empty explicitly means "clear".
- **URLs:** require an absolute `http` or `https` URI with a non-empty host; cap length; reject control characters; call `Http.IsAllowed( uri )` inside `try/catch`; fail closed.
- **Numbers/enums/indices:** clamp ranges, reject NaN/infinity where applicable, verify array/slot bounds, and reject values that are not valid enum members.
- **Caller identity/ownership:** derive the requester from `Rpc.Caller` (`Connection`); treat a null caller appropriately for offline/local calls. Never accept a client-supplied `Guid` as proof of ownership; compare against state or `Network.Owner`.
- **State transitions:** reject impossible actions (for example toggling an object that is already gone, claiming an occupied slot, or mutating a target the caller does not own). Check validity before mutating anything.

```csharp
const int MaxUrlLength = 2048;

static bool TryNormalizeUrl( string raw, out string normalized )
{
    normalized = string.Empty;
    if ( string.IsNullOrWhiteSpace( raw ) )
        return true; // empty is allowed when it means "clear"

    var candidate = raw.Trim();
    if ( candidate.Length > MaxUrlLength )
        return false;

    for ( var i = 0; i < candidate.Length; i++ )
    {
        if ( char.IsControl( candidate[i] ) )
            return false;
    }

    if ( !Uri.TryCreate( candidate, UriKind.Absolute, out var uri ) )
        return false;

    if ( uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps )
        return false;

    if ( string.IsNullOrWhiteSpace( uri.Host ) )
        return false;

    try
    {
        if ( !Http.IsAllowed( uri ) )
            return false;
    }
    catch
    {
        return false;
    }

    normalized = candidate;
    return true;
}
```

Normalize once and pass the normalized value to both local application and the broadcast so every peer stores identical data.

## Per-Connection Cooldowns and SB3002

Store cooldowns in a `Dictionary<Guid, float>` keyed by `Connection.Id`, and derive the key from `Rpc.Caller?.Id` inside `[Rpc.Host]`. Do not key component dictionaries or synced state by `Connection` objects: analyzer warning **SB3002** flags unsynced/stale `Connection` references (a host-migration hazard). The `Guid` remains stable and avoids retaining dead connection objects.

```csharp
readonly Dictionary<Guid, float> _toggleCooldowns = new();
const float ToggleCooldownSeconds = 0.25f;

bool TryConsumeCooldown( Dictionary<Guid, float> cooldowns, float seconds )
{
    var callerId = Rpc.Caller?.Id ?? Guid.Empty;
    var now = Time.Now;

    if ( cooldowns.TryGetValue( callerId, out var readyAt ) && now < readyAt )
        return false;

    cooldowns[callerId] = now + seconds;
    return true;
}
```

Notes:

- Use a per-action or per-operation dictionary when different actions need independent limits (for example stream swaps and state toggles).
- `Rpc.Caller` can be null for offline/host-local invocations, so `Guid.Empty` is the local fallback bucket. Remote calls carry a real `Connection.Id`; do not replace that key with a client-supplied value.
- `Time.Now` can reset on a new Play session. For component-scoped dictionaries created per scene this is not an issue; for static timestamp caches, also require `age >= 0f` and clear in `OnAwake`/`OnStart`/`OnDisabled`.
- Do not use cooldowns as the only validation: validate input and ownership first or alongside the cooldown.
- Clear all per-connection maps in `OnDisabled` and `OnDestroy` to avoid stale entries across hotloads/disable cycles.

## Disconnect Cleanup

Implement `Component.INetworkListener` and remove that connection's cached cooldown/state entries in the host-side `OnDisconnected` callback. Also release any host-side ownership or occupancy tied to that connection.

```csharp
public sealed class SyncedSwitch : Component, Component.INetworkListener
{
    readonly Dictionary<Guid, float> _toggleCooldowns = new();

    public void OnDisconnected( Connection connection )
    {
        if ( connection is null )
            return;

        _toggleCooldowns.Remove( connection.Id );
        // Release host-side seats/props/claims owned by this connection here,
        // then broadcast the resulting state if visually relevant.
    }

    protected override void OnDisabled()
    {
        _toggleCooldowns.Clear();
    }

    protected override void OnDestroy()
    {
        _toggleCooldowns.Clear();
    }
}
```

`OnDisconnected` is a host-side notification. Do not access `Rpc.Caller` there, do not assume the departing player's objects are still valid, and make cleanup idempotent because disable/destroy paths may also clear the same maps.

## Async Safety and Stale Requests

Destroyed engine objects are not always C# `null`. After **every** `await`, check `.IsValid()` before touching the component, its `GameObject`, scene children, or any cached component reference:

```csharp
async Task LoadTextAsync( string url, int requestId )
{
    string body = null;
    var failed = false;

    try
    {
        body = await Http.RequestStringAsync( url );
    }
    catch
    {
        failed = true;
    }

    if ( !this.IsValid() )
        return;

    if ( requestId != _requestId || !string.Equals( url, _appliedUrl, StringComparison.Ordinal ) )
        return;

    if ( failed || body is null )
    {
        SetErrorStatus();
        return;
    }

    ApplyParsedContent( body );
}
```

Rules:

- Prefer `async Task` for component work and call it with `_ = LoadTextAsync( ... )`; catch all exceptions inside the async method so fire-and-forget work cannot escape unobserved. Use `async void` only for UI event handlers and still wrap awaited work in `try/catch`.
- Keep RPC handlers synchronous. If an RPC must trigger async work, start it after validation/state updates and guard its completion with validity and request-id checks.
- Revalidate every cached reference after an await. A single `this.IsValid()` proves the component, but any separately cached child/component/GameObject may also need `.IsValid()`.
- Increment a monotonically increasing request id whenever the input changes, is explicitly cleared, or the component is disabled/destroyed. Capture the id and normalized key before the await.
- After awaiting, verify `this.IsValid()`, the request id, and the current key/url before mutating state, parsing into live fields, updating HUD status, or showing a toast. Stale failures must not toast or overwrite newer content.
- Reset loading state, status, cues, and applied keys in `OnDisabled`/`OnDestroy`, and increment the request id there so in-flight work is invalidated.
- If retrying the same input after failure should be possible, do not early-return solely on "same URL"; expose an explicit retry/force path or clear the applied key on failure.

## Host Review Checklist

- [ ] Every client-triggered mutation reaches the host via `[Rpc.Host]`.
- [ ] State-apply broadcasts are marked `[Rpc.Broadcast( NetFlags.HostOnly )]`.
- [ ] Durable state is in `[Sync]` and late joiners reconcile on start/update.
- [ ] Every RPC parameter is length/range/scheme/ownership validated on the host.
- [ ] Cooldowns use `Dictionary<Guid, float>` with `Rpc.Caller?.Id`; no `Connection` keys (SB3002).
- [ ] `OnDisconnected` removes the departing `connection.Id` and releases host-side claims.
- [ ] Cooldown/state maps clear in `OnDisabled`/`OnDestroy`.
- [ ] Every `await` is followed by `.IsValid()` plus request-id and key/url checks.
