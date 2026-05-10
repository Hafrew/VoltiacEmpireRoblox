local EconomyConfig = {}

EconomyConfig.CurrencyName = "Cash"
EconomyConfig.StartingCash = 0
EconomyConfig.StartingBaseIncomePerMinute = 0
EconomyConfig.StartingGlobalUpgraderMultiplier = 1

EconomyConfig.IncomeTickSeconds = 1
EconomyConfig.MinimumPricingIncomePerMinute = 50
EconomyConfig.MinimumButtonCost = 25
EconomyConfig.CostRoundTo = 5

EconomyConfig.PaybackMinutes = {
	Minimum = 1.0,
	Maximum = 5.0,
}

EconomyConfig.RebirthMultiplierValue = 0.10
EconomyConfig.BetterRebirthMultiplierPerLevel = 0.02
EconomyConfig.ButtonCostReductionPerLevel = 0.05
EconomyConfig.MaximumButtonCostReduction = 0.80
EconomyConfig.ProductionSpeedPerLevel = 0.05

EconomyConfig.TargetRebirthMinutes = {
	Start = 60,
	ReductionPerRebirth = 3,
	Minimum = 30,
	Maximum = 60,
}

EconomyConfig.RebirthCostMultiplier = 0.85
EconomyConfig.MinimumRebirthCost = 5000
EconomyConfig.RebirthCostRoundTo = 100
EconomyConfig.RebirthCostButtonLimit = 8
EconomyConfig.RebirthPointInterval = 5
EconomyConfig.RebirthPointBonusDefault = 1
EconomyConfig.RebirthPointBonusMultipliers = { 1, 1.25, 1.5, 2 }

EconomyConfig.StartingCashByLevel = { 0, 100, 250, 500 }
EconomyConfig.KeepButtonCountByLevel = { 0, 1, 3 }
EconomyConfig.RebirthPreservedButtonIndexLimit = 5
EconomyConfig.AutoMineClicksPerSecondByLevel = { 0, 1, 3 }
EconomyConfig.AutoBuyBasicButtonIds =
	{ "ManualMine", "BasicDropper", "ScrapDropper", "CopperConductor", "ScrapRefiner" }
EconomyConfig.AutoBuyIntervalSeconds = 2
EconomyConfig.AutomationTickSeconds = 0.1

EconomyConfig.ManualMineBaseCashPerClick = 10
EconomyConfig.ManualMineMaxClicksPerSecond = 8

EconomyConfig.ButtonTouchCooldownSeconds = 0.75
EconomyConfig.PurchasePromptHoldDuration = 0

EconomyConfig.DeveloperToolsEnabled = true
EconomyConfig.DeveloperUserIds = {}
EconomyConfig.DeveloperMaxCurrencyGrant = 1000000

EconomyConfig.Debug = true

return EconomyConfig
