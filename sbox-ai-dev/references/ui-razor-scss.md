# UI, Razor, and SCSS

Use this reference for S&box Razor/PanelComponent HUDs, modal overlays, cursor/input ownership, and `BuildHash()` render control.

## Passive HUD Pointer Hygiene

The HUD root and every passive layer must be `pointer-events: none`:

- Root HUD / `ScreenPanel` container
- Crosshair, charge meter, prompt stack
- Hotbar, inventory slots, roster/player list
- Subtitles, captions, toasts, glow/vignette layers
- Any decorative or read-only overlay

Only an **active** modal backdrop and its dialog opt into `pointer-events: all`. A visible HUD panel with `pointer-events: all` can unlock the mouse cursor and block first-person look input (`Input.AnalogLook`).

```scss
.hud-root
{
    position: absolute;
    inset: 0;
    pointer-events: none;
}

.hud-passive-layer,
.hud-subtitle-pill,
.hud-prompt-stack,
.hud-hotbar,
.hud-toast
{
    pointer-events: none;
}

.modal-backdrop
{
    position: absolute;
    inset: 0;
    pointer-events: all;
}

.modal-surface
{
    pointer-events: all;
}
```

Hygiene rules:

- Render modals conditionally with `@if ( isOpen )` rather than leaving an invisible/full-screen interactive panel mounted. Remove or keep `pointer-events: none` on any hidden overlay so it cannot capture clicks.
- Set `pointer-events: none` explicitly on passive overlays even though the root already sets it; this makes the guarantee local and survives partial DOM reuse.
- Apply `pointer-events: all` on the backdrop and dialog surface (and explicitly on custom resizable/drag areas if needed). Do not put `pointer-events: all` on a broad HUD wrapper.
- Audit SCSS with a search for `pointer-events: all`: every hit should belong to an active modal or an explicit modal control, never a passive HUD element.
- Use local-only checks (`if ( IsProxy ) return;`) around cursor and HUD input handling. A remote proxy must not drive another player's cursor.

## Cursor Ownership

Never use `Mouse.Visible = false`: it is obsolete and maps to `MouseVisibility.Auto` (not hidden). Use explicit visibility and cursor type:

```csharp
static void SetGameplayCursor()
{
    Mouse.Visibility = MouseVisibility.Hidden;
    Mouse.CursorType = "none";
}

static void SetModalCursor()
{
    Mouse.Visibility = MouseVisibility.Visible;
    Mouse.CursorType = "default";
}

static void RestoreCursor()
{
    Mouse.Visibility = MouseVisibility.Auto;
    Mouse.CursorType = "";
}
```

- Restore the cursor in `OnDisabled` and `OnDestroy` (guarded for the local player) so a disabled HUD or closed Play session never leaves the cursor locked or hidden.
- If gameplay normally hides the cursor, closing a modal returns to the hidden/none pair; if no first-person capture is active, return to `Auto`/empty.
- Track the last applied UI state (`_uiCursorOpen`) and only change cursor visibility on transitions; avoid touching it every frame.
- While any modal or settings panel is open, suppress gameplay input (look/interaction/attack/cinema shortcuts) and optionally disable `PlayerController.UseInputControls`. If disabling `UseInputControls`, clear ducking state with `UpdateDucking( false ); IsDucking = false; DuckButton = string.Empty;` and restore the duck button on close.

## BuildHash() Render Discipline

S&box Razor panels compare the integer returned by `BuildHash()` to decide whether to rebuild the tree. Treat it as a cheap, deterministic hash of **all rendered state**:

```csharp
protected override int BuildHash()
{
    RefreshSnapshot();

    var hash = 17;
    hash = hash * 31 + ( _isOpen ? 1 : 0 );
    hash = hash * 31 + ( _isSettingsOpen ? 1 : 0 );
    hash = hash * 31 + ( _statusText?.GetHashCode() ?? 0 );
    hash = hash * 31 + ( _statusIsError ? 1 : 0 );
    hash = hash * 31 + ( _inputText?.GetHashCode() ?? 0 );
    hash = hash * 31 + _visibleRowCount;
    hash = hash * 31 + ( _isToastVisible ? 1 : 0 );
    hash = hash * 31 + (int)MathF.Round( _volume * 100f );
    return hash;
}
```

Rules:

- `RefreshSnapshot()` should gather values from cached references without scene-wide scans. Cache component lookups and re-resolve only when missing or invalid (`if ( !_target.IsValid() ) _target = ...`). Never call `GetAllComponents` or allocate lists/strings on every build tick.
- Hash every field that changes visible output: booleans, enum/int buckets, string values, counts, list row fields when visible, modal open flags, input text, status/error state, selected tab/slot, and transient visibility flags.
- Quantize floats to displayed precision (for example `MathF.Round( value * 100f )` for percentages) or bucket meters so tiny continuous changes do not force a rebuild every frame. For list data, include both count and each rendered row's fields.
- Include time-windowed derived booleans (toast visible, timer expired, prompt visible) so the hash changes exactly when they flip. Do not hash raw `Time.Now` unless continuous animation is genuinely required; that rebuilds every frame.
- If a `TextEntry` value can change from outside the control (for example a Clear button or modal reset), include that string in `BuildHash()` so the rerender pushes the new value back to the control.
- `BuildHash()` runs on the render tick. Keep it side-effect free apart from refreshing the snapshot; do not start network requests, mutate game state, or trigger audio there.
- Static UI state can outlive a Play session. `Time.Now` restarts near zero on a new session, so static timestamp caches must check `age >= 0f && age < window` and clear in `OnAwake`/`OnStart`/`OnDisabled`.
- Scene/component references cached on the panel can become invalid across respawns/hotloads. Validate with `.IsValid()` in the snapshot refresh and clear stale state in `OnDisabled`/`OnDestroy`.

## Modal Input and Focus Safety

Centralize modal state so every open/close path behaves consistently. A minimal state model is a shared `IsUiOpen` flag (modal open or settings open) that gates gameplay input, cursor state, HUD shortcuts, and cinematic overlays.

### Opening

1. Refuse to open if a modal is already open, or close the conflicting sibling modal/settings first so only one interactive surface owns input.
2. Capture the current input targets and initialize fields from live state. Validate target component references with `.IsValid()` before opening.
3. Raise the "any UI open" flag immediately, before the first render/focus attempt.
4. Focus the primary `TextEntry` once after the modal exists:

```csharp
if ( !_focusRequested && _primaryInput is not null && _primaryInput.IsValid )
{
    _focusRequested = _primaryInput.Focus(); // Focus() returns bool
}
```

`@ref` fields are null before the first render; never assume a ref exists on the same frame the modal opens. Do not retry `Focus()` forever if it returns false; try again on a later update tick only while the modal is still open and the ref is valid.

### While Open

- Check `if ( Input.EscapePressed )` first. Close the modal, then set `Input.EscapePressed = false` so the same press cannot also toggle another menu in the same frame.
- Clear click-through gameplay input in close/submit/cancel handlers with `Input.Clear( "Attack1" )` (and any other binding used by the opener/confirm click) so the click that dismissed the modal does not also swing/use/fire on the first frame back in gameplay.
- Consume Escape and suppress clicks in **every** close path (button, backdrop action, keyboard shortcut, sibling menu opening, target becoming invalid). The stock `Input.EscapePressed` property exists without adding an `Input.config` action.
- Disable gameplay keyboard shortcuts while UI is open and guard UI input code with `if ( IsProxy ) return;` so only the local player drives focus/cursor/modal state.
- Validate the modal's target device/component with `.IsValid()` before applying changes. If it was destroyed while the modal was open, show an inline error or close cleanly instead of applying to a stale reference.

### Closing

Use one close path so focus, cursor, and static state always reset together:

```csharp
void CloseModal()
{
    IsOpen = false;
    _focusRequested = false;
    Sandbox.UI.InputFocus.Clear();
    Input.EscapePressed = false;
    Input.Clear( "Attack1" );
    RestoreCursorToGameplayState();
    ClearTransientModalFields();
}
```

- `Sandbox.UI.InputFocus.Clear()` is required on close; otherwise the hidden/removed `TextEntry` can retain keyboard focus and swallow gameplay input.
- Clear stale target refs, input buffers, status/error text, and toast state on close and in `OnStart`/`OnDisabled`/`OnDestroy`.
- Reset focus flags on close and on disable so reopening focuses the field fresh.
- Keep modal helpers static only if they are cleared on Play-session start; instance/scene-local state is safer for target references and input buffers.
- When a submit handler applies to a networked component, validate the target and handle synchronous rejection before showing a success toast; a stale "sent" message over a failed apply is misleading.

## Review Checklist

- [ ] Root and every passive HUD layer are `pointer-events: none`.
- [ ] Only active modal backdrops/dialogs use `pointer-events: all`; closed modals are unmounted or inert.
- [ ] Cursor uses `Mouse.Visibility` + `Mouse.CursorType`; no `Mouse.Visible = false`; restored in `OnDisabled`/`OnDestroy`.
- [ ] `BuildHash()` hashes every rendered value, caches lookups, avoids scene scans/allocs, and quantizes floats.
- [ ] Static timers/UI caches guard `Time.Now` resets and clear on lifecycle cleanup.
- [ ] Modal open focuses a valid `TextEntry` once; close clears `InputFocus`, resets focus flag, consumes Escape, and suppresses click-through.
- [ ] All modal open/close paths leave `IsUiOpen`, cursor, and input state consistent.
