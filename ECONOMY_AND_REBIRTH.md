# Voltiac Empire — Economy & Rebirth Deep Dive

This document explains, in exhaustive detail, **how money is earned, how prices are set, how the rebirth cycle works, what permanent upgrades change, and what's involved in extending any of it**. Read this when you're tuning balance, designing a new mechanic, or debugging "why does this cost so much?".

The companion to this is `ONBOARDING.md` (architecture / how files fit together). This file is the one you open when the question is *numerical*.

All formulas come from `src/server/TycoonServer/EconomyService.luau`, `RebirthService.luau`, `UpgradeService.luau`, `CurrencyService.luau`, and the configs under `src/shared/TycoonShared/Config/`. Line refs use `file:line` so you can jump straight to the source.

---

## 1. The Three Currencies

| Currency | Where it's stored | Earned by | Spent on | Survives rebirth? |
|---|---|---|---|---|
| **Cash** (`$`) | `data.Cash` | passive income tick, manual mine clicks | buying buttons (machines) | **No** — wiped on rebirth (replaced with `StartingCash` + bonus) |
| **Rebirths** | `data.Rebirths` | the rebirth action itself (counter) | nothing — it's a *multiplier source*, not spent | **Yes** — only goes up |
| **Rebirth Points (RP)** | `data.RebirthPoints` | rebirthing | permanent upgrades from `UpgradeCatalog` | **Yes** — only goes down when spent |

**Cash** is the moment-to-moment loop. **Rebirths** is a permanent counter that multiplies your income (cumulative). **Rebirth Points** is the meta-currency that buys the 11 permanent upgrades.

There's no fourth currency right now. Adding one is described in §11.

---

## 2. The Income Equation

This is the single most important formula in the whole game. Defined in `EconomyService.GetCurrentIncomePerMinute` (`EconomyService.luau:127`).

```
incomePerMinute  =  baseIncome
                  × cashMultiplier            (from rebirths)
                  × globalUpgraderMultiplier  (from owned Upgrader buttons)
                  × speedMultiplier           (from FasterDroppers upgrade)
```

Each factor is computed independently and then multiplied. None of them clamp each other — they just compose.

### 2a. `baseIncome`  (`data.BaseIncomePerMinute`)

The sum of every owned Producer's income contribution. Each Producer button, when bought, adds:

```
gain  =  cost / paybackMinutes        ← EconomyService.CalculateBaseIncomeGain (line 161)
```

Where `cost` is the cost the player just paid (from `CalculateButtonCost`), and `paybackMinutes` comes from §3 below. So **a Producer always pays itself back in `paybackMinutes` of passive income**, *if nothing else changes*.

`baseIncome` resets to `EconomyConfig.StartingBaseIncomePerMinute = 0` on rebirth and is rebuilt by `EconomyService.RecalculateFromPurchasedButtons` from whichever buttons survived the rebirth.

### 2b. `cashMultiplier`  (rebirth multiplier)

```
cashMultiplier             =  1 + (Rebirths × rebirthMultiplierValue)
rebirthMultiplierValue     =  0.10 + (BetterRebirthMultiplier_level × 0.02)
```

So at 0 rebirths, multiplier = `1.0`. At 10 rebirths with 0 `BetterRebirthMultiplier` levels, it's `1 + 10×0.10 = 2.0` (i.e. 200% income). With `BetterRebirthMultiplier` maxed (level 3, +0.06), each rebirth is worth `0.16` instead of `0.10`, so 10 rebirths gives `2.6×`.

Source: `EconomyService.GetCashMultiplier` (line 58) and `GetRebirthMultiplierValue` (line 48). Knobs in `EconomyConfig.luau`:

```lua
RebirthMultiplierValue            = 0.10
BetterRebirthMultiplierPerLevel   = 0.02
```

### 2c. `globalUpgraderMultiplier`  (`data.GlobalUpgraderMultiplier`)

Starts at `1.0`. Multiplied by `1.10 + (UpgraderTier × 0.05)` for **each** owned `Upgrader` button (`EconomyService.GetUpgraderMultiplier`, line 172). So the two current upgraders contribute:

| Upgrader | Tier | Multiplier |
|---|---:|---:|
| `ScrapRefiner` | 1 | `1.15` |
| `TransformerBank` | 2 | `1.20` |

If you own both, they stack multiplicatively: `1.15 × 1.20 = 1.38`. There's no soft cap.

A button's `Kind` is `"Upgrader"` and its `UpgraderTier` lives in `ButtonCatalog`. You can also override the multiplier directly via `UpgraderMultiplier` on the button definition.

### 2d. `speedMultiplier`  (`FasterDroppers` permanent upgrade)

```
speedMultiplier  =  1 + (FasterDroppers_level × 0.05)
```

`FasterDroppers` has 3 levels (5/10/15%). Source: `EconomyService.GetProductionSpeedMultiplier` (line 87). Knob: `EconomyConfig.ProductionSpeedPerLevel = 0.05`.

This is **purely passive** — it does not affect manual click value (see §5).

### 2e. The Income Tick

`EconomyService.StartIncomeLoop` (line 315) runs a single shared scheduler across all loaded players. Every `IncomeTickSeconds = 1` second, for each player:

```
cashGain = incomePerMinute × (elapsedSeconds / 60)
CurrencyService.AddCash(player, cashGain, "IncomeTick")
```

Cash is `floor()`ed to integer in `CurrencyService.AddCash`. So *very* small per-tick gains (< 0.5 / sec) are lost to flooring — but with `MinimumPricingIncomePerMinute = 50`, your first Producer should already be paying ≥ 0.83/sec, so this only bites if you tune the floor down hard.

---

## 3. Button Cost Equation

This is the second key formula. `EconomyService.CalculateButtonCost` (line 142):

```
if buttonDef.FixedCost ≠ nil:
    return FixedCost                   ← currently only ManualMine (FixedCost = 0)

currentIncome   =  max(GetCurrentIncomePerMinute(data), MinimumPricingIncomePerMinute)
paybackMinutes  =  lerp(1.0, 5.0, ButtonIndex / TotalButtonsInLayer)
costReduction   =  clamp(ButtonCostReduction_level × 0.05, 0, 0.80)

rawCost  =  currentIncome × paybackMinutes × (1 - costReduction)
cost     =  max(MinimumCost or MinimumButtonCost=25, rawCost)
cost     =  roundTo(cost, CostRoundTo=5)        ← rounds to *nearest* 5, not up
```

### What this means in practice

* **Prices scale with current income.** Buying more Producers raises your income, which raises *future* button prices. This is a deliberate self-balancing mechanism — buttons can't outrun the player's earning rate.
* **Later buttons in a layer cost more relative to income.** `paybackMinutes` lerps from 1.0 (first button) to 5.0 (last button) using `ButtonIndex / TotalButtonsInLayer` as the alpha. The 8th button in the Scrap Grid has alpha = `8/8 = 1.0`, so its payback is the full 5 minutes.
* **`MinimumPricingIncomePerMinute = 50`** is the floor on `currentIncome` for cost calc only. It exists so the very first button isn't free when your income is 0. With the default `MinimumCost = 25` on most buttons, this doesn't matter much — but if you lower `MinimumCost`, the floor starts to bind.
* **`MinimumCost` per button** acts as a price floor. The Scrap Grid uses 100/250/600/1000/1800/3500/6000 for buttons 2–8.
* **`ButtonCostReduction`** caps at 80% (`MaximumButtonCostReduction = 0.80`) even with extra levels. Today the upgrade has 4 levels, so realistic reduction is at most `4 × 5% = 20%`.
* **Rounding is to nearest 5**, not up. Rare edge case: a `MinimumCost` like 27 will display as 25 after rounding even though the floor said 27. Keep `MinimumCost` divisible by `CostRoundTo` to avoid that.

### Producer income gain on purchase

When a Producer is bought, *exactly* the cost-paid version of the formula determines the income added:

```
baseIncomeGain  =  cost / paybackMinutes
```

Since cost was `currentIncome × paybackMinutes × (1 - costReduction) (rounded)`, the gain ≈ `currentIncome × (1 - costReduction)`. **`ButtonCostReduction` therefore reduces base income added per purchase by the same fraction.** This is intentional — cheaper buttons give proportionally less income. The economy is self-consistent.

(Subtle caveat: when `MinimumCost` is binding the rawCost from below, `gain = MinimumCost / paybackMinutes` can be *higher* than the formula would otherwise give. Early-game buttons rely on this floor to give you a meaningful first income.)

---

## 4. The Four Button Kinds

| Kind | Effect on purchase | Effect over time | Visual |
|---|---|---|---|
| `Producer` | `BaseIncomePerMinute += cost / paybackMinutes` | passive cash via the income tick | a machine model placed at `BuildPosition` |
| `Upgrader` | `GlobalUpgraderMultiplier *= 1.10 + UpgraderTier × 0.05` | every per-second tick benefits | machine model placed; no per-item routing logic — the multiplier is global |
| `ManualProducer` | `FixedCost = 0`, just unlocks the click target | cash per click (player-driven) | machine model with a `ProximityPrompt` + `ClickDetector` |
| `ZoneUnlock` | `data.UnlockedZones[ZoneId] = true` | nothing yet — zones are not consumed by gameplay | machine model placed |

Defined in `EconomyService.ApplyButtonPurchase` (line 189) and `RecalculateFromPurchasedButtons` (line 209).

`ZoneUnlock` is a hook that nothing currently reads. It's there for future "the next layer requires zone X to be unlocked" logic. Today it just sets a flag. See §11 for how to wire it up.

---

## 5. Manual Mine — How a Click Translates to Cash

Defined in `EconomyService.CalculateManualClickValue` (line 177) and gated in `ButtonService.ActivateManualMine` (line 390).

```
value  =  ManualCashPerClick × cashMultiplier × GlobalUpgraderMultiplier
value  =  max(1, floor(value + 0.5))
```

**Note what's *not* in there**: `speedMultiplier` (FasterDroppers) does **not** apply to clicks. So `FasterDroppers` only buffs passive income. If you want clicks to scale with it, change line 184 of `EconomyService.luau`.

`ManualCashPerClick` is per-button (Scrap Grid's ManualMine has 10) with `EconomyConfig.ManualMineBaseCashPerClick = 10` as the fallback if a button doesn't specify.

### Click rate limiting

```
maxClicksPerSecond  =  buttonDef.MaxClicksPerSecond or EconomyConfig.ManualMineMaxClicksPerSecond  (=8)
minimumInterval     =  1 / maxClicksPerSecond
```

The Scrap Grid's ManualMine sets `MaxClicksPerSecond = 8`, so the per-button rate caps at 8/s. Server-side enforcement lives in `ButtonService.ActivateManualMine`. The cap protects against macro spam and double-firing between supported interaction paths.

### Auto-Mine interaction

Current behavior: `AutoMine` uses its own automation timing and does not consume the manual click cooldown, so manual clicks stay responsive while automation is active.


---

## 6. The Rebirth Cycle

Source: `RebirthService.TryRebirth` (`RebirthService.luau:126`). The full sequence:

1. **Pre-check.** `RebirthService.CanRebirth` reads `data.Cash >= rebirthCost`. If not, fires `RebirthFailed` to client and returns.
2. **Snapshot the run.** Copies `PurchasedButtons`, `ButtonPurchaseOrder`, `UnlockedZones` into `previousRun`. This snapshot is the only thing that knows what to "keep."
3. **Calculate RP earned.** See §8.
4. **Increment the meta counters:**
   ```
   data.Rebirths     += 1
   data.RebirthPoints += pointsEarned
   ```
   Both happen *before* the reset. So if a permanent upgrade reads `Rebirths`, it sees the *new* (higher) value.
5. **Append to `RebirthHistory`** — `{Rebirth, Cost, PointsEarned, At}` for analytics / nostalgia.
6. **Apply reset.** `UpgradeService.ApplyRebirthReset(player, data, previousRun)`. See §9.
7. **Re-sync everything:** currency replication, rebuild the visual buttons & machines (`ButtonService.BuildTycoonForPlayer`), update tycoon attributes, re-setup upgrades, recompute rebirth cost, teleport back to the spawn pad.
8. **Fire `RebirthCompleted`** to the client with `(newRebirths, pointsEarned)`.

`Cash` is *not* zeroed by `TryRebirth` directly — `ApplyRebirthReset` overwrites `data.Cash = StartingCash + StartingCashBonus`. So the cash you spent on the rebirth cost is implicitly forfeit.

---

## 7. Rebirth Cost — How It's Calculated

This is the trickiest formula in the codebase. `EconomyService.CalculateRebirthCost` (line 284):

```
avgIncome    =  EstimateAverageIncomePerMinute(data)
targetMinutes =  clamp(60 - Rebirths × 3, 30, 60)
rawCost      =  avgIncome × targetMinutes × RebirthCostMultiplier   (=0.85)
rebirthCost  =  max(MinimumRebirthCost=5000, rawCost)
rebirthCost  =  roundTo(rebirthCost, RebirthCostRoundTo=100)
```

### `EstimateAverageIncomePerMinute` — the simulation

`EconomyService.luau:238`. The server **simulates a fresh playthrough** of the player's *current* permanent-upgrade loadout:

1. Build a synthetic `data` table with `Cash=0`, `BaseIncome=0`, `GlobalUpgraderMultiplier=1`, `PurchasedButtons={}`, but **carrying `Rebirths` and `PermanentUpgrades` over from the real player**.
2. For each button in `ButtonCatalog` order, apply its purchase to the sim (cost calc → income gain or multiplier change).
3. After each step, sample the sim's `incomePerMinute`.
4. Return the **average** of all samples (clamped above by `MinimumPricingIncomePerMinute`).

Why an average? Because target rebirth time is meant to capture roughly *the whole buying journey*, not the peak. Cost = `avgIncome × targetMinutes × 0.85` means you should be able to afford rebirth in ~`0.85 × targetMinutes` if you average your income over the run.

### `targetMinutes` shrinks per rebirth

```
EconomyConfig.TargetRebirthMinutes = {
    Start              = 60,
    ReductionPerRebirth = 3,
    Minimum            = 30,
    Maximum            = 60,
}
```

So:
* Rebirth 1: target 60 min
* Rebirth 5: target `60 - 5×3 = 45` min
* Rebirth 10+: clamps at 30 min

This intentionally tightens late-game pacing. Players are expected to be *more efficient* per rebirth as they accumulate permanent upgrades.

### What changes the rebirth cost?

* **Owning more buttons** raises current income, which raises sim-derived avg income → higher cost. *But* the cost is independent of which buttons you actually own right now — it's based on the simulated full purchase. So buying one more button *during* a rebirth run does not change the cost mid-flight (other than the rounding).
* **`Rebirths` count** lowers `targetMinutes` → lowers cost.
* **`BetterRebirthMultiplier` upgrade** raises `cashMultiplier` → raises sim income → raises cost.
* **`FasterDroppers` upgrade** raises `speedMultiplier` → raises sim income → raises cost.
* **`ButtonCostReduction` upgrade** lowers each simulated button's cost → lowers each simulated `baseIncomeGain` → lowers sim income → **lowers** rebirth cost too. So cheap buttons compound: lower per-button cost, *and* a lower bar to rebirth.
* **`MinimumRebirthCost = 5000`** is the absolute floor.
* **`MinimumPricingIncomePerMinute = 50`** floors the avg income too — which floors `rawCost = 50 × 60 × 0.85 = 2550`. That's below `MinimumRebirthCost`, so the floor that actually bites is the 5000.

### Worked example — first rebirth, no upgrades

With the current `ButtonCatalog`:
1. Sim: ManualMine (FixedCost=0, no income, no multiplier change) → income 0, sample 0.
   *Actually `ManualMine` is `Kind="ManualProducer"` so it's not visited in the sim at all — only Producer / Upgrader / ZoneUnlock are.*
2. Sim: BasicDropper (Producer, button 2/8 → payback ≈ 1.5 min). Initial income is 0 so the floor `MinimumPricingIncomePerMinute = 50` kicks in. cost = `max(100, 50 × 1.5)` = `max(100, 75)` = 100 → rounded 100. gain = `100 / 1.5 ≈ 66.67`. Sim base income → 66.67. Sample 66.67.
3. Sim: ScrapDropper (button 3/8 → payback 2.5). cost = `max(250, 66.67 × 2.5) = max(250, 166.67) = 250`. gain = `250/2.5 = 100`. Base → 166.67. Sample 166.67.
4. Sim: CopperConductor (4/8 → payback 3.0). cost = `max(600, 166.67 × 3.0)` = `max(600, 500)` = 600 (rounded 600). gain = `600/3 = 200`. Base → 366.67. Sample 366.67.
5. Sim: ScrapRefiner (Upgrader, tier 1, ×1.15). Multiplier → 1.15. Sample = `366.67 × 1.15 ≈ 421.67`.
6. Sim: VoltageRelay (6/8 → payback 4.0). cost = `max(1800, 421.67 × 4)` = `max(1800, 1686.68)` = 1800. gain = `1800/4 = 450`. Base → 816.67. Sample = `816.67 × 1.15 ≈ 939.17`.
7. Sim: TransformerBank (Upgrader, tier 2, ×1.20). Multiplier → 1.38. Sample = `816.67 × 1.38 ≈ 1127`.
8. Sim: ScrapYardZone (ZoneUnlock — no econ change). Sample = same `1127`.

Avg of `{66.67, 166.67, 366.67, 421.67, 939.17, 1127, 1127}` ≈ **602/min**.

`rawCost = 602 × 60 × 0.85 ≈ 30,720` → rounded to **`30,700`**. Above the 5000 floor, so that's the first rebirth cost.

(Small differences are expected — actual code uses `roundTo` on each cost, etc. The point: it's deterministic and you can hand-check it.)

---

## 8. Rebirth Points (RP) — Earning

`RebirthService.GetRebirthPointsEarned` (line 61):

```
basePoints  =  1 + floor(Rebirths / RebirthPointInterval)        ← Rebirths is pre-rebirth
points      =  max(1, floor(basePoints × RebirthPointBonusMultiplier))
```

* `RebirthPointInterval = 5`. So you get +1 to base every 5 rebirths.
  * Rebirths 0–4: base = 1
  * Rebirths 5–9: base = 2
  * Rebirths 10–14: base = 3
* `RebirthPointBonusMultipliers = {1, 1.25, 1.5, 2}`, indexed by `RebirthPointBonus_level + 1`. So:
  * Level 0 → ×1.00
  * Level 1 → ×1.25
  * Level 2 → ×1.50
  * Level 3 → ×2.00 (max)

At 10 rebirths with `RebirthPointBonus` maxed: `floor(3 × 2.0) = 6` RP per rebirth.

The `floor` happens after the multiply, so fractional bonuses can be lost. Example: at 1 base point with ×1.25, you still only get `floor(1.25) = 1`. The bonus only starts paying off once base is high enough that the fractional part lands above an integer boundary.

---

## 9. Rebirth Reset — What Survives

`UpgradeService.ApplyRebirthReset` (`UpgradeService.luau:195`). Called from `RebirthService.TryRebirth` after the meta counters are bumped. Receives the *previous run's* purchased buttons / order / zones.

### Always reset (zeroed)

| Field | Reset to |
|---|---|
| `Cash` | `StartingCash + GetStartingCashBonus(data)` |
| `BaseIncomePerMinute` | `StartingBaseIncomePerMinute = 0` |
| `IncomePerMinute` | `0` (recomputed immediately after) |
| `GlobalUpgraderMultiplier` | `StartingGlobalUpgraderMultiplier = 1` |
| `PurchasedButtons` | `{}` (then keep-list re-adds entries) |
| `ButtonPurchaseOrder` | `{}` (then keep-list re-adds entries) |
| `UnlockedZones` | `{}` (then `KeepZoneUnlocks` may keep eligible zones within the preservation cap) |

### Always *kept* (no upgrade required)

* `ManualMine` — re-added unconditionally (`keepButton(data, "ManualMine")`).
* `Rebirths`, `RebirthPoints`, `PermanentUpgrades`, `RebirthHistory` — never touched by reset.

### Conditionally kept (per upgrade)

| Upgrade | Effect |
|---|---|
| `KeepButtons` (max 2; per-level keep counts `{0, 1, 3}`) | Keeps the **first N** entries of `previousRun.ButtonPurchaseOrder` that are still in `previousRun.PurchasedButtons`. *Order matters* — you keep your earliest buys first. |
| `KeepStarterDropper` (max 1) | If you owned `BasicDropper`, keep it. |
| `KeepFirstUpgrader` (max 1) | If you owned `ScrapRefiner`, keep it. |
| `KeepZoneUnlocks` (max 1) | Re-adds owned `ZoneUnlock` buttons only if they are within `RebirthPreservedButtonIndexLimit`; current zone buttons are above the first-five cap. |
| `StartingCash` (max 3; values `{0, 100, 250, 500}`) | Adds that much to the post-reset `Cash`. |

### `keepButton` is recursive

`UpgradeService.luau:80`:

```lua
local function keepButton(data, buttonId)
    local buttonDef = buttonCatalog.GetButton(buttonId)
    for _, requiredButtonId in ipairs(buttonDef.Requires or {}) do
        keepButton(data, requiredButtonId)        -- recurse on prereqs
    end
    -- then add this button if not already added
end
```

This means **keeping a button automatically keeps its entire `Requires` chain**. Otherwise a kept `ScrapRefiner` would have no prerequisites and `BuildTycoonForPlayer` would not show it correctly. This is the reason a single keep can cascade to several.

### Recompute step

After the keep-list is built, `EconomyService.RecalculateFromPurchasedButtons` (`EconomyService.luau:209`) walks the catalog **in order** and re-applies each kept button's economic effect:

```
for buttonDef in catalog:
    if data.PurchasedButtons[buttonDef.Id]:
        push to ButtonPurchaseOrder
        if Producer:    BaseIncomePerMinute += CalculateBaseIncomeGain(def, CalculateButtonCost(data, def))
        if Upgrader:    GlobalUpgraderMultiplier *= GetUpgraderMultiplier(def)
        if ZoneUnlock:  UnlockedZones[ZoneId] = true
```

⚠️ **Subtlety:** `CalculateButtonCost` here uses the *currently-being-rebuilt* `data`, so each kept Producer's recalculated cost reflects the income from earlier kept Producers in the same loop. The rebuild order is `ButtonCatalog.Buttons[]` order — which is the natural progression (early buttons first). This generally produces sane numbers, but it does mean **a kept `ScrapRefiner` won't restore the same multiplier-derived income as if the player had bought it fresh after some Producers** — only a tiny rounding-level effect, but worth knowing if you ever see "kept buttons gave me less income than expected."

---

## 10. The 11 Permanent Upgrades — what each knob does

Defined in `UpgradeCatalog.luau`. The level is stored in `data.PermanentUpgrades[upgradeId]`. Each upgrade is **read by exactly one place**, listed in the table.

| Id | Category | Max | Costs (RP) | Read by | Effect |
|---|---|---:|---|---|---|
| `AutoMine` | Automation | 2 | 1, 3 | `UpgradeService.StartPlayer` (line 256) | Server auto-clicks `ManualMine` at `{0,1,3}` clicks/sec from `EconomyConfig.AutoMineClicksPerSecondByLevel`. |
| `AutoBuyBasic` | Automation | 1 | 4 | `UpgradeService.StartPlayer` (line 271) | Every `AutoBuyIntervalSeconds=2`, attempts to purchase the first not-owned button in `EconomyConfig.AutoBuyBasicButtonIds = {ManualMine, BasicDropper, ScrapDropper, CopperConductor, ScrapRefiner}`. |
| `KeepButtons` | Preservation | 2 | 2, 5 | `UpgradeService.ApplyRebirthReset` | Keeps the first `{0,1,3}` buttons of `previousRun.ButtonPurchaseOrder` after rebirth, capped by `EconomyConfig.RebirthPreservedButtonIndexLimit = 5`. |
| `KeepStarterDropper` | Preservation | 1 | 3 | `UpgradeService.ApplyRebirthReset` | Keeps `BasicDropper` if owned. |
| `KeepFirstUpgrader` | Preservation | 1 | 5 | `UpgradeService.ApplyRebirthReset` | Keeps `ScrapRefiner` if owned. |
| `KeepZoneUnlocks` | Preservation | 1 | 4 | `UpgradeService.ApplyRebirthReset` | Keeps zone unlocks only if they fit inside `RebirthPreservedButtonIndexLimit`; with the current catalog this prevents late zone unlocks from restoring the whole non-Oreworks chain. |
| `ButtonCostReduction` | Economy | 4 | 1, 2, 3, 4 | `EconomyService.GetButtonCostReduction` | `(1 - level × 0.05)` multiplier on every button's `CalculateButtonCost`. Capped at 80%. |
| `BetterRebirthMultiplier` | Economy | 3 | 2, 4, 6 | `EconomyService.GetRebirthMultiplierValue` | Adds `level × 0.02` to the `0.10` per-rebirth multiplier value. |
| `RebirthPointBonus` | Economy | 3 | 3, 5, 8 | `EconomyService.GetRebirthPointBonusMultiplier` (called by `RebirthService.GetRebirthPointsEarned`) | Multiplies RP earned per rebirth by `{1, 1.25, 1.5, 2}`. |
| `StartingCash` | Speed | 3 | 1, 2, 3 | `EconomyService.GetStartingCashBonus` (called by `ApplyRebirthReset`) | Adds `{0, 100, 250, 500}` to Cash post-rebirth. |
| `FasterDroppers` | Speed | 3 | 2, 3, 5 | `EconomyService.GetProductionSpeedMultiplier` | Multiplies `incomePerMinute` by `1 + level × 0.05`. **Does not affect manual clicks.** |

### Total RP cost to max every upgrade

Sum of every cost in every level: **84 RP**.

* AutoMine: 1+3 = 4
* AutoBuyBasic: 4
* KeepButtons: 2+5 = 7
* KeepStarterDropper: 3
* KeepFirstUpgrader: 5
* KeepZoneUnlocks: 4
* ButtonCostReduction: 1+2+3+4 = 10
* BetterRebirthMultiplier: 2+4+6 = 12
* RebirthPointBonus: 3+5+8 = 16
* StartingCash: 1+2+3 = 6
* FasterDroppers: 2+3+5 = 10
* **Total: 84 RP**

At a base 1 RP/rebirth (Rebirths < 5), that's 84 rebirths to fully max — but the moment you cross Rebirths 5 and 10 the rate goes up, and any `RebirthPointBonus` levels you pick up early compound. Realistic full-clear is much faster than 84 rebirths.

---

## 11. Money / Multiplier Sources & Sinks — exhaustive

Every place a number changes. If something feels "off", trace through this list.

### Cash sources (writes that *add* to `data.Cash`)

| Source | Function | Reason tag |
|---|---|---|
| Income tick | `EconomyService.processIncomeTick` → `CurrencyService.AddCash` | `"IncomeTick"` |
| Manual mine click | `ButtonService.ActivateManualMine` → `CurrencyService.AddCash` | `"ManualMine"` |
| AutoMine automation | (calls `ActivateManualMine`, same path) | `"ManualMine"` |
| Starting cash on rebirth | `UpgradeService.ApplyRebirthReset` (direct assignment, not `AddCash`) | n/a |

There is **no admin/dev `AddCash` command** today. Adding one is trivial: a Studio command-bar `CurrencyService.AddCash(player, 1e6, "Debug")` works because `CurrencyService` is a `require`-able module. Add a `Player.Chatted` debug hook for in-game testing if needed.

### Cash sinks (writes that *subtract*)

| Sink | Function | Reason tag |
|---|---|---|
| Button purchase | `ButtonService.PurchaseButton` → `CurrencyService.SpendCash` | `"ButtonPurchase"` |
| AutoBuyBasic automation | (calls `PurchaseButton`, same path) | `"ButtonPurchase"` |
| Rebirth | `ApplyRebirthReset` resets `Cash` directly (overwrite, not `SpendCash`) | n/a |

`SpendCash` returns `(success, balance)` — never goes negative.

### RP sources

| Source | Function |
|---|---|
| Rebirth | `RebirthService.TryRebirth` → `data.RebirthPoints += pointsEarned` |

That's the *only* source. If you want bonus RP from achievements, daily logins, etc., they'd be added in a new service and would just `data.RebirthPoints += n; CurrencyService.SyncPlayerValues(player, data)`.

### RP sinks

| Sink | Function |
|---|---|
| Buying a permanent upgrade | `UpgradeService.PurchaseUpgrade` → `data.RebirthPoints -= cost` |

### Multiplier modifiers (knobs that scale income or cost)

| Modifier | Source | Affects |
|---|---|---|
| `cashMultiplier` (rebirths × per-rebirth value) | `Rebirths` count + `BetterRebirthMultiplier` upgrade | passive income, manual click value |
| `globalUpgraderMultiplier` | each owned `Upgrader` button | passive income, manual click value |
| `speedMultiplier` | `FasterDroppers` upgrade | passive income only (not clicks) |
| `costReductionModifier` (`1 - reduction`) | `ButtonCostReduction` upgrade | every button's cost |
| `RebirthPointBonusMultiplier` | `RebirthPointBonus` upgrade | RP earned per rebirth |
| `StartingCashBonus` (additive, not multiplicative) | `StartingCash` upgrade | post-rebirth `Cash` |

### Replication

Every Cash change goes through `CurrencyService.SyncPlayerValues` (`CurrencyService.luau:61`), which writes:
* **Player attributes:** `Cash`, `Rebirths`, `RebirthPoints`, `IncomePerMinute`, `BaseIncomePerMinute`, `GlobalUpgraderMultiplier` — these are what the HUD reads.
* **`leaderstats`:** integer `Cash`, `Rebirths`, `RebirthPoints` — these populate the Roblox player list.
* **`VoltiacStats` folder:** `IncomePerMinute`, `BaseIncomePerMinute`, `GlobalUpgraderMultiplier` `NumberValue`s.
* **`CashChanged` RemoteEvent** (legacy ping for the HUD's cached `latestCash` field).

So: **server is canonical, client reads attributes**. Don't add new client-side cash tracking — extend `SyncPlayerValues` to set a new attribute and have the HUD listen via `GetAttributeChangedSignal`.

---

## 12. Composition Order Matters

When multipliers stack, the order is fixed by `GetCurrentIncomePerMinute`:

```
incomePerMinute = baseIncome × cashMultiplier × globalUpgraderMultiplier × speedMultiplier
```

All three are multiplicative, all act on the same base. So the *commutative* result is `base × (cm × gum × sm)`. There's no "first apply rebirth then upgraders" semantic — it's a single product. **If you add a 4th multiplier**, just multiply it in here.

For the manual click value, the order is:

```
clickValue = ManualCashPerClick × cashMultiplier × GlobalUpgraderMultiplier
```

Note `speedMultiplier` is excluded — see §5.

---

## 13. Extending the Economy — Can I…?

Short answer: **yes, almost everything is config-driven and fits into one of these patterns.** Long answer below.

### …add a new Producer / Upgrader / button?

Yes. Edit `ButtonCatalog.luau`. No code change needed. Bump `TotalButtonsInLayer` on every button if you grow the layer. Make sure a matching `Build_<Id>` model exists in `ReplicatedStorage.TycoonModelAssets` (Studio-authored).

### …add a new button **kind**?

Currently `EconomyService.ApplyButtonPurchase` and `RecalculateFromPurchasedButtons` switch on four kinds: `Producer`, `Upgrader`, `ManualProducer` (handled implicitly — has `FixedCost = 0` and is interaction-only), `ZoneUnlock`. To add a fifth (say, `Modifier` that adds a flat amount to `BaseIncomePerMinute` regardless of formula), add an `elseif` branch in **both** functions. You also need to handle it in `EstimateAverageIncomePerMinute` for the rebirth-cost simulation to behave correctly.

### …add a second production layer ("Tier 2")?

The code calls today's catalog "Layer 1" (`ButtonCatalog.LayerId = "ScrapGrid"`). The cleanest path:

1. Create `Layer2Config.luau` and `Layer2Catalog.luau`. Or refactor `ButtonCatalog` into multiple sub-tables and introduce a `LayerCatalog` aggregator.
2. Decide gating — probably tie it to a `ZoneUnlock` button being purchased on Layer 1 (this is what `ScrapYardZone` is for today, but nothing reads it yet).
3. Have `ButtonService.BuildTycoonForPlayer` walk the union of catalogs, but only render Layer 2 buttons if the gating zone is in `data.UnlockedZones`.
4. Decide: does `EstimateAverageIncomePerMinute` simulate Layer 2 too? Probably yes if Layer 2 is unlocked, otherwise rebirth cost is a lie.

This is the biggest near-term feature the architecture is *ready for* — see §13 "Current Gaps" in `CURRENT_SCRIPT_MAP.md`.

### …add a new currency (e.g. "Voltage")?

Not as plug-and-play, but the pattern is clear:
1. Add the field to `DEFAULT_DATA` in `PlayerDataService.luau` and to `normalizeData`'s number-key list.
2. Add a service `VoltageService.luau` (or extend `CurrencyService.luau` — it's currently Cash-specific). Mirror `AddCash`/`SpendCash`/`SyncPlayerValues`.
3. Add the matching `leaderstats` `IntValue` and player attribute in `CurrencyService.SetupPlayer`.
4. Decide what produces it (button kind? rebirth side-effect? new automation?) and what spends it (new upgrade tree?).
5. Decide what rebirth does to it — survive (like RP) or wipe (like Cash)?
6. Add HUD rendering in `VoltiacHudClient.client.luau`.

The economy formulas in `EconomyService` are explicitly Cash-centric. If your new currency has its own production formula, write it as `VoltageService.GetCurrentVoltagePerMinute` in parallel rather than overloading `GetCurrentIncomePerMinute`.

### …add a new permanent upgrade?

Yes. Edit `UpgradeCatalog.luau` (entry with `Id`, `Category`, `MaxLevel`, `Costs[]`, `LevelText[]`). Then wire its effect into the right read site:

* Affects passive income → add a `GetX(data)` helper in `EconomyService` and multiply it into `GetCurrentIncomePerMinute`.
* Affects a button's cost → add a multiplier alongside `GetButtonCostReduction` in `CalculateButtonCost`.
* Affects rebirth cost → already handled if it changes income, since `EstimateAverageIncomePerMinute` reuses the same income formula. If it changes only the cost calc itself (e.g. "rebirth cost reduction"), add a new modifier in `CalculateRebirthCost`.
* Affects rebirth keep-list → add an `if getLevel(data, "MyUpgrade") > 0 then keepButton(...)` block in `ApplyRebirthReset`.
* Adds an automation → extend the loop in `UpgradeService.StartPlayer`.

The HUD's Rebirth Shop builds itself from `UpgradeCatalog.GetCategories()`, so no client code changes needed.

### …add a new income source?

Three patterns, depending on cadence:

| Pattern | Where to wire it | Example |
|---|---|---|
| Per-tick passive | `EconomyService.processIncomeTick` (or its own scheduler) | a new "ambient" income |
| Per-event | `CurrencyService.AddCash(player, amount, reason)` from anywhere | quest reward, daily login, dev product |
| Per-action (player-driven) | New button `Kind` or new prompt logic in `ButtonService` | a "Sell Stockpile" button |

All three converge on `CurrencyService.AddCash`. **Always go through `CurrencyService` so replication, leaderstats, and `CashChanged` fire correctly.**

### …add a new sink (something that costs cash that isn't a button)?

Use `CurrencyService.SpendCash(player, amount, reason)`. It returns `(success, newBalance)`. Reject the action server-side on `not success`. Done.

Example: a "Boost income for 60 seconds for $10000" button. New service `BoostService` with a `Buy(player)` function that calls `SpendCash`, then sets a temporary attribute `IncomeBoostUntil = os.clock() + 60`, and modifies `GetCurrentIncomePerMinute` to read that attribute.

### …add bonus RP not from rebirth?

`data.RebirthPoints += amount; CurrencyService.SyncPlayerValues(player, data)`. Done. The HUD's RP shop refreshes from the `RebirthPoints` attribute via `GetAttributeChangedSignal`.

### …change pricing scaling globally?

`EconomyConfig.luau` is your file. The big knobs:
* `PaybackMinutes.{Minimum, Maximum}` — stretch or compress the cost ramp within a layer.
* `MinimumPricingIncomePerMinute` — early-game floor, raise to make starters more expensive.
* `MinimumButtonCost` / per-button `MinimumCost` — floor on absolute price.
* `RebirthCostMultiplier` — how aggressive the rebirth pacing is. Lower = faster rebirths.
* `TargetRebirthMinutes.{Start, ReductionPerRebirth, Min, Max}` — the time-budget curve.

### …rebalance for shorter/longer sessions?

Two main levers:

* **Shorter sessions** → lower `RebirthCostMultiplier` (e.g. 0.5), or lower `TargetRebirthMinutes.Start` (e.g. 30), or both. Also consider raising `MinimumPricingIncomePerMinute` to make early income punchier.
* **Longer sessions** → opposite, plus consider widening `PaybackMinutes.Maximum` so late buttons feel weightier.

---

## 14. Where the Economy Touches the World

Every numeric change updates display in two ways:

1. **Player attributes** (read by the HUD): `Cash`, `IncomePerMinute`, `BaseIncomePerMinute`, `GlobalUpgraderMultiplier`, `Rebirths`, `RebirthPoints`, `RebirthCost`, `TargetRebirthMinutes`, `CashMultiplier`, `RebirthPointsEarned`, `RebirthMultiplierValue`, `RebirthPointBonus`, `Upgrade_<Id>` (one per upgrade).
2. **Tycoon attributes** (set by `TycoonService.UpdateTycoonStats` and `setTycoonEconomyAttributes` in `ButtonService`): the same numbers on the per-player tycoon model. Useful if you want to put cash signs above the plot etc.

If you add a new economic value the HUD should display, add it as a player attribute in `CurrencyService.SyncPlayerValues` (or a new sync helper) and make the HUD listen to its `GetAttributeChangedSignal`. **Don't** invent a new RemoteEvent for state — it's already replicated by attributes. RemoteEvents are for *events*, not *state*.

---

## 15. Footguns & Gotchas

* **`MinimumPricingIncomePerMinute` floors the cost calc but not the income tick.** So at game start you have $0/min real income, but buttons price as if you had $50/min. This is intentional but easy to miss when debugging "why does my new button cost so much."
* **`roundTo` rounds to nearest, not up.** Costs ending in 2 round down to 0 (then floored to `MinimumCost`). Costs ending in 8 round up. Plan `MinimumCost` values divisible by `CostRoundTo` to avoid surprise.
* **`RebirthService.TryRebirth` increments `Rebirths` *before* `ApplyRebirthReset`.** So `GetStartingCashBonus` sees the new (higher) rebirth count when it runs. Doesn't matter today because `StartingCash` doesn't depend on rebirth count, but it would matter if you made it scale.
* **`floor` after RP bonus multiply.** `floor(1 × 1.25) = 1`, so the first RP-bonus level does nothing while you're at base = 1. Players will notice.
* **Manual click does not benefit from `FasterDroppers`.** If you change this, also update the HUD's `calculateMaxIncome` since it currently estimates passive max only.
* **Income tick is integer-rounded.** Sub-1-cash-per-tick gain is lost. With `IncomeTickSeconds = 1`, that's anything below ~60/min.
* **`Cash` is `floor()`ed at every `AddCash` call** (`CurrencyService.luau:127`). So fractional cents accumulate then truncate, not the other way. Consider this if you ever want millisecond-precision economy.
* **`EstimateAverageIncomePerMinute` simulates the *whole* catalog regardless of what the player owns.** This is correct for "how much should next rebirth cost" because it's a forward-looking estimate. But it means the cost is *the same* whether you've bought 1 or 7 buttons in this run. Players may notice "my rebirth cost didn't go up after buying a button."
* **`AutoBuyBasic` only knows about the 5 hard-coded button IDs in `EconomyConfig.AutoBuyBasicButtonIds`.** The current cap is the first five progression buttons: `ManualMine`, `BasicDropper`, `ScrapDropper`, `CopperConductor`, and `ScrapRefiner`.
* **The shared income scheduler exits when no one has a loop registered, then restarts on the next `StartIncomeLoop`.** Don't add per-player scheduler state outside `incomePlayersByUserId`, or it'll leak across shutdowns.
* **`UnlockedZones` is set but never read** by gameplay today. The `ScrapYardZone` button purchase unlocks `data.UnlockedZones["ScrapYard"] = true`, but no system reacts to that flag. It's there for the next layer.
* **`KeepZoneUnlocks` does NOT preserve late zone chains anymore.** Rebirth preservation is capped by `EconomyConfig.RebirthPreservedButtonIndexLimit = 5`, so maxing the rebirth shop cannot resurrect every non-Oreworks prerequisite after rebirth.

---

## 16. Tuning Playbook (when a tester says "it's too slow / too fast")

| Symptom | First knob to try | File |
|---|---|---|
| "First button takes too long to afford" | Lower `MinimumCost` on `BasicDropper`, or lower `MinimumPricingIncomePerMinute` so cost calc gives a smaller floor | `ButtonCatalog.luau`, `EconomyConfig.luau` |
| "Late-game buttons feel cheap" | Raise `PaybackMinutes.Maximum` to 6–8, or raise individual `MinimumCost` values | `EconomyConfig.luau`, `ButtonCatalog.luau` |
| "Rebirth takes forever" | Lower `RebirthCostMultiplier` or `TargetRebirthMinutes.Start` | `EconomyConfig.luau` |
| "Rebirths feel too rewarding too fast" | Lower `RebirthMultiplierValue`, or raise `MinimumRebirthCost` | `EconomyConfig.luau` |
| "Permanent upgrades take ages to afford" | Lower the `Costs` arrays in `UpgradeCatalog.luau`, or raise `RebirthPointInterval` to give base RP faster (lower the interval) | `UpgradeCatalog.luau`, `EconomyConfig.luau` |
| "Manual mining feels weak" | Raise `ManualCashPerClick` on the `ManualMine` button entry, or include `speedMultiplier` in `CalculateManualClickValue` | `ButtonCatalog.luau`, `EconomyService.luau` |
| "Income spikes too hard from `ScrapRefiner`" | Lower its `UpgraderTier` or override with `UpgraderMultiplier = 1.10` directly on the button | `ButtonCatalog.luau` |
| "Auto-mine feels OP" | Lower `AutoMineClicksPerSecondByLevel` from `{0,1,3}` to `{0,1,2}` | `EconomyConfig.luau` |

After any tuning change, **resimulate the rebirth cost in your head** (or print `EconomyService.EstimateAverageIncomePerMinute(data)` from a Studio command-bar) to confirm the rebirth pacing still makes sense. The simulation is the canonical answer; trust it over intuition.

---

## 17. Quick Reference Card

```
== Income tick (every 1s) ==
cashGain = (baseIncome × cashMul × upgraderMul × speedMul) × (elapsed / 60)

== cashMul ==
1 + Rebirths × (0.10 + BetterRebirthMultiplier_lvl × 0.02)

== Button cost ==
max(MinimumCost, max(currentIncome, 50) × paybackMinutes × (1 - clamp(ButtonCostReduction_lvl × 0.05, 0, 0.80)))
rounded to nearest 5

== paybackMinutes ==
lerp(1.0, 5.0, ButtonIndex / TotalButtonsInLayer)

== Producer income gain ==
cost / paybackMinutes

== Upgrader multiplier added on buy ==
1.10 + UpgraderTier × 0.05

== Manual click value ==
ManualCashPerClick × cashMul × upgraderMul       (no speedMul!)

== Rebirth cost ==
max(5000, simAvgIncome × clamp(60 - Rebirths × 3, 30, 60) × 0.85)
rounded to nearest 100

== RP earned per rebirth ==
floor((1 + floor(Rebirths / 5)) × {1, 1.25, 1.5, 2}[RebirthPointBonus_lvl + 1])
clamped to ≥ 1
```
