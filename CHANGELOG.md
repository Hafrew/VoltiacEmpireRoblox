# Voltiac Empire Changelog

All notable changes to Voltiac Empire are documented here.

## [Unreleased] - 2026-05-05

### Added

- Added Manual Mine click diagnostics that print the player, mine name, earned cash, and source (`Manual` or `AutoMine`) whenever mining is attempted.
- Added a larger base/grid layout for the new 2x2 progression machines, using the Studio-authored `TycoonModelAssets` machine models instead of generated placeholder builds.
- Added config-driven semi-autonomous machine interaction points for current non-ManualMine machines, including owner-only prompts, status text, cooldowns, and simple cash actions.
- Added the RNG layer mini milestone with `RngPoints`, a one-time `3` Rebirth Point unlock, server-authoritative manual RNG rolls, producer tiers, and producer tier income multipliers.
- Added a collapsible bottom-left HUD tab system for `Shop`, `RNG`, and `Status` so the rebirth shop and RNG layer no longer overlap.
- Added a `Status` tab that lists bought machines and shows base income or base click value, current boosted output value, tier/multiplier details, interactions, requirements, and template path.
- Added visual `+Cash` popups above machines for passive income ticks and Manual Mine earnings.
- Added an owner-only developer tools bar for granting test currencies, including `RngPoints`, and resetting your current save data through server-authoritative actions.
- Added Voltage Oreworks as a Layer 2 V1 progression loop with server-authoritative Voltage, the existing Volt Core Reactor as a generator, Oreworks foundation/conveyor/collector/dropper/Arc Amplifier buttons, guided ore parts, tiered ore rolls, collector rewards, and Overvolt Surge.
- Added `OreworksConfig` for Voltage capacity/generation, ore limits, tier roll odds, ore rewards, Arc Amplifier charge/decay, Overvolt Surge tuning, guided path settings, and future rebirth-upgrade stubs.
- Added `OreworksService` for Voltage dropper ticking, ore spawning/movement/cleanup, Arc Amplifier one-time ore upgrades, SuperOre surge handling, and player leave/rebirth cleanup.
- Added Voltage to player data, replicated attributes, the main HUD stat panel, and developer currency grants.

### Changed

- Set Manual Mine back to `$10` per click and raised its manual click cap to `8` clicks per second.
- Toned down neon-heavy tycoon visuals by muting grid/base glow materials and reducing neon intensity on cloned model parts.
- Limited rebirth-cost income estimation to the first eight progression buttons so late-game machines do not unexpectedly spike the first rebirth requirement.
- Capped rebirth-shop preservation and basic auto-buy behavior to the first five progression machines so maxed upgrades cannot rebuild the whole non-Oreworks chain for free.
- Updated producer economy recalculation so RNG producer tiers apply during purchases, save reloads, rebirth rebuilds, and developer resets.
- Moved the Oreworks machine/path footprint into the far-left lower strip of the tycoon plot so it no longer runs through the existing machine grid.
- Updated spawned ores with live value billboards that show tier, cash value, RNG reward, and Arc multiplier after upgrading.
- Updated Voltage Ore Dropper status text and HUD Status details to show the exact Voltage cost per roll.
- Updated purchase pads to use the compact custom proximity prompt UI, with fixed prompt sizing and a capped visible prompt count to reduce on-screen overlap.
- Tagged `VoltageOreDropper` as a zero-passive-income producer so the existing RNG producer tier system can improve Oreworks roll odds without adding Layer 1 passive income.
- Updated rebirth reset behavior so active ores are cleared and Voltage resets for V1 while existing Layer 1/RNG preservation remains intact.
- Updated `CURRENT_SCRIPT_MAP.md` with the new RNG, Oreworks, machine interaction, developer tools, tabbed HUD, status inspector, current-value, popup, and remote behavior.

### Fixed

- Fixed Manual Mine custom prompt mounting by moving the custom prompt client into `StarterPlayerScripts`.
- Fixed duplicate Manual Mine prompts by stripping baked `ManualMinePrompt` and `ManualMineClickDetector` instances from cloned Manual Mine assets before attaching the server-owned custom interaction.
- Fixed AutoMine overriding manual mining by marking automation calls as `AutoMine` and keeping them out of the manual click cooldown.
- Fixed the loading screen getting stuck behind Studio asset preload/API issues by adding an `8` second hard timeout and shortening the minimum display time to `3` seconds.
- Fixed Studio test sessions getting stuck before save-slot selection by raising the save-slot UI display order, adding a client fallback if the snapshot never arrives, and allowing Studio-only temporary save data when DataStore calls fail.
- Removed the runtime workshop model builder path now that the machine assets live in the saved `TycoonModelAssets` model set.
- Fixed RNG producer tier rolls so live built machine model attributes update when a producer tier improves.

## [Released] - 2026-05-03

### Added

- Added a standalone `VoltiacLoadingClient` under `ReplicatedFirst` so the game shows a custom loading screen before the normal client scripts replicate.
- Mounted `ReplicatedFirst.VoltiacLoadingClient` in `default.project.json`.
- Added a custom loading experience with the Roblox default loading screen removed, core GUI hidden during load, player movement temporarily frozen, a cinematic blur, animated title treatment, tips, status phases, asset count, progress bar, skip button, and fade-out cleanup.
- Added real asset preloading through `ContentProvider:PreloadAsync` for visual/audio asset instances found under `Workspace` and `ReplicatedStorage`.
- Added `loading_screen.md` documentation explaining how the loading screen works, where it mounts, timing constants, cleanup behavior, tuning points, and Luau cast constraints.
- Added `CURRENT_SCRIPT_MAP.md` as the current Rojo/source map for the project, including service mappings, boot order, runtime-generated folders, remotes, known gaps, and safe Rojo workflow.
- Added `SaveSlotLoadFailed` handling to the save-slot flow so invalid or failed slot loads can report back to the client instead of crashing the server path.
- Added slot normalization support through `PlayerDataService.NormalizeSlotIndex`, including support for numeric slots, numeric strings, and table-shaped remote payloads.

### Changed

- Reworked the button model pipeline so button definitions can point at Studio-authored production assets through `ModelTemplatePath`.
- Updated the Layer 1 button catalog to use `ReplicatedStorage.TycoonModelAssets.Build_*` model paths for all current builds:
  - `Build_ManualMine`
  - `Build_BasicDropper`
  - `Build_ScrapDropper`
  - `Build_CopperConductor`
  - `Build_ScrapRefiner`
  - `Build_VoltageRelay`
  - `Build_TransformerBank`
  - `Build_ScrapYardZone`
- Updated `ButtonService` to clone configured model templates into each player's tycoon production folder instead of generating machine visuals at runtime.
- Updated cloned production models to preserve the configured model identity with `ButtonId`, `Kind`, and `ModelTemplatePath` attributes.
- Updated model placement to pivot cloned templates to each button's configured `BuildPosition`.
- Kept Manual Mine as an interactable special case by attaching click/proximity interactions to the cloned model's `ClickTarget`, primary part, or first available base part.
- Shifted the current asset ownership model: scripts/configs are Rojo-owned, while `ReplicatedStorage.TycoonModelAssets` remains Studio-authored and must be saved in the `.rbxl` place after asset edits.
- Updated the current script map to treat older `voltiac_empire_report.md` claims as stale when they disagree with the current runtime/model-builder setup.

### Fixed

- Fixed model template resolution in `ButtonService.resolveModelTemplate()` so model paths resolve from `ReplicatedStorage` and correctly find `TycoonModelAssets.Build_*`.
- Fixed missing production visuals caused by the old generated/runtime model path logic.
- Fixed Manual Mine interaction setup so a cloned Studio model can still receive the manual click/proximity behavior.
- Fixed the save-slot crash path where `LoadPlayerAsync` could be called without a valid slot and throw `LoadPlayerAsync requires a valid save slot`.
- Hardened `VoltiacTycoonBootstrap` so slot loads are wrapped with `pcall`, invalid slots are rejected early, and failed loads fire `SaveSlotLoadFailed` instead of continuing with broken state.
- Added soft data guards across server gameplay services so premature remotes do not crash when a player has not finished loading session data.
- Hardened remote-driven flows including button purchases, manual mine activation, rebirth requests, and upgrade purchases against missing player data.
- Fixed HUD catalog loading by requiring catalog modules with `pcall(require, module)` instead of calling catalog methods on the `ModuleScript` instance itself.
- Preserved the existing HUD layout while replacing brittle startup/listener logic underneath.
- Rounded cash mutation behavior so internal cash values stay integer-aligned.

### Documentation

- Documented the current source-of-truth layout:
  - `src/server/TycoonServer` maps to `ServerScriptService.TycoonServer`.
  - `src/client/VoltiacHud` maps to `StarterGui.VoltiacHud`.
  - `src/client/VoltiacSaveSlots` maps to `StarterGui.VoltiacSaveSlots`.
  - `src/client/VoltiacLoadingClient.client.luau` maps to `ReplicatedFirst.VoltiacLoadingClient`.
  - `src/shared/TycoonShared` maps to `ReplicatedStorage.TycoonShared`.
- Documented the runtime world structure created or repaired during Play mode, including tycoon slots, active tycoons, and fallback tycoon templates.
- Documented the current remote event set and which client/server flows use each remote.
- Documented the safe Rojo recovery workflow for stale Studio/Rojo sync, including stopping Play mode, stopping Rojo, restoring filesystem source, restarting `rojo serve default.project.json --port 34872`, reconnecting the plugin, and re-verifying live Studio source.
- Documented current architecture gaps: no upgrade purchase UI yet, minimal tests, unused Wally packages, debug flags still enabled, and Studio-owned model assets not yet moved into Rojo-owned source.

### Tooling / Project Setup

- Added Rojo project mapping through `default.project.json`.
- Added project tooling/config files for Rojo/Rokit/Wally/Selene/StyLua/npm support.
- Added `md-to-pdf` as an npm dependency for document export workflows.
- Added a smoke test placeholder under `test/sample.spec.luau`.

### Known Follow-Ups

- Move `ReplicatedStorage.TycoonModelAssets` into a Rojo-owned asset workflow later, or keep a strict rule that Studio model edits must be saved to the place file.
- Add real gameplay tests for slot normalization, button requirements, economy pricing, rebirth resets, and model path resolution.
- Build an upgrade purchase UI or remove/park the unused upgrade remotes until the UI exists.
- Turn off debug flags before publishing.
- Remove unused dependencies or intentionally wire them into cleanup/async patterns.
- Keep `CURRENT_SCRIPT_MAP.md` updated whenever boot order, model ownership, remotes, or runtime folders change.
