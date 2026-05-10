local UpgradeCatalog = {}

UpgradeCatalog.Categories = {
	{ Id = "Automation", DisplayName = "Automation", SortOrder = 1 },
	{ Id = "Preservation", DisplayName = "Preservation", SortOrder = 2 },
	{ Id = "Economy", DisplayName = "Economy", SortOrder = 3 },
	{ Id = "Speed", DisplayName = "Speed", SortOrder = 4 },
}

UpgradeCatalog.Upgrades = {
	{
		Id = "AutoMine",
		Category = "Automation",
		DisplayName = "Auto Mine",
		Description = "Auto-clicks Manual Mine after it is built.",
		MaxLevel = 2,
		Costs = { 1, 3 },
		LevelText = { "Off", "1/s", "3/s" },
		SortOrder = 1,
	},
	{
		Id = "AutoBuyBasic",
		Category = "Automation",
		DisplayName = "Auto Buy Basic",
		Description = "Buys affordable early grid buttons.",
		MaxLevel = 1,
		Costs = { 4 },
		LevelText = { "Off", "On" },
		SortOrder = 2,
	},
	{
		Id = "KeepButtons",
		Category = "Preservation",
		DisplayName = "Keep Buttons",
		Description = "Keeps your earliest purchased buttons after rebirth.",
		MaxLevel = 2,
		Costs = { 2, 5 },
		LevelText = { "0", "1", "3" },
		SortOrder = 1,
	},
	{
		Id = "KeepStarterDropper",
		Category = "Preservation",
		DisplayName = "Keep Starter Dropper",
		Description = "Keeps Basic Dropper if you owned it.",
		MaxLevel = 1,
		Costs = { 3 },
		LevelText = { "Off", "On" },
		SortOrder = 2,
	},
	{
		Id = "KeepFirstUpgrader",
		Category = "Preservation",
		DisplayName = "Keep First Upgrader",
		Description = "Keeps Scrap Refiner if you owned it.",
		MaxLevel = 1,
		Costs = { 5 },
		LevelText = { "Off", "On" },
		SortOrder = 3,
	},
	{
		Id = "KeepZoneUnlocks",
		Category = "Preservation",
		DisplayName = "Keep Zone Unlocks",
		Description = "Keeps purchased zone unlocks.",
		MaxLevel = 1,
		Costs = { 4 },
		LevelText = { "Off", "On" },
		SortOrder = 4,
	},
	{
		Id = "ButtonCostReduction",
		Category = "Economy",
		DisplayName = "Cheaper Buttons",
		Description = "Reduces button prices by 5% per level.",
		MaxLevel = 4,
		Costs = { 1, 2, 3, 4 },
		LevelText = { "0%", "5%", "10%", "15%", "20%" },
		SortOrder = 1,
	},
	{
		Id = "BetterRebirthMultiplier",
		Category = "Economy",
		DisplayName = "Better Multiplier",
		Description = "Adds +0.02 to the rebirth multiplier value per level.",
		MaxLevel = 3,
		Costs = { 2, 4, 6 },
		LevelText = { "+0.00", "+0.02", "+0.04", "+0.06" },
		SortOrder = 2,
	},
	{
		Id = "RebirthPointBonus",
		Category = "Economy",
		DisplayName = "More Rebirth Points",
		Description = "Multiplies rebirth points earned.",
		MaxLevel = 3,
		Costs = { 3, 5, 8 },
		LevelText = { "1.00x", "1.25x", "1.50x", "2.00x" },
		SortOrder = 3,
	},
	{
		Id = "StartingCash",
		Category = "Speed",
		DisplayName = "Startup Cash",
		Description = "Starts each rebirth with cash.",
		MaxLevel = 3,
		Costs = { 1, 2, 3 },
		LevelText = { "$0", "$100", "$250", "$500" },
		SortOrder = 1,
	},
	{
		Id = "FasterDroppers",
		Category = "Speed",
		DisplayName = "Faster Droppers",
		Description = "Increases passive production by 5% per level.",
		MaxLevel = 3,
		Costs = { 2, 3, 5 },
		LevelText = { "0%", "5%", "10%", "15%" },
		SortOrder = 2,
	},
}

local upgradesById = {}
local upgradesByCategory = {}

for _, category in ipairs(UpgradeCatalog.Categories) do
	upgradesByCategory[category.Id] = {}
end

for _, upgrade in ipairs(UpgradeCatalog.Upgrades) do
	upgradesById[upgrade.Id] = upgrade
	if not upgradesByCategory[upgrade.Category] then
		upgradesByCategory[upgrade.Category] = {}
	end
	table.insert(upgradesByCategory[upgrade.Category], upgrade)
end

for _, upgrades in pairs(upgradesByCategory) do
	table.sort(upgrades, function(a, b)
		return (a.SortOrder or 0) < (b.SortOrder or 0)
	end)
end

function UpgradeCatalog.GetUpgrade(upgradeId)
	return upgradesById[upgradeId]
end

function UpgradeCatalog.GetUpgrades()
	return UpgradeCatalog.Upgrades
end

function UpgradeCatalog.GetCategories()
	return UpgradeCatalog.Categories
end

function UpgradeCatalog.GetByCategory(categoryId)
	return upgradesByCategory[categoryId] or {}
end

function UpgradeCatalog.GetNextCost(upgradeId, currentLevel)
	local upgrade = UpgradeCatalog.GetUpgrade(upgradeId)
	if not upgrade then
		return nil
	end
	currentLevel = currentLevel or 0
	if currentLevel >= upgrade.MaxLevel then
		return nil
	end
	return upgrade.Costs[currentLevel + 1]
end

function UpgradeCatalog.GetLevelText(upgradeId, level)
	local upgrade = UpgradeCatalog.GetUpgrade(upgradeId)
	if not upgrade then
		return ""
	end
	level = math.clamp(level or 0, 0, upgrade.MaxLevel)
	return upgrade.LevelText[level + 1] or tostring(level)
end

return UpgradeCatalog
