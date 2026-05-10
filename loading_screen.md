# Voltiac Loading Screen

Standalone loading screen that runs before the rest of the game replicates.

## Files

- `src/client/VoltiacLoadingClient.client.luau` — the loading screen script (single file, no dependencies).
- `default.project.json` — mounts the script into `ReplicatedFirst` so it runs before any normal client script.

## Why ReplicatedFirst

`ReplicatedFirst` is replicated to clients before the rest of the data model. Roblox immediately runs `LocalScript`s parented there, which lets the loading UI appear instantly while the world is still streaming in.

The script also calls `ReplicatedFirst:RemoveDefaultLoadingScreen()` to suppress the built-in Roblox spinner.

## Timing

| Constant | Value | Purpose |
|---|---|---|
| `MIN_DISPLAY_TIME` | `3` s | Floor for how long the screen stays up, even if assets finish faster. |
| `SKIP_AVAILABLE_AT` | `2` s | Skip button slides in at this mark. |
| `MAX_DISPLAY_TIME` | `8` s | Hard cap so Studio preload/API issues cannot trap the player behind the loader. |
| `FADE_OUT_TIME` | `0.85` s | Final fade duration. |

The progress bar shows the **slower** of (time elapsed / `MIN_DISPLAY_TIME`) and (assets loaded / total assets), then snaps to ready at `MAX_DISPLAY_TIME` if preloading has not finished.

## Behaviour

1. **Hide UI**: removes the default loader and disables core GUIs (Backpack, PlayerList, Health, EmotesMenu, Chat).
2. **Freeze movement**: binds WASD + jump through `ContextActionService` at `High` priority and sinks them. Restored on completion.
3. **Cinematic blur**: adds a `BlurEffect` to `Lighting`, removed on fade-out.
4. **Asset preload**: collects every `Decal`, `Texture`, `ImageLabel`, `ImageButton`, `MeshPart`, `SpecialMesh`, `Sound`, `Animation`, `ParticleEmitter` under `workspace` and `ReplicatedStorage`, then iterates `ContentProvider:PreloadAsync` one at a time so a single failure doesn't block the rest.
5. **Skip / timeout**: button appears at 2 s; once clicked it forces the bar to 100 % and exits the wait loop. If Studio asset preload stalls, `MAX_DISPLAY_TIME` also exits the wait loop.
6. **Cleanup**: tweens the entire UI tree to transparent, restores core GUIs, unbinds movement, destroys the blur and `ScreenGui`.

## Visuals

- Layered background: deep gradient → rotating accent gradient → three drifting glow orbs → vignette.
- Centre column: animated `VOLTIAC` title (gradient + pulsing stroke + float), `E M P I R E` subtitle, status line, progress bar with shimmer sweep, asset-count detail.
- Bottom row: tip carousel (6 tips, fades every 3 s) and skip button.
- Status line cycles through six phases (`INITIALIZING SYSTEMS` → `FINALIZING`) for atmosphere; the actual progress is driven by `PreloadAsync`.

## Tuning

- Add or edit tips in the `TIPS` table at the top of the file.
- Adjust the colour scheme in `PALETTE`.
- Change tick cadence by editing `MIN_DISPLAY_TIME`, `SKIP_AVAILABLE_AT`, or `MAX_DISPLAY_TIME`.

## Known constraints

- Type assertions (`}) :: ClassName`) are valid only when the value is bound to a local; using them as a bare statement is a parse error in Luau (it conflicts with `::label::`). Keep casts on assignment lines only.
