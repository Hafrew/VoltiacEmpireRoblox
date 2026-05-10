local OreworksConfig = {}

OreworksConfig.MaxTier = 8

OreworksConfig.Buttons = {
	Reactor = "PowerYardGate",
	Foundation = "OreworksFoundation",
	Conveyor = "OreConveyor",
	Collector = "OreCollector",
	Dropper = "VoltageOreDropper",
	ArcAmplifier = "ArcAmplifier",
}

OreworksConfig.Voltage = {
	BaseCapacity = 100,
	ReactorGenerateAmount = 25,
	ReactorCooldownSeconds = 2.5,
}

OreworksConfig.OreLimits = {
	MaxOresPerPlayer = 28,
	MaxOresServerWide = 120,
	OreLifetimeSeconds = 45,
	OutOfBoundsY = -40,
}

OreworksConfig.Dropper = {
	VoltageCostPerRoll = 5,
	DropIntervalSeconds = 4,
	StartDelaySeconds = 1,
	TierSourceButtonId = "VoltageOreDropper",
	UseProducerTier = true,
	RequiredButtons = {
		"OreworksFoundation",
		"OreConveyor",
		"OreCollector",
		"VoltageOreDropper",
	},
}

OreworksConfig.Path = {
	SpawnOffset = Vector3.new(-48, 5, -50),
	ArcOffset = Vector3.new(-36, 4, -50),
	CollectorOffset = Vector3.new(-24, 3, -50),
	TravelSeconds = 8,
	MovementStepSeconds = 0.1,
	ArcUpgradeProgress = 0.55,
}

OreworksConfig.ArcAmplifier = {
	ChargePerInteraction = 12,
	MaxCharge = 100,
	DecayDelaySeconds = 1.5,
	DecayPerSecond = 18,
	MultiplierPerCharge = 0.012,
	MinimumMultiplier = 1,
	MaximumMultiplier = 2.5,
	InteractionCooldownSeconds = 0.12,
	AllowRepeatUpgrade = false,
}

OreworksConfig.OvervoltSurge = {
	DurationSeconds = 60,
	MaxRefreshSeconds = 75,
	DropperSpeedMultiplier = 1.5,
}

OreworksConfig.Rewards = {
	ApplyCashMultiplier = true,
	ApplyGlobalUpgraderMultiplier = false,
}

OreworksConfig.OreVisuals = {
	Size = Vector3.new(1.6, 1.2, 1.6),
	NothingColor = Color3.fromRGB(90, 96, 104),
	CashOreColor = Color3.fromRGB(82, 255, 186),
	CurrencyOreColor = Color3.fromRGB(190, 120, 255),
	SuperOreColor = Color3.fromRGB(255, 225, 88),
}

OreworksConfig.OutcomeRewards = {
	CashOre = {
		DisplayName = "Cash Ore",
		Cash = 75,
		CashPerTier = 15,
		RngPoints = 0,
		Color = OreworksConfig.OreVisuals.CashOreColor,
	},
	CurrencyOre = {
		DisplayName = "Currency Ore",
		Cash = 20,
		CashPerTier = 5,
		RngPoints = 2,
		RngPointsPerTier = 0,
		RebirthPointShardChance = 0,
		Color = OreworksConfig.OreVisuals.CurrencyOreColor,
	},
	SuperOre = {
		DisplayName = "Super Ore",
		Cash = 260,
		CashPerTier = 45,
		RngPoints = 5,
		RngPointsPerTier = 0,
		TriggerSurge = true,
		Color = OreworksConfig.OreVisuals.SuperOreColor,
	},
}

OreworksConfig.RollTables = {
	[1] = {
		{ Outcome = "Nothing", Weight = 50 },
		{ Outcome = "CashOre", Weight = 50 },
	},
	[2] = {
		{ Outcome = "Nothing", Weight = 40 },
		{ Outcome = "CashOre", Weight = 60 },
	},
	[3] = {
		{ Outcome = "Nothing", Weight = 30 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 10 },
	},
	[4] = {
		{ Outcome = "Nothing", Weight = 25 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 15 },
	},
	[5] = {
		{ Outcome = "Nothing", Weight = 20 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 20 },
	},
	[6] = {
		{ Outcome = "Nothing", Weight = 15 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 25 },
	},
	[7] = {
		{ Outcome = "Nothing", Weight = 10 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 25 },
		{ Outcome = "SuperOre", Weight = 5 },
	},
	[8] = {
		{ Outcome = "Nothing", Weight = 5 },
		{ Outcome = "CashOre", Weight = 60 },
		{ Outcome = "CurrencyOre", Weight = 30 },
		{ Outcome = "SuperOre", Weight = 5 },
	},
}

OreworksConfig.FutureUpgradeStubs = {
	"Auto Reactor",
	"Voltage Capacity",
	"Voltage Efficiency",
	"Auto Arc Amplifier",
	"Keep Ore Line",
	"Super Ore Extension",
	"Currency Ore Luck",
}

local function round(value)
	return math.floor((value or 0) + 0.5)
end

function OreworksConfig.GetEffectiveTier(tier)
	tier = math.floor(tonumber(tier) or 1)
	return math.clamp(math.max(tier, 1), 1, OreworksConfig.MaxTier)
end

function OreworksConfig.GetRollTable(tier)
	return OreworksConfig.RollTables[OreworksConfig.GetEffectiveTier(tier)]
end

function OreworksConfig.RollOutcome(tier, randomSource)
	local tableForTier = OreworksConfig.GetRollTable(tier)
	local totalWeight = 0
	for _, entry in ipairs(tableForTier) do
		totalWeight += entry.Weight
	end

	local roll
	if type(randomSource) == "number" then
		roll = math.clamp(randomSource, 0, totalWeight)
	elseif typeof(randomSource) == "Random" then
		roll = randomSource:NextNumber(0, totalWeight)
	else
		roll = Random.new():NextNumber(0, totalWeight)
	end

	local runningWeight = 0
	for _, entry in ipairs(tableForTier) do
		runningWeight += entry.Weight
		if roll <= runningWeight then
			return entry.Outcome
		end
	end

	return tableForTier[#tableForTier].Outcome
end

function OreworksConfig.GetOutcomeRewards(outcomeId, tier)
	local reward = OreworksConfig.OutcomeRewards[outcomeId]
	if not reward then
		return nil
	end

	tier = OreworksConfig.GetEffectiveTier(tier)
	return {
		DisplayName = reward.DisplayName or outcomeId,
		Cash = round((reward.Cash or 0) + (reward.CashPerTier or 0) * (tier - 1)),
		RngPoints = round((reward.RngPoints or 0) + (reward.RngPointsPerTier or 0) * (tier - 1)),
		RebirthPointShardChance = reward.RebirthPointShardChance or 0,
		TriggerSurge = reward.TriggerSurge == true,
		Color = reward.Color or Color3.fromRGB(255, 255, 255),
	}
end

function OreworksConfig.GetArcMultiplier(charge)
	local settings = OreworksConfig.ArcAmplifier
	charge = math.clamp(tonumber(charge) or 0, 0, settings.MaxCharge)
	return math.clamp(
		settings.MinimumMultiplier + charge * settings.MultiplierPerCharge,
		settings.MinimumMultiplier,
		settings.MaximumMultiplier
	)
end

return OreworksConfig
