local EconomyService = {}

local economyConfig = nil
local playerDataService = nil
local currencyService = nil
local buttonCatalog = nil
local rngConfig = nil
local incomeTickEarnedRemote = nil
local incomePlayersByUserId = {}
local incomeSchedulerRunning = false

local function lerp(a, b, alpha)
	return a + (b - a) * alpha
end

local function roundTo(value, increment)
	increment = increment or 1
	return math.floor((value / increment) + 0.5) * increment
end

local function ensureData(playerOrData)
	if type(playerOrData) == "table" and playerOrData.Cash ~= nil then
		return playerDataService.NormalizeData(playerOrData)
	end
	local data = playerDataService.GetSessionData(playerOrData)
	return data and playerDataService.NormalizeData(data) or nil
end

local function getUpgradeLevel(data, upgradeId)
	local upgrades = data.PermanentUpgrades or {}
	local level = upgrades[upgradeId]
	if type(level) ~= "number" then
		return 0
	end
	return level
end

function EconomyService.Init(
	config,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedButtonCatalog,
	injectedRngConfig
)
	economyConfig = config
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	buttonCatalog = injectedButtonCatalog
	rngConfig = injectedRngConfig
	local remotes =
		game:GetService("ReplicatedStorage"):WaitForChild("TycoonShared"):WaitForChild("Remotes")
	incomeTickEarnedRemote = remotes:FindFirstChild("IncomeTickEarned")
end

function EconomyService.GetRebirthMultiplierValue(data)
	data = ensureData(data)
	if not data then
		return economyConfig.RebirthMultiplierValue
	end
	local bonusLevel = getUpgradeLevel(data, "BetterRebirthMultiplier")
	return economyConfig.RebirthMultiplierValue
		+ bonusLevel * economyConfig.BetterRebirthMultiplierPerLevel
end

function EconomyService.GetCashMultiplier(data)
	data = ensureData(data)
	if not data then
		return 1
	end
	return 1 + ((data.Rebirths or 0) * EconomyService.GetRebirthMultiplierValue(data))
end

function EconomyService.GetRebirthPointBonusMultiplier(data)
	data = ensureData(data)
	if not data then
		return economyConfig.RebirthPointBonusDefault
	end
	local level = getUpgradeLevel(data, "RebirthPointBonus")
	local multipliers = economyConfig.RebirthPointBonusMultipliers
	return multipliers[math.clamp(level + 1, 1, #multipliers)]
		or economyConfig.RebirthPointBonusDefault
end

function EconomyService.GetStartingCashBonus(data)
	data = ensureData(data)
	if not data then
		return 0
	end
	local level = getUpgradeLevel(data, "StartingCash")
	local values = economyConfig.StartingCashByLevel
	return values[math.clamp(level + 1, 1, #values)] or 0
end

function EconomyService.GetProductionSpeedMultiplier(data)
	data = ensureData(data)
	if not data then
		return 1
	end
	local level = getUpgradeLevel(data, "FasterDroppers")
	return 1 + level * economyConfig.ProductionSpeedPerLevel
end

local function getActiveMachineBuffMultiplier(data, buffType)
	data = ensureData(data)
	if not data then
		return 1
	end
	local buffs = data.ActiveMachineBuffs or {}
	local now = os.time()
	local multiplier = 1
	for buffId, buff in pairs(buffs) do
		if type(buff) ~= "table" or (buff.ExpiresAt or 0) <= now then
			buffs[buffId] = nil
		elseif buff.Type == buffType then
			multiplier *= buff.Multiplier or 1
		end
	end
	return multiplier
end

function EconomyService.GetEffectiveGlobalUpgraderMultiplier(data)
	data = ensureData(data)
	if not data then
		return economyConfig.StartingGlobalUpgraderMultiplier
	end
	local baseMultiplier = data.GlobalUpgraderMultiplier
		or economyConfig.StartingGlobalUpgraderMultiplier
	local effectiveMultiplier = baseMultiplier
		* getActiveMachineBuffMultiplier(data, "GlobalUpgrader")
	data.EffectiveGlobalUpgraderMultiplier = effectiveMultiplier
	return effectiveMultiplier
end

function EconomyService.GetEffectiveProductionSpeedMultiplier(data)
	data = ensureData(data)
	if not data then
		return 1
	end
	local effectiveMultiplier = EconomyService.GetProductionSpeedMultiplier(data)
		* getActiveMachineBuffMultiplier(data, "ProductionSpeed")
	data.EffectiveProductionSpeedMultiplier = effectiveMultiplier
	return effectiveMultiplier
end

function EconomyService.GetButtonCostReduction(data)
	data = ensureData(data)
	if not data then
		return 0
	end
	local level = getUpgradeLevel(data, "ButtonCostReduction")
	local reduction = level * economyConfig.ButtonCostReductionPerLevel
	return math.clamp(reduction, 0, economyConfig.MaximumButtonCostReduction)
end

function EconomyService.GetCostReductionModifier(data)
	return 1 - EconomyService.GetButtonCostReduction(data)
end

function EconomyService.GetTargetMinutes(rebirths)
	local settings = economyConfig.TargetRebirthMinutes
	return math.clamp(
		settings.Start - ((rebirths or 0) * settings.ReductionPerRebirth),
		settings.Minimum,
		settings.Maximum
	)
end

function EconomyService.GetPaybackMinutes(buttonDef)
	local minimum = economyConfig.PaybackMinutes.Minimum
	local maximum = economyConfig.PaybackMinutes.Maximum
	local total = math.max(buttonDef.TotalButtonsInLayer or 1, 1)
	local alpha = math.clamp((buttonDef.ButtonIndex or total) / total, 0, 1)
	return lerp(minimum, maximum, alpha)
end

function EconomyService.GetProducerTier(data, buttonId)
	data = ensureData(data)
	if not data or not buttonId then
		return 0
	end
	local tiers = data.ProducerTiers or {}
	local tier = tiers[buttonId]
	if type(tier) ~= "number" then
		return 0
	end
	return math.max(math.floor(tier), 0)
end

function EconomyService.GetProducerTierMultiplier(data, buttonDef)
	if not rngConfig or not buttonDef or buttonDef.Kind ~= "Producer" then
		return 1
	end
	return rngConfig.GetTierMultiplier(EconomyService.GetProducerTier(data, buttonDef.Id))
end

function EconomyService.GetCurrentIncomePerMinute(data)
	data = ensureData(data)
	if not data then
		return 0
	end
	local baseIncome = data.BaseIncomePerMinute or economyConfig.StartingBaseIncomePerMinute
	local cashMultiplier = EconomyService.GetCashMultiplier(data)
	local globalUpgraderMultiplier = EconomyService.GetEffectiveGlobalUpgraderMultiplier(data)
	local speedMultiplier = EconomyService.GetEffectiveProductionSpeedMultiplier(data)
	local incomePerMinute = baseIncome * cashMultiplier * globalUpgraderMultiplier * speedMultiplier
	data.EffectiveGlobalUpgraderMultiplier = globalUpgraderMultiplier
	data.EffectiveProductionSpeedMultiplier = speedMultiplier
	data.IncomePerMinute = incomePerMinute
	return incomePerMinute
end

function EconomyService.CalculateButtonCost(playerOrData, buttonDef)
	assert(buttonDef, "CalculateButtonCost requires buttonDef")
	local data = ensureData(playerOrData)
	if buttonDef.FixedCost ~= nil then
		return buttonDef.FixedCost
	end
	if not data then
		return buttonDef.MinimumCost or economyConfig.MinimumButtonCost
	end
	local currentIncome = math.max(
		EconomyService.GetCurrentIncomePerMinute(data),
		economyConfig.MinimumPricingIncomePerMinute
	)
	local paybackMinutes = EconomyService.GetPaybackMinutes(buttonDef)
	local rawCost = currentIncome * paybackMinutes * EconomyService.GetCostReductionModifier(data)
	local cost = math.max(buttonDef.MinimumCost or economyConfig.MinimumButtonCost, rawCost)
	return roundTo(cost, economyConfig.CostRoundTo)
end

function EconomyService.CalculateBaseIncomeGain(buttonDef, cost, data)
	if buttonDef.Kind ~= "Producer" then
		return 0
	end
	local baseGain
	if buttonDef.FixedBaseIncomePerMinute then
		baseGain = buttonDef.FixedBaseIncomePerMinute
	else
		local paybackMinutes = EconomyService.GetPaybackMinutes(buttonDef)
		baseGain = cost / math.max(paybackMinutes, 0.001)
	end
	return baseGain * EconomyService.GetProducerTierMultiplier(data, buttonDef)
end

function EconomyService.GetUpgraderMultiplier(buttonDef)
	local tier = buttonDef.UpgraderTier or 0
	return buttonDef.UpgraderMultiplier or (1.10 + tier * 0.05)
end

function EconomyService.CalculateManualClickValue(playerOrData, buttonDef)
	local data = ensureData(playerOrData)
	if not data then
		return 0
	end
	local baseValue = buttonDef.ManualCashPerClick or economyConfig.ManualMineBaseCashPerClick
	local value = baseValue
		* EconomyService.GetCashMultiplier(data)
		* EconomyService.GetEffectiveGlobalUpgraderMultiplier(data)
	return math.max(1, math.floor(value + 0.5))
end

function EconomyService.ApplyButtonPurchase(player, buttonDef, cost)
	local data = ensureData(player)
	if not data then
		return
	end
	if buttonDef.Kind == "Producer" then
		local baseIncomeGain = EconomyService.CalculateBaseIncomeGain(buttonDef, cost, data)
		data.BaseIncomePerMinute = (data.BaseIncomePerMinute or 0) + baseIncomeGain
	elseif buttonDef.Kind == "Upgrader" then
		data.GlobalUpgraderMultiplier = (data.GlobalUpgraderMultiplier or 1)
			* EconomyService.GetUpgraderMultiplier(buttonDef)
	elseif buttonDef.Kind == "ZoneUnlock" then
		local zoneId = buttonDef.ZoneId or buttonDef.Id
		data.UnlockedZones[zoneId] = true
	end
	EconomyService.GetCurrentIncomePerMinute(data)
	currencyService.SyncPlayerValues(player, data)
	return data
end

function EconomyService.RecalculateFromPurchasedButtons(data)
	data = ensureData(data)
	if not data then
		return 0
	end
	local purchased = data.PurchasedButtons or {}
	data.BaseIncomePerMinute = economyConfig.StartingBaseIncomePerMinute
	data.GlobalUpgraderMultiplier = economyConfig.StartingGlobalUpgraderMultiplier
	data.UnlockedZones = {}
	data.ButtonPurchaseOrder = {}
	if not buttonCatalog then
		return EconomyService.GetCurrentIncomePerMinute(data)
	end
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if purchased[buttonDef.Id] then
			table.insert(data.ButtonPurchaseOrder, buttonDef.Id)
			if buttonDef.Kind == "Producer" then
				local cost = EconomyService.CalculateButtonCost(data, buttonDef)
				data.BaseIncomePerMinute += EconomyService.CalculateBaseIncomeGain(
					buttonDef,
					cost,
					data
				)
			elseif buttonDef.Kind == "Upgrader" then
				data.GlobalUpgraderMultiplier *= EconomyService.GetUpgraderMultiplier(buttonDef)
			elseif buttonDef.Kind == "ZoneUnlock" then
				data.UnlockedZones[buttonDef.ZoneId or buttonDef.Id] = true
			end
		end
	end
	return EconomyService.GetCurrentIncomePerMinute(data)
end

function EconomyService.EstimateAverageIncomePerMinute(data)
	data = ensureData(data)
	if not data then
		return economyConfig.MinimumPricingIncomePerMinute
	end
	if not buttonCatalog then
		return math.max(
			EconomyService.GetCurrentIncomePerMinute(data),
			economyConfig.MinimumPricingIncomePerMinute
		)
	end
	local sim = playerDataService.NormalizeData({
		Cash = 0,
		Rebirths = data.Rebirths or 0,
		RebirthPoints = data.RebirthPoints or 0,
		BaseIncomePerMinute = 0,
		IncomePerMinute = 0,
		GlobalUpgraderMultiplier = 1,
		PurchasedButtons = {},
		ButtonPurchaseOrder = {},
		UnlockedZones = {},
		PermanentUpgrades = data.PermanentUpgrades or {},
		ProducerTiers = data.ProducerTiers or {},
		RngPoints = data.RngPoints or 0,
		RngLayerUnlocked = data.RngLayerUnlocked == true,
	})
	local totalIncome = 0
	local sampleCount = 0
	local function sampleIncome()
		sampleCount += 1
		totalIncome += EconomyService.GetCurrentIncomePerMinute(sim)
	end
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if
			buttonDef.ButtonIndex
			and buttonDef.ButtonIndex > economyConfig.RebirthCostButtonLimit
		then
			continue
		end
		if buttonDef.Kind == "Producer" then
			local cost = EconomyService.CalculateButtonCost(sim, buttonDef)
			sim.BaseIncomePerMinute += EconomyService.CalculateBaseIncomeGain(buttonDef, cost, sim)
			sampleIncome()
		elseif buttonDef.Kind == "Upgrader" then
			sim.GlobalUpgraderMultiplier *= EconomyService.GetUpgraderMultiplier(buttonDef)
			sampleIncome()
		elseif buttonDef.Kind == "ZoneUnlock" then
			sampleIncome()
		end
	end
	if sampleCount == 0 then
		return economyConfig.MinimumPricingIncomePerMinute
	end
	return math.max(totalIncome / sampleCount, economyConfig.MinimumPricingIncomePerMinute)
end

function EconomyService.CalculateRebirthCost(data)
	data = ensureData(data)
	if not data then
		return economyConfig.MinimumRebirthCost
	end
	local averageIncome = EconomyService.EstimateAverageIncomePerMinute(data)
	local targetMinutes = EconomyService.GetTargetMinutes(data.Rebirths or 0)
	local rawCost = averageIncome * targetMinutes * economyConfig.RebirthCostMultiplier
	local cost = math.max(rawCost, economyConfig.MinimumRebirthCost)
	return roundTo(cost, economyConfig.RebirthCostRoundTo)
end

local function processIncomeTick(player, elapsedSeconds)
	local data = playerDataService.GetSessionData(player)
	if not data then
		return
	end

	local incomePerMinute = EconomyService.GetCurrentIncomePerMinute(data)
	local incomeGain = incomePerMinute * (elapsedSeconds / 60)
	if incomeGain > 0 then
		currencyService.AddCash(player, incomeGain, "IncomeTick")
		if incomeTickEarnedRemote then
			incomeTickEarnedRemote:FireClient(player, incomeGain, elapsedSeconds, incomePerMinute)
		end
	end
end

function EconomyService.StopIncomeLoop(player)
	if player then
		incomePlayersByUserId[player.UserId] = nil
	end
end

function EconomyService.StartIncomeLoop(player)
	local now = os.clock()
	incomePlayersByUserId[player.UserId] = {
		Player = player,
		LastTickAt = now,
		NextTickAt = now + economyConfig.IncomeTickSeconds,
	}

	if incomeSchedulerRunning then
		return
	end

	incomeSchedulerRunning = true
	task.spawn(function()
		while next(incomePlayersByUserId) do
			local now = os.clock()
			local nextWakeAt = now + economyConfig.IncomeTickSeconds

			for userId, state in pairs(incomePlayersByUserId) do
				if not state.Player.Parent then
					incomePlayersByUserId[userId] = nil
					continue
				end

				if now >= state.NextTickAt then
					local elapsedSeconds = math.max(now - state.LastTickAt, 0)
					state.LastTickAt = now
					state.NextTickAt = now + economyConfig.IncomeTickSeconds
					processIncomeTick(state.Player, elapsedSeconds)
				end

				nextWakeAt = math.min(nextWakeAt, state.NextTickAt)
			end

			task.wait(math.max(nextWakeAt - os.clock(), 0.05))
		end

		incomeSchedulerRunning = false
	end)
end

function EconomyService.FormatCash(amount)
	amount = math.floor((amount or 0) + 0.5)
	return "$" .. tostring(amount)
end

return EconomyService
