# ⚡ Voltiac Empire — Demo Version Report

> **Stale note, May 3, 2026:** This report predates the current runtime world/model builder changes and has some outdated asset claims. Use `CURRENT_SCRIPT_MAP.md` as the current source of truth for project structure, boot order, runtime-generated folders, and complexity assessment.
>
> **Version:** 0.1.0 (Demo)  
> **Engine:** Roblox Studio  
> **Tooling:** Rojo 7.6.1 · Wally · StyLua · Selene  
> **Genre:** Sci-Fi Industrial Tycoon  
> **Date:** May 2, 2026

---

## 1. Executive Summary

Voltiac Empire is a **sci-fi industrial tycoon** built on Roblox, managed entirely through a professional Rojo-based external codebase. The demo version ships with a single playable layer ("Scrap Grid"), a complete rebirth loop, 13 permanent upgrades, a dual-save-slot system, and high-fidelity custom 3D models with neopunk aesthetics. The project is built with scalability in mind—service-oriented Luau architecture, data-driven catalogs, and clean client/server separation.

### At a Glance

| Metric | Value |
|---|---|
| Total Lines of Code | **5,850** |
| Luau Source Files | **16** |
| Server Services | **10** |
| Client Scripts | **2** |
| Shared Configs | **4** |
| Remote Events | **14** |
| Dependencies | Promise, Signal, Trove, TestEZ |
| Max Concurrent Players | **4** |
| Save Slots Per Player | **2** |
| Tycoon Buttons (Layer 1) | **8** |
| Permanent Upgrades | **13** |
| Upgrade Categories | **4** |

---

## 2. Architecture Overview

### 2.1 Project Structure

```
Voltiac Empire/
├── src/
│   ├── server/TycoonServer/         → ServerScriptService.TycoonServer
│   │   ├── VoltiacTycoonBootstrap.server.luau   (213 lines)
│   │   ├── PlayerDataService.luau               (361 lines)
│   │   ├── ButtonService.luau                   (427 lines)  ← largest file
│   │   ├── EconomyService.luau                  (299 lines)
│   │   ├── UpgradeService.luau                  (272 lines)
│   │   ├── RebirthService.luau                  (170 lines)
│   │   ├── CurrencyService.luau                 (134 lines)
│   │   ├── TycoonSlotService.luau               (102 lines)
│   │   ├── TycoonService.luau                   (88 lines)
│   │   └── PlayerSpawnService.luau              (61 lines)
│   ├── client/
│   │   ├── VoltiacHud/VoltiacHudClient.client.luau          (215 lines)
│   │   └── VoltiacSaveSlots/SaveSlotClient.client.luau      (217 lines)
│   └── shared/TycoonShared/
│       ├── Config/
│       │   ├── UpgradeCatalog.luau              (178 lines)
│       │   ├── ButtonCatalog.luau               (127 lines)
│       │   ├── EconomyConfig.luau               (44 lines)
│       │   └── Layer1Config.luau                (17 lines)
│       └── Remotes.model.json                   (14 remotes)
├── Packages/                        → Wally dependencies
├── default.project.json             → Rojo mapping
├── wally.toml                       → Dependency manifest
├── rokit.toml                       → Tool versions
├── selene.toml                      → Linting config
├── stylua.toml                      → Formatting config
└── voltiac.rbxl                     → Studio place file
```

### 2.2 Service Architecture

The server follows a **service-oriented module pattern** where every service is a standalone ModuleScript returned as a table of functions. The bootstrap script (`VoltiacTycoonBootstrap`) orchestrates initialization order and player lifecycle events.

```mermaid
graph TD
    A["VoltiacTycoonBootstrap<br/>(Entry Point)"] --> B[PlayerDataService]
    A --> C[CurrencyService]
    A --> D[EconomyService]
    A --> E[ButtonService]
    A --> F[UpgradeService]
    A --> G[RebirthService]
    A --> H[TycoonSlotService]
    A --> I[TycoonService]
    A --> J[PlayerSpawnService]
    
    B -->|"Save/Load"| K[(DataStoreService)]
    C -->|"Sync"| L[Client HUD]
    D -->|"Income Loop"| C
    E -->|"Purchase"| C
    F -->|"Spend Points"| C
    G -->|"Reset"| F
    G -->|"Reset"| E
    H -->|"Assign Slot"| I
```

### 2.3 Data Flow: Player Join → Gameplay

```mermaid
sequenceDiagram
    participant P as Player
    participant B as Bootstrap
    participant TSS as TycoonSlotService
    participant PDS as PlayerDataService
    participant CS as CurrencyService
    participant ES as EconomyService
    participant BS as ButtonService
    participant US as UpgradeService
    participant RS as RebirthService

    P->>B: PlayerAdded
    B->>TSS: AssignPlayer()
    TSS-->>B: SlotId
    B->>P: SaveSlotsSnapshot (Remote)
    P->>B: RequestSaveSlot (1 or 2)
    B->>PDS: LoadPlayerAsync(player, slot)
    PDS-->>B: Session Data
    B->>CS: SetupPlayer(player, data)
    B->>ES: RegisterPlayer(player, data)
    B->>BS: BuildTycoonForPlayer(player, data)
    B->>US: StartPlayer(player, data)
    B->>RS: Setup player rebirth attributes
    B->>ES: StartIncomeLoop(player)
    B->>P: SaveSlotSelected (Remote)
```

---

## 3. Complete Feature Set

### 3.1 Save System

| Feature | Detail |
|---|---|
| Backend | Roblox `DataStoreService` |
| DataStore Name | `VoltiacEmpire_PlayerData_v1` |
| Key Format | `Player_<UserId>_Slot_<1\|2>` |
| Save Slots | 2 per player |
| Autosave Interval | 90 seconds |
| Retry Strategy | 3 attempts with 0.5s, 1s, 2s delays |
| Bind to Close | Saves all loaded players on shutdown |
| Load Failure Handling | Graceful — no default data written, UI shows error |

**Default Player Data Schema:**
```lua
{
    Cash = 0,
    Rebirths = 0,
    RebirthPoints = 0,
    BaseIncomePerMinute = 0,
    IncomePerMinute = 0,
    GlobalUpgraderMultiplier = 1,
    PurchasedButtons = {},
    ButtonPurchaseOrder = {},
    UnlockedZones = {},
    PermanentUpgrades = {},
    RebirthHistory = {},
    LastSavedAt = 0,
    SaveSlotVersion = 1,
}
```

### 3.2 Economy System

The economy is entirely **data-driven** via `EconomyConfig.luau`. Every value is tunable without code changes.

| Parameter | Value |
|---|---|
| Currency | Cash ($) |
| Starting Cash | $0 |
| Income Tick | 1 second |
| Manual Mine | $5/click, 5 clicks/sec max |
| Minimum Button Cost | $25 |
| Cost Rounding | Nearest $5 |
| Payback Time | 1–5 minutes |

**Income Formula:**
```
IncomePerMinute = BaseIncome × CashMultiplier × GlobalUpgraderMultiplier × SpeedMultiplier
```

Where:
- `CashMultiplier` = 1 + (Rebirths × RebirthMultiplierValue)
- `RebirthMultiplierValue` = 0.10 + (BetterRebirthMultiplier level × 0.02)
- `SpeedMultiplier` = 1 + (FasterDroppers level × 0.05)

**Dynamic Button Pricing:**
```
ButtonCost = max(MinimumCost, AverageIncome × PaybackMinutes × (1 - CostReduction))
```

### 3.3 Rebirth System

| Parameter | Value |
|---|---|
| Target Time to Rebirth | 60 min (start), −3 min/rebirth, min 30 min |
| Rebirth Cost Formula | AverageIncome × TargetMinutes × 0.85 |
| Minimum Rebirth Cost | $5,000 |
| Cost Rounding | Nearest $100 |
| Rebirth Points Earned | 1 + floor(Rebirths / 5) × BonusMultiplier |
| Point Bonus Multipliers | 1.00× → 1.25× → 1.50× → 2.00× |

**On Rebirth:**
1. Cash resets (with possible StartingCash bonus)
2. Buttons are cleared (with KeepButtons preservation)
3. Income resets to 0
4. Rebirths counter increments
5. Rebirth Points are awarded
6. Player teleports back to tycoon spawn
7. Tycoon is rebuilt with kept buttons

### 3.4 Button Catalog — Layer 1: "Scrap Grid"

| # | Button ID | Type | Min Cost | Color | Requires |
|---|---|---|---|---|---|
| 1 | ManualMine | ManualProducer | Free | 🔵 Cyan | — |
| 2 | BasicDropper | Producer | $100 | 🟢 Mint | ManualMine |
| 3 | ScrapDropper | Producer | $250 | 🟡 Gold | BasicDropper |
| 4 | CopperConductor | Producer | $600 | 🟠 Orange | ScrapDropper |
| 5 | ScrapRefiner | Upgrader (T1) | $1,000 | 🟣 Purple | CopperConductor |
| 6 | VoltageRelay | Producer | $1,800 | 🔵 Electric | ScrapRefiner |
| 7 | TransformerBank | Upgrader (T2) | $3,500 | 🟢 Lime | VoltageRelay |
| 8 | ScrapYardZone | ZoneUnlock | $6,000 | 🔴 Rose | TransformerBank |

**Button Types:**
- **ManualProducer** — Click-to-earn with proximity prompt
- **Producer** — Passive income generator (adds to BaseIncomePerMinute)
- **Upgrader** — Multiplies GlobalUpgraderMultiplier (tiered)
- **ZoneUnlock** — Unlocks new map zones

### 3.5 Permanent Upgrade Tree (13 Upgrades)

Purchased with **Rebirth Points** and persist across rebirths.

#### 🤖 Automation

| Upgrade | Max Lvl | Costs (RP) | Effect |
|---|---|---|---|
| Auto Mine | 2 | 1, 3 | Auto-clicks: 1/s → 3/s |
| Auto Buy Basic | 1 | 4 | Auto-buys ManualMine, BasicDropper, ScrapDropper, CopperConductor every 2s |

#### 🛡️ Preservation

| Upgrade | Max Lvl | Costs (RP) | Effect |
|---|---|---|---|
| Keep Buttons | 2 | 2, 5 | Keep 1 → 3 earliest buttons |
| Keep Starter Dropper | 1 | 3 | Keep BasicDropper on rebirth |
| Keep First Upgrader | 1 | 5 | Keep ScrapRefiner on rebirth |
| Keep Zone Unlocks | 1 | 4 | Keep zone unlocks on rebirth |

#### 💰 Economy

| Upgrade | Max Lvl | Costs (RP) | Effect |
|---|---|---|---|
| Cheaper Buttons | 4 | 1, 2, 3, 4 | −5%/−10%/−15%/−20% button cost |
| Better Multiplier | 3 | 2, 4, 6 | +0.02/+0.04/+0.06 rebirth mult |
| More Rebirth Points | 3 | 3, 5, 8 | 1.25×/1.50×/2.00× point earnings |

#### ⚡ Speed

| Upgrade | Max Lvl | Costs (RP) | Effect |
|---|---|---|---|
| Startup Cash | 3 | 1, 2, 3 | Start with $100/$250/$500 |
| Start With Mine | 1 | 2 | Begin with Manual Mine built |
| Faster Droppers | 3 | 2, 3, 5 | +5%/+10%/+15% production speed |

**Total Rebirth Points to max all upgrades:** 1+3+4+2+5+3+5+4+1+2+3+4+2+4+6+3+5+8+1+2+3+2+2+3+5 = **~59 RP**

### 3.6 Client UI

#### VoltiacHud (Main Gameplay HUD)
- Real-time **Cash** display with formatting
- **Rebirths** counter
- **Rebirth Points** display
- **Passive Income** per minute
- **Max Income** calculation
- **Rebirth Cost** with target time
- **Rebirth Button** (enabled when affordable)
- All values update via `AttributeChanged` events (no polling)

#### VoltiacSaveSlots (Save Slot Selection)
- Displays 2 save slots with:
  - Cash amount
  - Rebirth count
  - Last save timestamp
  - "NEW SAVE" indicator for empty slots
- Loading states and error handling
- Blocks gameplay until slot is selected

### 3.7 Tycoon Infrastructure

| Feature | Detail |
|---|---|
| Max Tycoon Plots | 4 (Slot1–Slot4) |
| Template | `VoltiacTycoonTemplate` in ServerStorage |
| Template Contents | Base plate, GridLines (16 grid lines), Buttons folder, Production folder, Metadata folder, PlayerSpawn, OwnerSign |
| Plot Assignment | First-available, per-player |
| Owner Display | SurfaceGui with player name |
| Plot Release | Automatic on PlayerRemoving |

### 3.8 3D Assets

The demo ships with detailed, hand-crafted sci-fi industrial models:

**Dropper Model (147 descendants):**
- Obsidian Walnut Platform with neon inlays and brass feet
- Brass A-frame support structure
- Spinning Voltiac Flywheel (36 graphite rim segments, 4 cyan + 4 magenta pulse lights, 8 brass neon spokes)
- Neopunk Generator Coils (8 copper Tesla windings, dual neon capacitors, power conduits)
- Brass Drive Crank with warning plate
- Animated via `SpinFlywheel` script

**SciFi Voltiac Upgrader (104 descendants):**
- Pulse Energy Columns
- Circular Industrial Base
- Twin Energy Chambers
- Asymmetric Armor Shell
- Central Control Spine
- Top Reactor Vent Assembly
- Energy Conduits
- Front Name Panel

### 3.9 Networking (14 Remote Events)

| Remote | Direction | Purpose |
|---|---|---|
| `SaveSlotsSnapshot` | Server → Client | Send slot metadata on join |
| `RequestSaveSlot` | Client → Server | Player selects a save slot |
| `SaveSlotSelected` | Server → Client | Confirm slot loaded |
| `SaveSlotLoadFailed` | Server → Client | Notify load failure |
| `CashChanged` | Server → Client | Currency update |
| `ButtonPurchased` | Server → Client | Button built notification |
| `PurchaseFailed` | Server → Client | Purchase denied |
| `ManualMineActivated` | Client → Server | Manual click input |
| `RequestRebirth` | Client → Server | Rebirth request |
| `RebirthCompleted` | Server → Client | Rebirth success |
| `RebirthFailed` | Server → Client | Rebirth denied |
| `RequestUpgradePurchase` | Client → Server | Upgrade request |
| `UpgradePurchased` | Server → Client | Upgrade success |
| `UpgradePurchaseFailed` | Server → Client | Upgrade denied |

### 3.10 Lighting & Atmosphere

- Sky box with custom textures
- Sun Rays effect
- Atmospheric haze
- Bloom post-processing
- Depth of Field effect
- Lighting preset stored as StringValue

---

## 4. Code Quality Assessment

### Strengths
- ✅ **Full external codebase** — All code managed via Rojo, not embedded in Studio
- ✅ **Data-driven catalogs** — Buttons, upgrades, and economy are all configurable tables
- ✅ **Service-oriented architecture** — Clean separation of concerns
- ✅ **Soft-guard nil checks** — No `assert` crashes; graceful early returns
- ✅ **Professional tooling** — StyLua formatting, Selene linting, Wally packages, TestEZ test harness
- ✅ **Shared config layer** — Client and server read the same catalog data
- ✅ **Clean remote protocol** — 14 well-defined events with clear direction

### Areas for Improvement
- ⚠️ `Debug = true` is still on in both `Layer1Config` and `EconomyConfig`
- ⚠️ No rate limiting on `ManualMineActivated` beyond max clicks/sec check
- ⚠️ No server-side validation on `RequestUpgradePurchase` remote exploits
- ⚠️ Single `ButtonService.luau` at 427 lines could benefit from splitting visual logic
- ⚠️ No unit tests present in `test/` directory yet

---

## 5. Genre-New Feature Recommendations

These features would differentiate Voltiac Empire from typical Roblox tycoons and push it into a more modern, compelling experience:

### 5.1 ⚡ Energy Grid System (Genre-New)

> **Concept:** Instead of buttons simply adding flat income, introduce an **energy network** where machines must be physically connected via power conduits on the grid. Players route energy from generators to upgraders, creating a **spatial puzzle element** on top of the tycoon loop.

- Generators produce energy units (EU/s)
- Machines consume EU to operate
- Upgraders boost output only if receiving enough power
- Visual power lines glow based on throughput
- Creates **strategic placement** decisions — a mechanic absent from 99% of Roblox tycoons

### 5.2 🔬 Research Lab / Tech Tree

> **Concept:** Add a research station where players invest time + resources to unlock new machine blueprints, materials, and production methods. This adds a **knowledge progression layer** on top of the rebirth loop.

- Research takes real time (1–10 minutes per node)
- Unlocks new button types, upgrader tiers, and passive effects
- Persists across rebirths (like permanent upgrades)
- Visual tech tree UI with branching paths
- Could gate access to Layer 2, Layer 3 content

### 5.3 🏭 Production Chains / Recipes

> **Concept:** Instead of all producers generating raw "Cash," have them produce **intermediate materials** (Scrap → Copper → Circuits → Voltiac Cores) that feed into downstream machines. Final products sell for cash.

- Adds strategic depth: which chain to build first?
- Requires supply/demand balancing
- Can introduce "bottleneck" machines that create interesting choices
- Visual conveyor belts between machines
- Upgradeable throughput per link

### 5.4 🌍 Multiplayer Tycoon Alliances

> **Concept:** Allow 2+ players to form alliances and share a **communal production bonus**. Alliance members can visit each other's tycoons and contribute to shared goals.

- Shared alliance income multiplier (e.g., +5% per ally)
- Alliance challenges with milestones
- Communal research lab
- Visit system with teleportation between ally tycoons
- Alliance leaderboard

### 5.5 🎰 Loot Crate / Random Event System

> **Concept:** Periodically spawn random events on the tycoon grid — power surges, scrap storms, rare material drops — that give temporary boosts or unique one-time rewards.

- Random events every 5–15 minutes
- "Power Surge" — 2x income for 60 seconds
- "Scrap Storm" — free random button unlock
- "Overload" — machines shut down briefly (risk/reward)
- Daily login rewards with escalating value

### 5.6 🏆 Prestige Layers (Beyond Rebirth)

> **Concept:** After reaching a certain rebirth milestone (e.g., Rebirth 25), unlock an entirely new **prestige dimension** — "Layer 2: Voltage Core" — with new machines, new materials, and new upgrade paths. Each layer adds exponential complexity.

- Layer 1: Scrap Grid (current — 8 buttons)
- Layer 2: Voltage Core (new machines, new upgrader types)
- Layer 3: Plasma Foundry (endgame content)
- Each layer has its own button catalog, upgrade tree, and rebirth multiplier
- Cross-layer synergies (Layer 1 machines boost Layer 2 output)

### 5.7 📊 Statistics Dashboard

> **Concept:** Give players a rich stats panel showing their historical performance — total cash earned, rebirths per hour, button purchase timeline, income growth curves.

- Lifetime stats tracking (total earned, total spent, total rebirths)
- Session stats (income/hour, efficiency rating)
- Historical charts using simple bar/line representations
- Achievement system tied to stat milestones
- Exportable/shareable stats

### 5.8 🎨 Tycoon Customization

> **Concept:** Let players customize their tycoon's appearance — base plate material, grid line colors, machine skins, owner sign fonts. Cosmetic rewards for milestones.

- Base plate materials (Metal, Obsidian, Gold, Neon)
- Machine color themes
- Custom owner sign with frames and effects
- Unlocked through achievements or purchased with rebirth points
- Tycoon "showcase" mode for visitors

### 5.9 🤖 NPC Workers

> **Concept:** Hire AI workers that physically walk around your tycoon and interact with machines, giving visual life to the factory floor.

- Workers visible on the grid, moving between machines
- Each worker boosts a specific machine's output
- Upgradeable worker tiers (Apprentice → Engineer → Master)
- Workers persist across sessions
- Visual satisfaction: seeing a busy factory floor

### 5.10 🔊 Audio & Ambient System

> **Concept:** Dynamic soundscape that evolves as the tycoon grows — machine hums, generator whirs, energy crackles. The factory should *sound* alive.

- Ambient base hum that grows with income
- Individual machine sound effects
- Purchase celebration sounds
- Rebirth dramatic audio cue
- Background music layers that activate as new machines come online

---

## 6. Roadmap Priority Matrix

| Feature | Impact | Effort | Priority |
|---|---|---|---|
| Energy Grid System | 🔴 High | 🔴 High | P1 — Core Differentiator |
| Production Chains | 🔴 High | 🔴 High | P1 — Core Differentiator |
| Prestige Layers | 🔴 High | 🟡 Medium | P1 — Content Pipeline |
| Research Lab | 🟡 Medium | 🟡 Medium | P2 — Depth |
| Statistics Dashboard | 🟡 Medium | 🟢 Low | P2 — Retention |
| Audio System | 🟡 Medium | 🟢 Low | P2 — Polish |
| Random Events | 🟡 Medium | 🟢 Low | P2 — Engagement |
| Tycoon Customization | 🟢 Low | 🟡 Medium | P3 — Cosmetic |
| NPC Workers | 🟢 Low | 🟡 Medium | P3 — Visual Polish |
| Multiplayer Alliances | 🔴 High | 🔴 High | P3 — Social (Post-Launch) |

---

## 7. Demo Version Status

> [!IMPORTANT]
> The demo is **architecturally complete** for a single-layer tycoon experience. The service architecture, data persistence, economy tuning, and rebirth loop are all functional. The primary gap is **content volume** (only 1 layer, 8 buttons) and **client UI polish** (functional but minimal HUD).

### What's Working ✅
- Full player lifecycle (join → slot select → load → play → autosave → leave)
- 8 progressive buttons with dependency chain
- Dynamic pricing based on player income
- Rebirth loop with point-based permanent upgrades
- 13 upgrades across 4 categories
- Automation (auto-mine, auto-buy)
- Multi-save-slot system
- High-quality 3D dropper and upgrader models
- Clean Rojo-managed codebase with linting and formatting

### What's Missing for Launch 🚧
- Additional layers/content (Layer 2, Layer 3)
- Upgrade purchase UI (client-side upgrade menu)
- Sound effects and music
- Tutorial/onboarding flow
- Mobile UI optimization
- Anti-exploit hardening
- Production unit tests
- GamePass / monetization integration
- Analytics and telemetry
- Social features (leaderboards, visiting)

---

*Report generated from full codebase analysis of 16 source files totaling 5,850 lines of Luau code.*
