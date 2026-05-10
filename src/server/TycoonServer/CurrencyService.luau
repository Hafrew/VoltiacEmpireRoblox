local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CurrencyService = {}

local economyConfig = nil
local oreworksConfig = nil
local playerDataService = nil
local cashChangedRemote = nil

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getData(player)
	return playerDataService.GetSessionData(player)
end

local function roundCash(value)
	return math.floor((value or 0) + 0.5)
end

local function getDefaultVoltageCapacity()
	if oreworksConfig and oreworksConfig.Voltage then
		return oreworksConfig.Voltage.BaseCapacity or 0
	end
	return 0
end

local function normalizeVoltageData(data)
	if not data then
		return nil
	end
	local capacity = tonumber(data.VoltageCapacity)
	if not capacity or capacity <= 0 then
		capacity = getDefaultVoltageCapacity()
	end
	data.VoltageCapacity = math.max(math.floor((capacity or 0) + 0.5), 0)
	data.Voltage =
		math.clamp(math.floor((tonumber(data.Voltage) or 0) + 0.5), 0, data.VoltageCapacity)
	return data
end

local function getOrCreate(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

local function setValue(parent, name, value)
	local valueObject = parent and parent:FindFirstChild(name)
	if valueObject then
		valueObject.Value = value
	end
end

function CurrencyService.Init(config, injectedPlayerDataService, injectedOreworksConfig)
	economyConfig = config
	playerDataService = injectedPlayerDataService
	oreworksConfig = injectedOreworksConfig
	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	cashChangedRemote = remotes:FindFirstChild("CashChanged")
end

function CurrencyService.NormalizeVoltageData(data)
	return normalizeVoltageData(data)
end

function CurrencyService.SetupPlayer(player, data)
	data = data or getData(player)
	if not data then
		return
	end
	data = playerDataService.NormalizeData(data)
	normalizeVoltageData(data)
	if data.Cash == nil then
		data.Cash = economyConfig.StartingCash
	end
	if isPlayerInstance(player) then
		local leaderstats = getOrCreate(player, "Folder", "leaderstats")
		getOrCreate(leaderstats, "IntValue", economyConfig.CurrencyName)
		getOrCreate(leaderstats, "IntValue", "Rebirths")
		getOrCreate(leaderstats, "IntValue", "RebirthPoints")
		getOrCreate(leaderstats, "IntValue", "RngPoints")
		local stats = getOrCreate(player, "Folder", "VoltiacStats")
		getOrCreate(stats, "NumberValue", "Voltage")
		getOrCreate(stats, "NumberValue", "VoltageCapacity")
		getOrCreate(stats, "NumberValue", "IncomePerMinute")
		getOrCreate(stats, "NumberValue", "BaseIncomePerMinute")
		getOrCreate(stats, "NumberValue", "GlobalUpgraderMultiplier")
		getOrCreate(stats, "NumberValue", "ProductionSpeedMultiplier")
		getOrCreate(stats, "IntValue", "FluxBlocks")
	end
	CurrencyService.SyncPlayerValues(player, data)
end

function CurrencyService.SyncPlayerValues(player, data)
	data = data or getData(player)
	if not data then
		return
	end
	normalizeVoltageData(data)
	if isPlayerInstance(player) then
		local leaderstats = player:FindFirstChild("leaderstats")
		if leaderstats then
			setValue(leaderstats, economyConfig.CurrencyName, roundCash(data.Cash))
			setValue(leaderstats, "Rebirths", data.Rebirths or 0)
			setValue(leaderstats, "RebirthPoints", data.RebirthPoints or 0)
			setValue(leaderstats, "RngPoints", data.RngPoints or 0)
		end
		local stats = player:FindFirstChild("VoltiacStats")
		if stats then
			setValue(stats, "Voltage", data.Voltage or 0)
			setValue(stats, "VoltageCapacity", data.VoltageCapacity or 0)
			setValue(stats, "IncomePerMinute", data.IncomePerMinute or 0)
			setValue(stats, "BaseIncomePerMinute", data.BaseIncomePerMinute or 0)
			setValue(
				stats,
				"GlobalUpgraderMultiplier",
				data.EffectiveGlobalUpgraderMultiplier or data.GlobalUpgraderMultiplier or 1
			)
			setValue(
				stats,
				"ProductionSpeedMultiplier",
				data.EffectiveProductionSpeedMultiplier or 1
			)
			setValue(
				stats,
				"FluxBlocks",
				data.MachineInventory and data.MachineInventory.FluxBlock or 0
			)
		end
		player:SetAttribute("Cash", data.Cash or 0)
		player:SetAttribute("Rebirths", data.Rebirths or 0)
		player:SetAttribute("RebirthPoints", data.RebirthPoints or 0)
		player:SetAttribute("RngPoints", data.RngPoints or 0)
		player:SetAttribute("Voltage", data.Voltage or 0)
		player:SetAttribute("VoltageCapacity", data.VoltageCapacity or 0)
		player:SetAttribute("RngLayerUnlocked", data.RngLayerUnlocked == true)
		player:SetAttribute("IncomePerMinute", data.IncomePerMinute or 0)
		player:SetAttribute("BaseIncomePerMinute", data.BaseIncomePerMinute or 0)
		player:SetAttribute(
			"GlobalUpgraderMultiplier",
			data.EffectiveGlobalUpgraderMultiplier or data.GlobalUpgraderMultiplier or 1
		)
		player:SetAttribute(
			"ProductionSpeedMultiplier",
			data.EffectiveProductionSpeedMultiplier or 1
		)
		player:SetAttribute(
			"FluxBlocks",
			data.MachineInventory and data.MachineInventory.FluxBlock or 0
		)
		if cashChangedRemote then
			cashChangedRemote:FireClient(player, data.Cash or 0, data.IncomePerMinute or 0)
		end
	end
end

function CurrencyService.GetCash(player)
	local data = getData(player)
	return data and data.Cash or 0
end

function CurrencyService.GetVoltage(player)
	local data = getData(player)
	normalizeVoltageData(data)
	return data and data.Voltage or 0
end

function CurrencyService.GetVoltageCapacity(player)
	local data = getData(player)
	normalizeVoltageData(data)
	return data and data.VoltageCapacity or getDefaultVoltageCapacity()
end

function CurrencyService.CanAfford(player, amount)
	return CurrencyService.GetCash(player) >= amount
end

function CurrencyService.AddCash(player, amount, _reason)
	assert(type(amount) == "number", "AddCash requires numeric amount")
	if amount <= 0 then
		return CurrencyService.GetCash(player)
	end
	local data = getData(player)
	if not data then
		return 0
	end
	data.Cash = math.floor((data.Cash or 0) + amount + 0.5)
	CurrencyService.SyncPlayerValues(player, data)
	return data.Cash
end

function CurrencyService.SetCash(player, amount, _reason)
	local data = getData(player)
	if not data then
		return 0
	end
	data.Cash = math.max(amount or 0, 0)
	CurrencyService.SyncPlayerValues(player, data)
	return data.Cash
end

function CurrencyService.SpendCash(player, amount, _reason)
	assert(type(amount) == "number", "SpendCash requires numeric amount")
	if amount <= 0 then
		return true, CurrencyService.GetCash(player)
	end
	local data = getData(player)
	if not data then
		return false, 0
	end
	if (data.Cash or 0) < amount then
		return false, data.Cash or 0
	end
	data.Cash -= amount
	CurrencyService.SyncPlayerValues(player, data)
	return true, data.Cash
end

function CurrencyService.AddVoltage(player, amount, _reason)
	assert(type(amount) == "number", "AddVoltage requires numeric amount")
	if amount <= 0 then
		return CurrencyService.GetVoltage(player)
	end
	local data = getData(player)
	if not data then
		return 0
	end
	normalizeVoltageData(data)
	data.Voltage =
		math.clamp(math.floor((data.Voltage or 0) + amount + 0.5), 0, data.VoltageCapacity)
	CurrencyService.SyncPlayerValues(player, data)
	return data.Voltage
end

function CurrencyService.SetVoltage(player, amount, _reason)
	local data = getData(player)
	if not data then
		return 0
	end
	normalizeVoltageData(data)
	data.Voltage = math.clamp(math.floor((amount or 0) + 0.5), 0, data.VoltageCapacity)
	CurrencyService.SyncPlayerValues(player, data)
	return data.Voltage
end

function CurrencyService.SpendVoltage(player, amount, _reason)
	assert(type(amount) == "number", "SpendVoltage requires numeric amount")
	if amount <= 0 then
		return true, CurrencyService.GetVoltage(player)
	end
	local data = getData(player)
	if not data then
		return false, 0
	end
	normalizeVoltageData(data)
	if (data.Voltage or 0) < amount then
		return false, data.Voltage or 0
	end
	data.Voltage -= amount
	CurrencyService.SyncPlayerValues(player, data)
	return true, data.Voltage
end

return CurrencyService
