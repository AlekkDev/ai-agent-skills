# Editor Verification and Launch

Use this reference for build-vs-runtime verification, safe S&box Editor launch/attachment, and the single-Editor lock.

> **Windows + PowerShell 5.1:** All CLI examples assume Windows and Windows PowerShell 5.1. PowerShell 5.1 strips double quotes from native arguments; escape embedded JSON quotes as shown (`'{\"minimumLevel\":\"Warn\"}'`). Invoke `sbox-cli.exe` with its full path, not via `PATH` search.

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

- Pass the **exact `.sbproj` file path**, never the parent project folder; passing the folder causes a blocking "Could not open project file" popup.
- Use the canonical uppercase drive letter (for example `C:\...`, never lowercase `c:\...`). Lowercase drive paths have caused Windows asset-staging bugs (`staging\1\c:\...`) that block generated texture compilation.
- Keep `-mcp` and `-project` in the command line; poll `editor_status` until the Editor is connected before issuing further calls.
- Use `switch_scene` for scenes already open in tabs (`open_scene` only when the scene is not open), and never hand-edit `.scene` JSON.
- Stop Play mode before mutating or saving scene state; mark the edited scene dirty through Editor scripting before `save_scene`. Clean up temporary `run_csharp` scripts and their `.meta` files after use.

## Editor Verification Checklist

- [ ] Static compile verified when needed; runtime verified in Play mode for gameplay/UI/media changes.
- [ ] Console has zero errors; `asset_search` with `compileFailedOnly: true` reports zero failures.
- [ ] Only one Editor/CLI instance; detached launch uses exact uppercase `.sbproj` path.
- [ ] Play mode stopped, scene clean as expected, temp probes and `.meta` files removed.
