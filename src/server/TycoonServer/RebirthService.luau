local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RebirthService = {}

local economyConfig = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local buttonService = nil
local tycoonService = nil
local playerSpawnService = nil
local upgradeService = nil
local rngService = nil
local oreworksService = nil
local requestRebirthRemote = nil
local rebirthCompletedRemote = nil
local rebirthFailedRemote = nil

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

function RebirthService.Init(
	config,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService,
	injectedButtonService,
	injectedTycoonService,
	injectedPlayerSpawnService,
	injectedUpgradeService,
	injectedRngService
)
	economyConfig = config
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	economyService = injectedEconomyService
	buttonService = injectedButtonService
	tycoonService = injectedTycoonService
	playerSpawnService = injectedPlayerSpawnService
	upgradeService = injectedUpgradeService
	rngService = injectedRngService
	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	requestRebirthRemote = remotes:WaitForChild("RequestRebirth")
	rebirthCompletedRemote = remotes:WaitForChild("RebirthCompleted")
	rebirthFailedRemote = remotes:WaitForChild("RebirthFailed")
	requestRebirthRemote.OnServerEvent:Connect(function(player)
		RebirthService.TryRebirth(player)
	end)
end

function RebirthService.GetRebirthPointsEarned(data)
	data = playerDataService.NormalizeData(data)
	local basePoints = 1 + math.floor((data.Rebirths or 0) / economyConfig.RebirthPointInterval)
	return math.max(1, math.floor(basePoints * economyService.GetRebirthPointBonusMultiplier(data)))
end

function RebirthService.GetRebirthCost(playerOrData)
	if type(playerOrData) == "table" and playerOrData.Cash ~= nil then
		return economyService.CalculateRebirthCost(playerOrData)
	end
	local data = getData(playerOrData)
	if not data then
		return 0
	end
	return economyService.CalculateRebirthCost(data)
end

function RebirthService.UpdatePlayerAttributes(player)
	local data = getData(player)
	if not data then
		return 0
	end
	local rebirthCost = RebirthService.GetRebirthCost(data)
	local targetMinutes = economyService.GetTargetMinutes(data.Rebirths or 0)
	local cashMultiplier = economyService.GetCashMultiplier(data)
	if isPlayerInstance(player) then
		player:SetAttribute("RebirthCost", rebirthCost)
		player:SetAttribute("TargetRebirthMinutes", targetMinutes)
		player:SetAttribute("CashMultiplier", cashMultiplier)
		player:SetAttribute("RebirthPointsEarned", RebirthService.GetRebirthPointsEarned(data))
		player:SetAttribute(
			"RebirthMultiplierValue",
			economyService.GetRebirthMultiplierValue(data)
		)
		player:SetAttribute(
			"RebirthPointBonus",
			economyService.GetRebirthPointBonusMultiplier(data)
		)
	end
	local tycoon = tycoonService.GetActiveTycoon(player)
	if tycoon then
		tycoon:SetAttribute("RebirthCost", rebirthCost)
		tycoon:SetAttribute("TargetRebirthMinutes", targetMinutes)
		tycoon:SetAttribute("CashMultiplier", cashMultiplier)
	end
	return rebirthCost
end

function RebirthService.SetOreworksService(injectedOreworksService)
	oreworksService = injectedOreworksService
end

function RebirthService.SetupPlayer(player)
	local data = getData(player)
	if not data then
		return
	end
	return RebirthService.UpdatePlayerAttributes(player)
end

function RebirthService.CanRebirth(player)
	local data = getData(player)
	if not data then
		return false, 0
	end
	local cost = RebirthService.GetRebirthCost(data)
	return (data.Cash or 0) >= cost, cost
end

function RebirthService.TryRebirth(player)
	local data = getData(player)
	if not data then
		return false, "NoData", 0
	end
	local canRebirth, cost = RebirthService.CanRebirth(player)
	if not canRebirth then
		if isPlayerInstance(player) and rebirthFailedRemote then
			rebirthFailedRemote:FireClient(player, cost, data.Cash or 0)
		end
		return false, "NotEnoughCash", cost
	end
	local previousRun = {
		PurchasedButtons = table.clone(data.PurchasedButtons or {}),
		ButtonPurchaseOrder = table.clone(data.ButtonPurchaseOrder or {}),
		UnlockedZones = table.clone(data.UnlockedZones or {}),
	}
	if oreworksService then
		oreworksService.ClearActiveOres(player)
	end
	local pointsEarned = RebirthService.GetRebirthPointsEarned(data)
	local nextRebirths = (data.Rebirths or 0) + 1
	local nextRebirthPoints = (data.RebirthPoints or 0) + pointsEarned
	local permanentUpgrades = data.PermanentUpgrades
	table.insert(data.RebirthHistory, {
		Rebirth = nextRebirths,
		Cost = cost,
		PointsEarned = pointsEarned,
		At = os.time(),
	})
	data.Rebirths = nextRebirths
	data.RebirthPoints = nextRebirthPoints
	data.PermanentUpgrades = permanentUpgrades or {}
	if upgradeService then
		upgradeService.ApplyRebirthReset(player, data, previousRun)
	else
		data.Cash = economyConfig.StartingCash
		data.Voltage = 0
		data.BaseIncomePerMinute = economyConfig.StartingBaseIncomePerMinute
		data.IncomePerMinute = 0
		data.GlobalUpgraderMultiplier = economyConfig.StartingGlobalUpgraderMultiplier
		data.MachineInventory = {}
		data.ActiveMachineBuffs = {}
		data.PurchasedButtons = {
			ManualMine = true,
		}
		data.ButtonPurchaseOrder = {
			"ManualMine",
		}
		data.UnlockedZones = {}
		economyService.GetCurrentIncomePerMinute(data)
	end
	currencyService.SyncPlayerValues(player, data)
	local tycoon = tycoonService.GetActiveTycoon(player)
	if tycoon then
		buttonService.BuildTycoonForPlayer(player, tycoon, data)
		tycoonService.UpdateTycoonStats(player, data)
	end
	if upgradeService then
		upgradeService.SetupPlayer(player)
	end
	RebirthService.UpdatePlayerAttributes(player)
	if rngService then
		rngService.SetupPlayer(player)
	end
	if playerSpawnService then
		playerSpawnService.TeleportToTycoon(player)
	end
	if isPlayerInstance(player) and rebirthCompletedRemote then
		rebirthCompletedRemote:FireClient(player, nextRebirths, pointsEarned)
	end
	print(
		("[RebirthService] %s rebirthed for %s and earned %d RP"):format(
			player.Name,
			economyService.FormatCash(cost),
			pointsEarned
		)
	)
	return true, "Rebirthed", cost, pointsEarned
end

return RebirthService
