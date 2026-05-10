# Voltiac Empire — Developer Onboarding

Welcome to **Voltiac Empire**, a multi-player Roblox tycoon game. This document is written for a developer who has just joined the project. It explains what the game is, how the code is organized, what each file does, how a player's session flows from join to rebirth, and where to make changes safely.

Read this top-to-bottom once. After that, use the **File Reference** and **"How do I…?"** sections as your day-to-day cheat sheet.

---

## 1. What the Game Is

Voltiac Empire is a "neon scrap-grid" tycoon. Each player gets their own plot ("tycoon"), buys production buttons that spawn machines, earns passive income ("Cash"), and eventually **Rebirths** — wiping their progress in exchange for a permanent income multiplier and **Rebirth Points (RP)** that fund permanent upgrades.

Core gameplay loop:

1. Pick a save slot (1 of 2).
2. Spawn on your plot.
3. Walk over a glowing **button pad**. The pad's `ProximityPrompt` triggers a purchase. You spend Cash; a machine model is placed on your plot; income/min increases.
4. Purchases unlock further buttons via a `Requires` chain (e.g. `BasicDropper` requires `ManualMine`).
5. When you can afford the **Rebirth cost**, hit the HUD's REBIRTH button. Your plot resets, but your `Rebirths` and `RebirthPoints` go up.
6. Spend RP in the **Rebirth Shop** (right-side HUD panel) on permanent upgrades — automation, button-cost reduction, kept-buttons-on-rebirth, etc.

The game currently ships **one production layer**, the *Scrap Grid* (8 buttons). Everything in `ButtonCatalog.luau` is that one layer.

---

## 2. The Tech Stack

| Tool | Why it's here |
|---|---|
| **Roblox / Luau** | Runtime + scripting language. |
| **Rojo** | Two-way sync between this folder and Roblox Studio. The source of truth lives on disk under `src/`, not in the `.rbxl`. |
| **Wally** | Lua package manager. `wally.toml` declares deps; they install into `Packages/` and `DevPackages/`. |
| **Rokit** | Toolchain pinning. `rokit.toml` ensures everyone uses the same versions of Rojo/Wally/Stylua/Selene. |
| **Stylua** | Code formatter. `stylua src test`. |
| **Selene** | Linter. `selene src test`. |

You edit `.luau` / `.json` files in this folder. Rojo pushes them into a running Studio session. **You almost never edit scripts directly inside Studio** — Studio is for visual asset work (models, lighting) only.

### Project Layout (Rojo mapping)

`default.project.json` is the master mapping from disk → Roblox `DataModel`:

```
ReplicatedFirst         ← ReplicatedFirst container in Roblox
  VoltiacLoadingClient  ← src/client/VoltiacLoadingClient.client.luau
ReplicatedStorage
  TycoonShared          ← src/shared/TycoonShared       (configs + Remotes)
  Packages              ← Packages/                     (Wally deps)
  TycoonModelAssets     ← Studio-authored, NOT in source (see §6)
ServerScriptService
  TycoonServer          ← src/server/TycoonServer       (all server code)
ServerStorage
  TycoonTemplates       ← created at runtime by TycoonWorldBuilder if missing
Workspace
  TycoonSlots           ← created at runtime if missing
  ActiveTycoons         ← created at runtime if missing
StarterGui
  VoltiacHud            ← src/client/VoltiacHud         (cash/rebirth HUD)
  VoltiacSaveSlots      ← src/client/VoltiacSaveSlots   (slot picker)
```

`$ignoreUnknownInstances = true` is set on most containers so the Rojo plugin won't delete Studio-authored content (like `TycoonModelAssets`) on every sync. **This is important** — it's the only reason the visual machines survive.

---

## 3. Top-Level Architecture (one diagram, memorize this)

```
┌─────────────────────── CLIENT ──────────────────────┐
│ VoltiacLoadingClient   (loading screen, ReplFirst)  │
│ VoltiacSaveSlots       (slot picker UI)             │
│ VoltiacHud             (cash, rebirth, RP shop)     │
└────────────────────┬────────────────────────────────┘
                     │  RemoteEvents (TycoonShared/Remotes)
                     ▼
┌─────────────────────── SERVER ──────────────────────┐
│  VoltiacTycoonBootstrap  ← single entrypoint        │
│      │                                              │
│      ├── TycoonWorldBuilder  (heals world geometry) │
│      ├── TycoonSlotService   (4 plots: Slot1..Slot4)│
│      ├── PlayerDataService   (DataStore, 2 slots)   │
│      ├── CurrencyService     (Cash mutate + replicate)│
│      ├── EconomyService      (income/cost math)     │
│      ├── ButtonService       (build pads & machines)│
│      ├── TycoonService       (clone tycoon model)   │
│      ├── PlayerSpawnService  (respawn on your plot) │
│      ├── UpgradeService      (RP shop + automation) │
│      └── RebirthService      (reset + reward)       │
└─────────────────────────────────────────────────────┘
                     │
                     ▼
┌──────────────── SHARED CONFIG (read-only) ──────────┐
│ TycoonShared/Config/                                │
│   Layer1Config       (slot ids, folder names)       │
│   EconomyConfig      (every numeric tuning knob)    │
│   ButtonCatalog      (the 8 buttons in Scrap Grid)  │
│   UpgradeCatalog     (the 11 RP upgrades)           │
│ TycoonShared/Remotes (RemoteEvents — model.json)    │
└─────────────────────────────────────────────────────┘
```

**Server is authoritative for every cash/purchase/upgrade decision.** The client only renders UI and fires "I want to do X" remotes. Never trust client input on the server side without re-validating in a service.

---

## 4. Boot Order — what happens when the server starts

`src/server/TycoonServer/VoltiacTycoonBootstrap.server.luau` is the only entrypoint. In order:

1. `require` shared configs (`Layer1Config`, `EconomyConfig`, `ButtonCatalog`, `UpgradeCatalog`).
2. `require` every server service module.
3. `TycoonWorldBuilder.Ensure(Config)` — creates `Workspace.TycoonSlots`, `Workspace.ActiveTycoons`, and `ServerStorage.TycoonTemplates.VoltiacTycoonTemplate` **if they don't already exist**. This is self-healing: you can boot a totally empty `.rbxl` and the world will rebuild the minimum needed structure.
4. Each service's `.Init(...)` is called in dependency order. Services use **manual dependency injection** — `Init` takes the modules it depends on as arguments. There is no DI container. (`UpgradeService.SetRebirthService(...)` after the fact is a deliberate workaround for a circular dep between Upgrade and Rebirth.)
5. `PlayerDataService.StartAutosave()` — kicks off a 90s autosave loop.
6. Connect `Players.PlayerAdded` / `PlayerRemoving` and the `RequestSaveSlot` remote.
7. Re-run `onPlayerAdded` for any players already in the server (handles Studio Play Solo / hot reloads).

---

## 5. Player Lifecycle (the path you'll debug most)

Follow this when something goes wrong with a join, save, rebirth, etc.

```
PlayerAdded
   │
   ├── TycoonSlotService.AssignPlayer(player)   → returns SlotN or nil
   │      └── if nil → player:Kick("No open Tycoon plots…")
   │
   └── PlayerDataService.GetSlotMetadataAsync(player)   (DataStore read x2)
          └── SaveSlotsSnapshot fired to client
                 └── VoltiacSaveSlots client shows slot picker, hides HUD

Client clicks "Slot N"  →  RequestSaveSlot:FireServer(N)
   │
   ├── PlayerDataService.NormalizeSlotIndex(N)    (validate 1 or 2)
   ├── SaveSlotSelected fired with Status="Loading"
   ├── PlayerDataService.LoadPlayerAsync(player, N)
   │      └── DataStore GetAsync with retries; defaults if new
   └── initializeLoadedPlayer(player, slotId, data):
         CurrencyService.SetupPlayer        → leaderstats + attributes
         UpgradeService.SetupPlayer         → Upgrade_<Id> attributes
         TycoonService.SpawnTycoonForPlayer → clone template into ActiveTycoons
         ButtonService.BuildTycoonForPlayer → place button pads + bought machines
         PlayerSpawnService.RegisterPlayer  → SpawnLocation + teleport
         RebirthService.SetupPlayer         → RebirthCost attribute
         EconomyService.StartIncomeLoop     → ticking cash/min
         UpgradeService.StartPlayer         → automation loop (AutoMine/AutoBuy)
   │
   └── SaveSlotSelected fired with Status="Loaded"
          └── client shows VoltiacHud, hides slot picker

PlayerRemoving (or BindToClose)
   └── cleanupPlayer(player):
         UpgradeService.StopPlayer
         EconomyService.StopIncomeLoop
         ButtonService.ClearPlayer            (disconnect prompt connections)
         PlayerSpawnService.ClearPlayer
         PlayerDataService.SavePlayerAsync    (final save with retries)
         TycoonService.ClearTycoonForPlayer   (Destroy the model)
         TycoonSlotService.ReleasePlayer      (free the slot)
         PlayerDataService.ClearSessionData
```

`BindToClose` waits up to 25s for every player's cleanup to finish before the server shuts down. This is what protects saves on a server restart.

---

## 6. The Asset / World Ownership Story (the *trickiest* part)

There are **three** sources of objects in the running game, and you need to know which is which:

| Source | Where it lives | Examples |
|---|---|---|
| **Rojo-owned source** | files under `src/` | every script, configs, RemoteEvents |
| **Studio-authored asset** | inside the `.rbxl` (`voltiac.rbxl`) | `ReplicatedStorage.TycoonModelAssets.Build_*` (the visual machines) |
| **Runtime-generated** | created by `TycoonWorldBuilder` at boot | `TycoonSlots/Slot1..Slot4`, `ActiveTycoons`, the fallback `VoltiacTycoonTemplate` |

When `ButtonService.BuildTycoonForPlayer` runs, it walks `buttonDef.ModelTemplatePath = {"TycoonModelAssets", "Build_X"}` to find a Studio-authored model and clones it onto the player's plot. **If you rename or delete a `Build_*` model in Studio, the matching button will silently fail to spawn its machine.** Save the `.rbxl` after asset edits so changes ship.

Likewise, the runtime-generated `VoltiacTycoonTemplate` is a *fallback*. If you want a custom-looking plot, author a richer template in Studio under `ServerStorage.TycoonTemplates.VoltiacTycoonTemplate` and save the place. The world builder uses `getOrCreate` semantics — it only fills in *missing* children, so your hand-built parts survive.

---

## 7. File Reference

### `src/server/TycoonServer/`

| File | Role | Key public functions |
|---|---|---|
| `VoltiacTycoonBootstrap.server.luau` | The only `.server.luau` (auto-runs). Wires services, handles `PlayerAdded`/`PlayerRemoving`, owns the `BindToClose` shutdown drain. | (entrypoint, no exports) |
| `TycoonWorldBuilder.luau` | Creates `TycoonSlots`, `ActiveTycoons`, and the fallback template. Uses `getOrCreate` so it never clobbers Studio work. | `Ensure(config)` |
| `TycoonSlotService.luau` | Tracks the 4 plot slots. Assigns a free one to each joining player; releases on leave. | `AssignPlayer`, `ReleasePlayer`, `GetSlotCFrame`, `GetPlayerSlotId` |
| `TycoonService.luau` | Clones `VoltiacTycoonTemplate` into `Workspace.ActiveTycoons` at the player's slot CFrame. Sets `OwnerSign` text. | `SpawnTycoonForPlayer`, `ClearTycoonForPlayer`, `GetActiveTycoon`, `UpdateTycoonStats` |
| `PlayerDataService.luau` | DataStore (`VoltiacEmpire_PlayerData_v1`). Two save slots per player. Per-player `sessionDataByUserId` table is the in-memory truth. Autosave every 90s, with retries. | `LoadPlayerAsync`, `SavePlayerAsync`, `GetSessionData`, `NormalizeData`, `NormalizeSlotIndex`, `GetSlotMetadataAsync`, `StartAutosave`, `ClearSessionData` |
| `CurrencyService.luau` | Single source of truth for cash mutation. Updates `leaderstats`, sets `Cash`/`Rebirths`/`RebirthPoints`/`IncomePerMinute` attributes, fires `CashChanged` to the client. | `AddCash`, `SpendCash`, `SetCash`, `CanAfford`, `SetupPlayer`, `SyncPlayerValues` |
| `EconomyService.luau` | All numeric pricing math. Calculates button cost from current income × payback minutes × cost reduction. Calculates rebirth cost via *simulated* button-purchase walk. Runs the per-second income tick scheduler. | `CalculateButtonCost`, `CalculateRebirthCost`, `GetCurrentIncomePerMinute`, `ApplyButtonPurchase`, `RecalculateFromPurchasedButtons`, `StartIncomeLoop`, `StopIncomeLoop` |
| `ButtonService.luau` | Builds the visible button pads and the machine models. Owns `ProximityPrompt`s for purchase and for `ManualMine` clicks. Handles purchase validation: requirements, cost, mutation. Rebuilds the available-buttons list on every purchase. | `BuildTycoonForPlayer`, `PurchaseButton`, `ActivateManualMine`, `ClearPlayer`, `GetAvailableButtonIds` |
| `PlayerSpawnService.luau` | Sets the player's `RespawnLocation` to the plot's `PlayerSpawn`. Re-teleports on every `CharacterAdded` so death always respawns you home. | `RegisterPlayer`, `TeleportToTycoon`, `ClearPlayer` |
| `UpgradeService.luau` | RP shop. Buys upgrades (debits `RebirthPoints`, increments `PermanentUpgrades[id]`). Implements the rebirth-reset behavior (which buttons to keep). Runs the per-player automation loop (`AutoMine`, `AutoBuyBasic`). | `PurchaseUpgrade`, `SetupPlayer`, `StartPlayer`, `StopPlayer`, `ApplyRebirthReset`, `GetLevel` |
| `RebirthService.luau` | Validates rebirth (cash ≥ cost), bumps `Rebirths` + `RebirthPoints`, calls `UpgradeService.ApplyRebirthReset` to wipe most progress, rebuilds the tycoon, teleports. | `TryRebirth`, `CanRebirth`, `GetRebirthCost`, `GetRebirthPointsEarned`, `SetupPlayer`, `UpdatePlayerAttributes` |

### `src/shared/TycoonShared/`

| File | Role |
|---|---|
| `Remotes.model.json` | Declarative list of all 14 RemoteEvents. Rojo turns this into a `Folder` of `RemoteEvent` instances. **To add a remote, add an entry here — don't `Instance.new` at runtime.** |
| `Config/Layer1Config.luau` | `Debug`, `MaxPlayers`, slot IDs (`Slot1..Slot4`), folder names, template name. |
| `Config/EconomyConfig.luau` | Every numeric tuning knob — starting cash, tick rates, payback minutes, rebirth multipliers, automation rates, button-cost reduction caps. **Most balance tweaks happen here.** |
| `Config/ButtonCatalog.luau` | The 8 Scrap Grid buttons. Each entry has `Id`, `Kind` (`Producer`/`Upgrader`/`ManualProducer`/`ZoneUnlock`), `Requires`, `MinimumCost`, `ModelTemplatePath`, world `ButtonPosition` and `BuildPosition` (relative to the tycoon pivot), `Color`. Helpers: `GetButton(id)`, `GetButtons()`. |
| `Config/UpgradeCatalog.luau` | The 11 permanent upgrades, grouped into 4 categories (`Automation`, `Preservation`, `Economy`, `Speed`). Each upgrade has `MaxLevel`, `Costs[]` (in RP per level), `LevelText[]` (UI labels). Helpers: `GetUpgrade`, `GetByCategory`, `GetNextCost`, `GetLevelText`. |

### `src/client/`

| File | Role |
|---|---|
| `VoltiacLoadingClient.client.luau` | Standalone loading screen in `ReplicatedFirst`. Removes the default Roblox loader, preloads workspace + ReplicatedStorage assets via `ContentProvider`, blocks WASD via `ContextActionService`, fades out after a min display time. Zero project dependencies. |
| `VoltiacSaveSlots/SaveSlotClient.client.luau` | The slot-picker UI. Hides the HUD until a slot is loaded, then disables itself. Listens for `SaveSlotsSnapshot`, `SaveSlotSelected`, `SaveSlotLoadFailed`. Fires `RequestSaveSlot`. |
| `VoltiacHud/VoltiacHudClient.client.luau` | The main HUD: Cash, Rebirths, RP, passive income, max-possible income (simulated client-side from `ButtonCatalog`), rebirth cost + button. Right-side **Rebirth Shop** panel built from `UpgradeCatalog`. Refreshes on attribute changes (`Cash`, `Rebirths`, `IncomePerMinute`, `Upgrade_*`, …) and on every server remote. |
| `VoltiacHud/CustomPromptClient.client.luau` | Custom-styled `ProximityPrompt` UI (the floating "Buy" / "Mine" panels). |

### `src/shared/TycoonShared/` & top-level configs

* `default.project.json` — Rojo mapping (see §2).
* `wally.toml` / `wally.lock` — package list. Today: `Promise`, `Signal`, `Trove`. **Currently unused by first-party code.** Don't add `require`s for them unless you actually need them.
* `rokit.toml` — toolchain pins.
* `selene.toml`, `stylua.toml` — lint/format config.
* `test/sample.spec.luau` — placeholder smoke test. No real test framework wired up.
* `CHANGELOG.md`, `CURRENT_SCRIPT_MAP.md`, `loading_screen.md`, `voltiac_empire_report.md` — design / status notes (treat anything older than today's `git log` as potentially stale).

---

## 8. Per-Player Data Shape

The single source of truth for one player's saved state, defined in `PlayerDataService.luau`:

```lua
{
  Cash                     = number,   -- floor()ed before display
  Rebirths                 = number,
  RebirthPoints            = number,   -- the RP currency for permanent upgrades
  BaseIncomePerMinute      = number,   -- sum from Producer button purchases
  IncomePerMinute          = number,   -- Base * cashMultiplier * upgraderMult * speedMult
  GlobalUpgraderMultiplier = number,   -- product of all owned Upgrader buttons
  PurchasedButtons         = { [buttonId] = true },
  ButtonPurchaseOrder      = { buttonId, … },  -- order matters for KeepButtons
  UnlockedZones            = { [zoneId] = true },
  PermanentUpgrades        = { [upgradeId] = level },
  RebirthHistory           = { { Rebirth, Cost, PointsEarned, At }, … },
  LastSavedAt              = unix seconds,
  SaveSlotVersion          = 1,
}
```

**Rules of thumb:**

* Always go through `PlayerDataService.GetSessionData(player)` to read, and through `CurrencyService` / service mutators to write. Don't poke fields directly from random places.
* `NormalizeData(data)` is idempotent — it fills in missing keys with defaults. Call it whenever you accept a `data` argument that may be partial.
* Anything you add to the shape needs (a) a default in `DEFAULT_DATA`, (b) handling in `normalizeData` if it has type constraints, and (c) consideration for what `RebirthService` / `UpgradeService.ApplyRebirthReset` should do with it on rebirth.

---

## 9. The Economy in Plain English

This is the bit that confuses people most. Read once.

* **Button cost** is *not* a fixed table. It's recalculated every render via `EconomyService.CalculateButtonCost(player, buttonDef)`:

  ```
  cost = max(MinimumCost, currentIncomePerMinute * paybackMinutes * (1 - costReduction))
  cost = roundUpTo(cost, 5)        -- EconomyConfig.CostRoundTo
  ```

  `paybackMinutes` is a `lerp` between `Minimum=1.0` and `Maximum=5.0` based on the button's position in the layer (`ButtonIndex / TotalButtonsInLayer`). So later buttons in the layer take longer to pay back.

  Implication: as your income grows, future button prices grow with it. There's a `MinimumPricingIncomePerMinute = 50` floor so the very first buttons aren't free.

* **Producer income gain** when bought: `cost / paybackMinutes`. So the button "pays itself back" in `paybackMinutes` of passive income.

* **Upgrader buttons** don't add base income — they multiply `GlobalUpgraderMultiplier` by `1.10 + UpgraderTier * 0.05`.

* **Rebirth cost** is a forward-looking estimate: `EconomyService.EstimateAverageIncomePerMinute(data)` simulates buying every button in order on a clone of the player's data, averages the per-step income, then:

  ```
  rebirthCost = max(MinimumRebirthCost,
                    avgIncome * targetMinutes * RebirthCostMultiplier)
  ```

  `targetMinutes` shrinks 3 min per rebirth (`Start=60`, `Min=30`). So later rebirths are tuned to a shorter session.

* **Rebirth Points earned** = `1 + floor(Rebirths / 5)`, multiplied by the `RebirthPointBonus` upgrade tier (`1`, `1.25`, `1.5`, `2`).

* **Cash multiplier** from rebirths: `1 + Rebirths * RebirthMultiplierValue`, where `RebirthMultiplierValue = 0.10 + BetterRebirthMultiplier_level * 0.02`.

If you want to retune balance, **change numbers in `EconomyConfig.luau` first** before changing logic.

---

## 10. The 14 RemoteEvents — who fires what

Listed in `Remotes.model.json`. Direction is from the originator's perspective.

| Remote | Direction | Fired by | Listened by |
|---|---|---|---|
| `RequestSaveSlot` | C→S | `SaveSlotClient` | `Bootstrap` (`onSaveSlotRequested`) |
| `SaveSlotsSnapshot` | S→C | `Bootstrap.sendSlotSnapshot` | `SaveSlotClient` |
| `SaveSlotSelected` | S→C | `Bootstrap` (Loading + Loaded states) | `SaveSlotClient` |
| `SaveSlotLoadFailed` | S→C | `Bootstrap` on bad slot / load failure | `SaveSlotClient` |
| `CashChanged` | S→C | `CurrencyService.SyncPlayerValues` | `VoltiacHudClient` |
| `ButtonPurchased` | S→C | `ButtonService.PurchaseButton` (success) | `VoltiacHudClient` (refresh) |
| `PurchaseFailed` | S→C | `ButtonService.PurchaseButton` (NotEnoughCash) | `VoltiacHudClient` (refresh) |
| `ManualMineActivated` | S→C | `ButtonService.ActivateManualMine` | `VoltiacHudClient` (refresh) |
| `RequestRebirth` | C→S | `VoltiacHudClient` (REBIRTH button) | `RebirthService.TryRebirth` |
| `RebirthCompleted` | S→C | `RebirthService.TryRebirth` (success) | `VoltiacHudClient` (refresh) |
| `RebirthFailed` | S→C | `RebirthService.TryRebirth` (not enough cash) | `VoltiacHudClient` (refresh) |
| `RequestUpgradePurchase` | C→S | HUD upgrade button | `UpgradeService.PurchaseUpgrade` |
| `UpgradePurchased` | S→C | `UpgradeService.PurchaseUpgrade` (success) | `VoltiacHudClient` (refresh) |
| `UpgradePurchaseFailed` | S→C | `UpgradeService.PurchaseUpgrade` | `VoltiacHudClient` (refresh) |

**Pattern:** the server doesn't push *full state* over remotes — it pushes "something changed" pings. The HUD reads canonical values from **player attributes** (`Cash`, `IncomePerMinute`, `Upgrade_<Id>`, …) which `CurrencyService.SyncPlayerValues` and `UpgradeService.syncUpgradeAttributes` write. Use this pattern when you add UI: server writes attributes, client reacts to `GetAttributeChangedSignal`.

---

## 11. How Do I…?

### …add a new production button to Layer 1?

1. In Studio, build the visual model and put it under `ReplicatedStorage.TycoonModelAssets` as `Build_<MyButtonId>`. Save the `.rbxl`.
2. In `src/shared/TycoonShared/Config/ButtonCatalog.luau`, add an entry with `Id`, `Kind`, `Requires`, `MinimumCost`, `ButtonIndex`, `TotalButtonsInLayer` (bump it on every button), `ModelTemplatePath = {"TycoonModelAssets","Build_<MyButtonId>"}`, `ButtonPosition`, `BuildPosition`, and a `Color`.
3. No server code change needed. `ButtonService.BuildTycoonForPlayer` iterates the catalog. The pad will appear once the player owns its `Requires`.

### …add a new permanent upgrade?

1. In `src/shared/TycoonShared/Config/UpgradeCatalog.luau`, add an entry with `Id`, `Category`, `MaxLevel`, `Costs` (array of RP costs per level), and `LevelText` (array of length `MaxLevel + 1`).
2. If the upgrade affects gameplay (not pure UI), wire it in the right service:
   * Affects an econ multiplier → add a `GetX(data)` helper in `EconomyService` and use it in the formula.
   * Adds an automation behavior → extend `UpgradeService.StartPlayer`'s loop.
   * Affects rebirth keep-list → extend `UpgradeService.ApplyRebirthReset`.
3. Make sure `syncUpgradeAttributes` will set `Upgrade_<Id>` on the player (it will — it iterates `upgradeCatalog.GetUpgrades()` automatically).
4. The HUD will pick it up automatically — `VoltiacHudClient` builds shop rows from `upgradeCatalog.GetCategories()`.

### …add a new RemoteEvent?

1. Add an entry to `src/shared/TycoonShared/Remotes.model.json`. Don't `Instance.new` remotes at runtime.
2. After `rojo serve` syncs, use it server-side: `Remotes:WaitForChild("MyRemote")`.
3. Always validate the player + payload server-side. The client is hostile.

### …change a balance number?

`EconomyConfig.luau` first. Don't touch math in services unless the formula itself is wrong.

### …debug "the button doesn't appear"?

* Confirm the player owns the prerequisites: in Studio's command bar, look at `Players.<You>:GetAttribute("Cash")` etc. Or print `data.PurchasedButtons`.
* Check `ButtonCatalog.Requires` is correct.
* Check `ReplicatedStorage.TycoonModelAssets.Build_<Id>` exists in the place — the warn line in `resolveModelTemplate` will fire if not.

### …debug "rebirth wiped something it shouldn't have"?

`UpgradeService.ApplyRebirthReset` is the only function that decides what survives a rebirth. The rules: `ManualMine` always kept; first N items of `previousRun.ButtonPurchaseOrder` kept based on `KeepButtons` upgrade level; `BasicDropper`/`ScrapRefiner` kept if their dedicated upgrades are owned; zone unlocks kept if `KeepZoneUnlocks` owned. After the keep-list is built, `EconomyService.RecalculateFromPurchasedButtons` rebuilds `BaseIncomePerMinute` and `GlobalUpgraderMultiplier` from scratch.

### …test a save/load locally?

`PlayerDataService` uses real `DataStoreService`. In Studio Play Solo, DataStore writes succeed only if **Game Settings → Security → Enable Studio Access to API Services** is on. The DataStore name is `VoltiacEmpire_PlayerData_v1` and keys are `Player_<UserId>_Slot_<N>`.

---

## 12. Daily Workflow

```bash
# Format + lint + build, before pushing
stylua src test
selene src test
rojo build default.project.json --output /tmp/VoltiacEmpire-check.rbxl

# Live editing
rojo serve default.project.json --port 34872
# In Studio: Plugins → Rojo → Connect to localhost:34872
```

* **Edit `.luau` files on disk**, not in Studio's script editor. Studio script edits inside Rojo-managed scripts will be overwritten on the next sync.
* **Visual / model edits happen in Studio.** Save the `.rbxl` after changes to `TycoonModelAssets` or any custom-built tycoon template.
* `Config.Debug = true` in `Layer1Config.luau` and `EconomyConfig.luau` enables verbose `print` output. Turn off before publishing.

---

## 13. Known Gaps & Footguns

* **`Debug = true` is on** in two places. Turn off before any public release.
* **No real tests.** `test/sample.spec.luau` is a placeholder. Good first targets: `EconomyService.CalculateButtonCost`, `PlayerDataService.NormalizeSlotIndex`, `UpgradeService.ApplyRebirthReset`.
* **`TycoonModelAssets` is Studio-authored**, so the `.rbxl` is a content dependency. Lose the `.rbxl` and you lose the visuals.
* **Wally deps `Promise` / `Signal` / `Trove` are dead weight today.** `Trove` would be a reasonable refactor target for the manual `disconnectConnections` pattern in `ButtonService`.
* **There's a deliberate circular dep** between `UpgradeService` and `RebirthService`. The bootstrap resolves it with `UpgradeService.SetRebirthService(RebirthService)` after both are inited. Don't add more circles — this one is already enough.
* **Two save slots, hard-coded.** `SAVE_SLOT_COUNT = 2` in `PlayerDataService`. Bumping it requires no schema change but the slot-picker UI assumes a horizontal layout that fits 2 cards.
* **The income loop is a single `task.spawn` shared across all players** in `EconomyService.StartIncomeLoop`. It exits when the table is empty and re-spawns on the next player join. If you change income tick semantics, mind the scheduler restart logic.
* **Manual mine has both a `ClickDetector` and a `ProximityPrompt`** on the same part. Both call `ActivateManualMine`. The rate-limit (`MaxClicksPerSecond`) is enforced server-side in `ButtonService` so double-fires are harmless.

---

## 14. Where to Look First When Something Breaks

| Symptom | Look at |
|---|---|
| Player can't join, kicked "no plot" | `TycoonSlotService` — all 4 slots stuck; check `slotIdByUserId` not cleared on `ReleasePlayer`. |
| Slot picker spinner forever | `PlayerDataService.LoadPlayerAsync` (DataStore down? Studio API access off?). Watch server output for `[PlayerDataService] Failed to load`. |
| Buttons don't appear after spawn | `ButtonService.BuildTycoonForPlayer` → `resolveModelTemplate` warning. Likely missing `Build_*` model. |
| Cash doesn't update on HUD | `CurrencyService.SyncPlayerValues` (attributes) and `CashChanged` remote. HUD listens to both. |
| Rebirth button stays disabled | Check `RebirthCost` attribute on the player; computed in `RebirthService.UpdatePlayerAttributes` from `EconomyService.CalculateRebirthCost`. |
| Upgrade button always says "Cost: 0 RP" | `UpgradeCatalog.GetNextCost` returning nil → likely already at MaxLevel, or `Costs` array length doesn't match `MaxLevel`. |
| Save not persisting | `PlayerDataService.CanSave` returning false → `state.IsLoaded`/`state.SelectedSlot` never set. Trace through `LoadPlayerAsync`. |

---

## 15. Glossary

* **Tycoon** — the per-player plot model in `Workspace.ActiveTycoons`. Cloned from `ServerStorage.TycoonTemplates.VoltiacTycoonTemplate`.
* **Slot** — one of the 4 pre-positioned spots in `Workspace.TycoonSlots`. Each player gets one.
* **Save slot** — different concept. The 1-of-2 save file the player picks at the title screen.
* **Button** — a purchasable pad on the player's tycoon. Defined in `ButtonCatalog`. Buying it spawns a **machine model** from `TycoonModelAssets`.
* **Producer** / **Upgrader** / **ManualProducer** / **ZoneUnlock** — the four `Kind`s a button can have. Producers add base income, Upgraders multiply it, ManualProducers grant cash per click, ZoneUnlocks flip a flag in `UnlockedZones`.
* **Rebirth** — wipes most progress in exchange for `Rebirths` (cash multiplier) and `RebirthPoints` (RP).
* **RP / Rebirth Points** — the meta currency that buys permanent upgrades from `UpgradeCatalog`.
* **Permanent Upgrade** — an entry in `data.PermanentUpgrades`. Survives every rebirth. Read by `EconomyService.GetX` helpers.

---

If something in this document drifts from reality, fix it — **`CURRENT_SCRIPT_MAP.md` and this file are the two living docs we expect to keep current**. Check `git log` for the latest changes before trusting any prose here.
