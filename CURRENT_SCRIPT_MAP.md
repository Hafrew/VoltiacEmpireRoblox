# Voltiac Empire Current Script Map

## Project Root

`C:\Users\darre\Documents\New project 4`

This repo is a Rojo-managed Roblox project. The main project file is:

`default.project.json`

## Rojo Tree

Rojo currently maps these services:

- `ReplicatedStorage`
  - `TycoonShared` from `src/shared/TycoonShared`
  - `Packages` from `Packages`
  - `$ignoreUnknownInstances = true`
  - Studio-authored `TycoonModelAssets` is preserved as an unknown instance.
- `ServerScriptService`
  - `TycoonServer` from `src/server/TycoonServer`
- `ServerStorage`
  - `$ignoreUnknownInstances = true`
  - `TycoonWorldBuilder` creates or repairs `TycoonTemplates` during Play.
- `Workspace`
  - `$ignoreUnknownInstances = true`
  - `TycoonWorldBuilder` creates or repairs `TycoonSlots` and `ActiveTycoons` during Play.
  - Studio-authored `TycoonSlots` and `ActiveTycoons` are preserved as unknown instances.
- `StarterGui`
  - `VoltiacHud` from `src/client/VoltiacHud`
  - `VoltiacSaveSlots` from `src/client/VoltiacSaveSlots`
  - `$ignoreUnknownInstances = true`

Important: generated runtime folders and models appear when the server runs in Play mode. They do not appear just because the Rojo plugin connects in edit mode.

## Source Inventory

Current first-party source under `src` and `test`:

| File | Approx lines | Role |
|---|---:|---|
| `src/server/TycoonServer/ButtonService.luau` | 912 | Builds purchase pads, clones production models from `ReplicatedStorage.TycoonModelAssets`, handles button purchases, keeps ManualMine special, and builds config-driven machine prompts/status/action points. |
| `src/server/TycoonServer/OreworksService.luau` | 966 | Server-authoritative Voltage Oreworks layer: Voltage reactor prompts, guided ore spawning/movement, live ore value labels, Arc Amplifier charge, collector rewards, Overvolt Surge, and ore cleanup. |
| `src/server/TycoonServer/PlayerDataService.luau` | 474 | DataStore save/load, two save slots, session state, autosave, persistent RNG layer fields, Voltage fields, and Studio-only save-slot/DataStore fallbacks for testing. |
| `src/server/TycoonServer/EconomyService.luau` | 408 | Income, pricing, rebirth cost, producer tier multipliers, income tick scheduler, and visual-only tick earn remote. |
| `src/server/TycoonServer/UpgradeService.luau` | 272 | Permanent upgrades, automation, post-rebirth preservation. |
| `src/server/TycoonServer/TycoonWorldBuilder.luau` | 247 | Creates/repairs missing world structure and the fallback tycoon template. |
| `src/server/TycoonServer/VoltiacTycoonBootstrap.server.luau` | 283 | Server entrypoint and player lifecycle coordinator, including Oreworks boot/cleanup hooks. |
| `src/client/VoltiacSaveSlots/SaveSlotClient.client.luau` | 287 | Save-slot selection UI with high display order, diagnostics, load-failed handling, and client fallbacks for missing or empty slot snapshots. |
| `src/client/VoltiacHud/VoltiacHudClient.client.luau` | 1101 | Main cash/rebirth/Voltage HUD with collapsible bottom-left Shop/RNG/Status tabs, RNG controls, machine current-value inspector, and local earned-cash popups. |
| `src/client/VoltiacHud/DeveloperToolsClient.client.luau` | 210 | Owner/developer-only HUD bar for adding test currencies and confirming current-slot resets. |
| `src/client/VoltiacPromptClient.client.luau` | 206 | Custom fixed-size proximity prompt renderer for ManualMine, machine interactions, RNG/Oreworks prompts, and purchase pads. |
| `src/client/VoltiacLoadingClient.client.luau` | 785 | ReplicatedFirst loading screen with asset preload, movement freeze, skip button, fade cleanup, and an 8-second hard timeout so save slots are not blocked by Studio preload/API stalls. |
| `src/server/TycoonServer/RngService.luau` | 424 | Server-authoritative RNG layer unlock, manual rolls, producer tier upgrades, live producer tier model attributes, and RNG Core prompt rendering. |
| `src/server/TycoonServer/DeveloperToolsService.luau` | 194 | Server-authoritative developer actions for currency grants, RNG Points grants, and self data reset. |
| `src/shared/TycoonShared/Config/UpgradeCatalog.luau` | 178 | Permanent upgrade definitions. |
| `src/server/TycoonServer/RebirthService.luau` | 196 | Rebirth validation and reset flow. |
| `src/server/TycoonServer/CurrencyService.luau` | 244 | Cash and Voltage mutations, leaderstats/stat values, RNG Points replication, and replicated player attributes. |
| `src/shared/TycoonShared/Config/ButtonCatalog.luau` | 382 | Button definitions, model template paths, optional `MachineInteractions`, and initial Voltage Oreworks button entries. |
| `src/shared/TycoonShared/Config/OreworksConfig.luau` | 229 | Voltage Oreworks tuning for Voltage, ore limits, tier roll tables, rewards, Arc Amplifier, Overvolt Surge, guided path, and future upgrade stubs. |
| `src/server/TycoonServer/TycoonSlotService.luau` | 102 | Slot assignment and release. |
| `src/server/TycoonServer/TycoonService.luau` | 88 | Clones and clears player tycoon models. |
| `src/server/TycoonServer/PlayerSpawnService.luau` | 61 | Respawn location and teleport-to-tycoon behavior. |
| `src/shared/TycoonShared/Remotes.model.json` | 85 | RemoteEvent definitions. |
| `src/shared/TycoonShared/Config/RngConfig.luau` | 73 | RNG layer unlock cost, roll reward, cooldown, tier rarity, and tier multiplier config. |
| `src/shared/TycoonShared/Config/EconomyConfig.luau` | 59 | Economy tuning constants plus developer-tool access settings. |
| `src/shared/TycoonShared/Config/Layer1Config.luau` | 17 | Folder names, slot IDs, max players, debug flag. |
| `test/rng_layer.spec.luau` | 93 | Focused RNG layer data, unlock, tier, and multiplier checks. |
| `test/sample.spec.luau` | 8 | Smoke test only. |

## Server Boot Order

`VoltiacTycoonBootstrap.server.luau` is the only server entrypoint.

Startup order:

1. Load shared config and catalogs from `ReplicatedStorage.TycoonShared`.
2. Require all server service modules.
3. `TycoonWorldBuilder.Ensure(Config)`
   - Creates `Workspace.TycoonSlots` if missing.
   - Creates `Workspace.ActiveTycoons` if missing.
   - Creates `ServerStorage.TycoonTemplates.VoltiacTycoonTemplate` if missing.
   - Creates fallback template contents: `Pivot`, `BasePlate`, `BuildPadGlow`, grid lines, `Buttons`, `Production`, `Metadata`, `PlayerSpawn`, and `OwnerSign`.
4. Wait for `ReplicatedStorage.TycoonModelAssets.Build_*` when production models are purchased.
5. Initialize slot, tycoon, currency, economy, button, spawn, RNG, Oreworks, upgrade, and rebirth services.
6. Wire `ButtonService.SetOreworksService(OreworksService)` so production rebuilds/purchases refresh Oreworks prompts and loops, and wire `RebirthService.SetOreworksService(OreworksService)` so rebirth clears active ores.
7. Initialize `DeveloperToolsService` after rebirth/upgrade/RNG/Oreworks services so reset and grant actions can resync HUD, tycoon stats, upgrades, rebirth attributes, RNG Core, Oreworks, and ManualMine.
7. Start autosave.
8. Connect player lifecycle and save-slot remotes.

## Player Flow

1. Player joins.
2. Server assigns an open slot through `TycoonSlotService`.
3. Server sends `SaveSlotsSnapshot`.
   - In Studio only, `PlayerDataService` falls back to temporary new-slot metadata if DataStore metadata calls fail.
   - The client also shows temporary fallback choices if no snapshot arrives after a short timeout.
4. Client shows `VoltiacSaveSlots` above other UI and hides `VoltiacHud`.
5. Player chooses Slot 1 or Slot 2.
6. Server validates the slot with `PlayerDataService.NormalizeSlotIndex`.
7. Server loads data with `PlayerDataService.LoadPlayerAsync(player, slotIndex)`.
   - In Studio only, failed DataStore loads fall back to temporary default data so Play testing can continue without API access.
8. Server initializes currency, upgrades, tycoon model, production buttons, spawn, rebirth/RNG attributes, Oreworks hooks, income loop, RNG Core, and automation.
9. Server sends `SaveSlotSelected` with `Status = "Loaded"`.
10. Client enables the HUD and hides the slot picker.

## HUD Tabs

`VoltiacHudClient.client.luau` uses one shared bottom-left `TabPanel` so the rebirth shop and RNG layer no longer overlap. It starts collapsed as a slim tab bar, opens with a short size tween when a tab is selected, closes through the `X` button, and also closes when the player taps the already-open tab again. The tabs are:

- `Shop`: permanent rebirth upgrade purchases.
- `RNG`: RNG layer lock/unlock state, RNG Points, and manual RNG roll controls/results.
- `Status`: bought-machine list plus per-machine details.

The `Status` tab reads the local player's active tycoon from `Workspace.ActiveTycoons`, scans built models under its `Production` folder, and combines model attributes with `ButtonCatalog`, `EconomyConfig`, and `RngConfig` to show requirements, machine kind, base income or base click value, current boosted output value, RNG tier multiplier, interaction points, and template path.

Passive income ticks fire the visual-only `IncomeTickEarned` remote after server cash is granted. The HUD client splits that tick across currently built producer models and creates short-lived local `BillboardGui` `+Cash` popups above each machine. `ManualMineActivated` also drives a local popup above the Manual Mine for click or automation earnings.

## Runtime Structure

The project self-heals the minimum world structure needed to run, while production models come from Studio-authored assets:

```text
Workspace
  TycoonSlots
    Slot1
    Slot2
    Slot3
    Slot4
  ActiveTycoons

ServerStorage
  TycoonTemplates
    VoltiacTycoonTemplate
      Pivot
      BasePlate
      BuildPadGlow
      GridLine*
      Buttons
      Production
  Metadata
  PlayerSpawn
  OwnerSign
  RngLayer
    RngRollMachine
  Oreworks
    Ores
ReplicatedStorage
  TycoonModelAssets
    Build_ManualMine
    Build_BasicDropper
    Build_ScrapDropper
    Build_CopperConductor
    Build_ScrapRefiner
    Build_VoltageRelay
    Build_TransformerBank
    Build_ScrapYardZone
    VoltCoreReactor
    Build_OreworksFoundation
    Build_OreConveyor
    Build_OreCollector
    Build_VoltageOreDropper
    Build_ArcAmplifier
```

Custom Studio-made slots, templates, and production models can still be used. The world builder only fills in missing world pieces by name.

## Machine Interactions

`ButtonCatalog` can now attach optional `MachineInteractions` arrays to purchased non-ManualMine machines. `ButtonService` reads that config when the production model is built and creates:

- a `MachineInteractionPrompt` for owner-only operator assists,
- a `MachineStatusGui` with ready/success/cooldown text,
- a fallback `InteractionPoint_<Id>` part when the Studio model does not already contain a named interaction point,
- a simple server-side action reward currently shaped as an income-based cash burst with cooldown.

`ManualMine` still uses its separate `ManualMinePrompt` and click detector path. The first interactive machines are `BasicDropper`, `ScrapDropper`, `CopperConductor`, and `ScrapRefiner`.

Rebirth-shop automation is intentionally capped to early progression. `AutoBuyBasic` only targets the first five button IDs (`ManualMine`, `BasicDropper`, `ScrapDropper`, `CopperConductor`, `ScrapRefiner`), and `UpgradeService.ApplyRebirthReset` uses `EconomyConfig.RebirthPreservedButtonIndexLimit = 5` so maxed preservation upgrades cannot restore late zone chains or Oreworks prerequisites for free.

All first-party proximity prompts now render through `VoltiacPromptClient`'s compact custom prompt UI. Purchase prompts, ManualMine, machine interactions, RNG, and Oreworks prompts use fixed pixel sizing, a capped visible prompt count, and tighter prompt max distance to avoid distant prompt clutter filling the screen.

## RNG Layer

The RNG layer is a small content expansion gated by a one-time `3` Rebirth Point spend through `RequestRngLayerUnlock`. Once unlocked, `RngService` builds a server-owned `RngRollMachine` under the player's active tycoon `RngLayer` folder and exposes both a prompt and HUD button for manual rolls.

Each roll grants `+1 RngPoints`, selects an eligible producer, rolls a tier from normalized halving weights (`60`, `30`, `15`, `7.5`, ...), and stores the best tier per producer in `data.ProducerTiers`. Producer tiers multiply that producer's base income contribution through `EconomyService.CalculateBaseIncomeGain`; Tier 0 is `1.00x`, Tier 1 is `1.10x`, Tier 2 is `1.20x`, etc. RNG layer state, RNG Points, and producer tiers survive rebirth and are cleared by a developer reset.

## Voltage Oreworks

Voltage Oreworks is Layer 2. It does not replace Manual Mine, passive income, rebirths, Rebirth Points, permanent upgrades, RNG Points, producer tiers, or machine interactions.

New persistent data fields:

- `Voltage`
- `VoltageCapacity`

`CurrencyService` owns server-authoritative Voltage mutation through `AddVoltage`, `SetVoltage`, and `SpendVoltage`, clamps Voltage to capacity, and replicates `Voltage` / `VoltageCapacity` as player attributes plus `VoltiacStats` values. The main HUD shows a small `Voltage: current/capacity` row, and the developer tools currency picker can grant Voltage for testing.

The existing `PowerYardGate` button is now tagged as the `Reactor` role and still builds the `Volt Core Reactor`. When that model is present, `OreworksService` attaches an owner-only reactor prompt that generates Voltage with config-driven cooldown and capacity rules.

Initial Layer 2 buttons in `ButtonCatalog`:

- `OreworksFoundation`
- `OreConveyor`
- `OreCollector`
- `VoltageOreDropper`
- `ArcAmplifier`

All have Studio model template paths under `ReplicatedStorage.TycoonModelAssets`, but `ButtonService` falls back to generated placeholder models when those assets do not exist yet. `OreworksService` then adds functional fallback role parts and prompts to the built models.

The V1 loop is semi-physical and guided for stability:

- Dropper consumes config-driven Voltage each roll and shows the current cost in-world plus in the HUD Status details.
- Effective ore tier uses `data.ProducerTiers.VoltageOreDropper` when available, clamped to tiers 1-8. No RNG tier means Tier 1.
- Roll odds live in `OreworksConfig.RollTables`.
- `Nothing` creates no ore.
- `CashOre`, `CurrencyOre`, and `SuperOre` spawn anchored ore parts under `tycoon.Oreworks.Ores`.
- Ores move along a server-guided path from dropper to Arc Amplifier to collector in the far-left lower strip of the tycoon plot so the line stays away from the existing machine grid.
- Each spawned ore gets a small server-owned value billboard showing ore tier, cash value, RNG reward if any, and multiplier. The billboard and ore value attributes update when the Arc Amplifier boosts the ore.
- Arc Amplifier charge is increased by prompt/click interaction, decays after the player stops interacting, and applies once per ore.
- Collector grants server-side cash/RNG rewards and triggers Overvolt Surge for `SuperOre`.
- Overvolt Surge refreshes/caps a server timer and boosts dropper speed by 50% while active.

Safety limits and cleanup live in `OreworksConfig` / `OreworksService`: max ores per player, max ores server-wide, ore lifetime cleanup, out-of-bounds cleanup, collector debounce, Arc interaction debounce, cleanup on player leave, cleanup on tycoon rebuild, and active-ore cleanup on rebirth. Voltage resets on rebirth in V1; future preservation/automation upgrades are listed as stubs in `OreworksConfig.FutureUpgradeStubs`.

## Remote Events

| Remote | Direction | Used by |
|---|---|---|
| `RequestSaveSlot` | Client to server | Save slot picker asks server to load a slot. |
| `SaveSlotsSnapshot` | Server to client | Server sends save metadata. |
| `SaveSlotSelected` | Server to client | Server reports loading/loaded status. |
| `SaveSlotLoadFailed` | Server to client | Server reports load or slot errors. |
| `CashChanged` | Server to client | Currency sync for HUD. |
| `IncomeTickEarned` | Server to client | Visual-only signal after passive cash is granted so the HUD client can animate per-machine `+Cash` popups. |
| `DeveloperActionResult` | Server to client | Developer tools bar success/failure status. |
| `ButtonPurchased` | Server to client | HUD refresh signal. |
| `PurchaseFailed` | Server to client | HUD refresh/failure signal. |
| `ManualMineActivated` | Server to client | HUD refresh signal after server-side manual mine activation. |
| `RequestRebirth` | Client to server | HUD rebirth button. |
| `RequestDeveloperAction` | Client to server | Developer tools bar asks server to add Cash/Rebirths/RebirthPoints/RngPoints/Voltage or reset the current save slot. |
| `RequestRngLayerUnlock` | Client to server | HUD asks server to spend 3 RP and unlock the RNG layer. |
| `RequestRngManualRoll` | Client to server | HUD asks server to run one RNG Core manual roll. |
| `RngActionResult` | Server to client | RNG unlock/roll success or failure status plus last roll details. |
| `RebirthCompleted` | Server to client | HUD refresh/success signal. |
| `RebirthFailed` | Server to client | HUD refresh/failure signal. |
| `RequestUpgradePurchase` | Client to server | Shop tab asks server to buy a permanent rebirth upgrade. |
| `UpgradePurchased` | Server to client | HUD refresh/success signal. |
| `UpgradePurchaseFailed` | Server to client | HUD refresh/failure signal. |

## Current Gaps

- RNG Core is code-generated for now. A custom Studio-authored model can replace the placeholder later if desired.
- `test/sample.spec.luau` is still only a smoke test, but `test/rng_layer.spec.luau` now covers the new RNG layer rules.
- Wally packages `Promise`, `Signal`, and `Trove` are installed but not used by first-party source.
- `Debug = true` is still enabled in `Layer1Config.luau` and `EconomyConfig.luau`.
- `EconomyConfig.DeveloperUserIds` is empty; user-owned places still allow `game.CreatorId`, but group-owned places should add the owner's Roblox user id explicitly.
- `ReplicatedStorage.TycoonModelAssets` is Studio-authored and not Rojo-owned yet, so keep the `.rbxl` saved after asset edits.
- Runtime machine generation is gone; the world builder is still present for slots and tycoon template safety.
- Machine interaction points can be made cleaner later by adding named `BasePart`s to the Studio-authored models; until then, code-generated fallback prompt parts keep the feature usable.
- Voltage Oreworks V1 uses generated fallback role parts and guided anchored ore parts. Custom Studio models can replace `Build_OreworksFoundation`, `Build_OreConveyor`, `Build_OreCollector`, `Build_VoltageOreDropper`, and `Build_ArcAmplifier` later without changing the service contract.
- `voltiac_empire_report.md` is older than the current code and should be treated as stale until rewritten.

## Honest Structure Assessment

The structure is moderately overcomplicated for the current gameplay surface.

The good part: the core service split is understandable. Data, currency, economy, buttons, upgrades, rebirths, slots, spawning, and tycoon lifecycle are separated in a reasonable way. The bootstrap order is explicit. The config/catalog approach is good for a tycoon.

The rough part: the project is carrying production-style architecture while the actual playable feature set is still small. There are 10+ server modules, 15 remotes, runtime world generation, runtime machine generation, save slots, rebirth upgrades, a tabbed upgrade/RNG/status HUD, local income popup animation, and automation, but only one layer, minimal tests, and no source-owned visual assets. That mismatch makes debugging feel heavier than the game currently needs.

The most complicated part is not the economy. It is asset/world ownership:

- Some things are Rojo-owned.
- Some things are runtime-generated.
- Some things may exist only in the `.rbxl` place.
- Some expected things now get auto-created if missing.

That flexibility helps you keep moving, but it also makes it harder to answer "where does this object come from?"

## Recommended Simplification Path

Do these before adding more features:

1. Decide whether to keep assets Studio-authored or move them into Rojo-owned model files later.
   - Current code clones `ReplicatedStorage.TycoonModelAssets.Build_*`.
2. Add real tests.
   - Start with economy pricing, slot normalization, rebirth reset, and button requirement logic.
3. Build or remove upgrade UI.
   - Server upgrade logic exists, but players cannot use it cleanly yet.
5. Remove unused dependencies or start using them intentionally.
   - `Trove` would be useful for connection cleanup.
   - `Promise` and `Signal` are currently extra weight.
6. Turn `Debug` off before publishing.
7. Keep `CURRENT_SCRIPT_MAP.md` updated whenever boot order, runtime structure, or remotes change.

## Safe Rojo Workflow

For anything inside these folders:

```text
src/server
src/client
src/shared
```

edit through Codex, VS Code, or another file editor. Do not edit Rojo-managed scripts directly in Studio unless it is an emergency.

Validation commands:

```powershell
stylua src test
stylua --check src test
selene src test
rojo build default.project.json --output "$env:TEMP\VoltiacEmpire-check.rbxl"
```

Start Rojo:

```powershell
rojo serve default.project.json --port 34872
```

Connect the Studio Rojo plugin to:

```text
localhost:34872
```
