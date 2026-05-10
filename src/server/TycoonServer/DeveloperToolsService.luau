local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DeveloperToolsService = {}

local economyConfig = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local buttonService = nil
local tycoonService = nil
local playerSpawnService = nil
local upgradeService = nil
local rebirthService = nil
local rngService = nil
local requestRemote = nil
local resultRemote = nil

local CURRENCY_LABELS = {
	Cash = "Cash",
	Rebirths = "Rebirths",
	RebirthPoints = "Rebirth Points",
	RngPoints = "RNG Points",
	Voltage = "Voltage",
}

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function isDeveloper(player)
	if not isPlayerInstance(player) or economyConfig.DeveloperToolsEnabled == false then
		return false
	end

	for _, userId in ipairs(economyConfig.DeveloperUserIds or {}) do
		if player.UserId == userId then
			return true
		end
	end

	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
end

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

local function sendResult(player, success, message)
	if resultRemote and isPlayerInstance(player) then
		resultRemote:FireClient(player, {
			Success = success,
			Message = message,
		})
	end
end

local function syncPlayer(player, data, rebuildTycoon)
	economyService.GetCurrentIncomePerMinute(data)
	currencyService.SyncPlayerValues(player, data)

	if upgradeService then
		upgradeService.SetupPlayer(player)
	end
	if rebirthService then
		rebirthService.UpdatePlayerAttributes(player)
	end
	if rngService then
		rngService.SetupPlayer(player)
	end

	local tycoon = tycoonService.GetActiveTycoon(player)
	if tycoon then
		if rebuildTycoon then
			buttonService.BuildTycoonForPlayer(player, tycoon, data)
		end
		tycoonService.UpdateTycoonStats(player, data)
	end
end

local function resetData(player)
	if not getData(player) then
		return false, "Load a save slot first"
	end

	local data = playerDataService.GetDefaultData()
	data.PurchasedButtons = {
		ManualMine = true,
	}
	data.ButtonPurchaseOrder = {
		"ManualMine",
	}
	playerDataService.SetSessionData(player, data)
	syncPlayer(player, data, true)
	if playerSpawnService then
		playerSpawnService.TeleportToTycoon(player)
	end
	task.spawn(function()
		playerDataService.SavePlayerAsync(player)
	end)
	return true, "Reset current save slot"
end

local function addCurrency(player, payload)
	local data = getData(player)
	if not data then
		return false, "Load a save slot first"
	end
	if type(payload) ~= "table" then
		return false, "Missing developer action payload"
	end

	local currency = payload.Currency
	if not CURRENCY_LABELS[currency] then
		return false, "Unknown currency"
	end

	local amount = tonumber(payload.Amount)
	if not amount or amount ~= amount or amount == math.huge or amount == -math.huge then
		return false, "Invalid amount"
	end

	amount = math.floor(amount)
	if amount <= 0 then
		return false, "Amount must be positive"
	end
	amount = math.clamp(amount, 1, economyConfig.DeveloperMaxCurrencyGrant or 1000000)

	if currency == "Cash" then
		currencyService.AddCash(player, amount, "DeveloperTools")
		data = getData(player)
	elseif currency == "Rebirths" then
		data.Rebirths = math.max((data.Rebirths or 0) + amount, 0)
	elseif currency == "RebirthPoints" then
		data.RebirthPoints = math.max((data.RebirthPoints or 0) + amount, 0)
	elseif currency == "RngPoints" then
		data.RngPoints = math.max((data.RngPoints or 0) + amount, 0)
	elseif currency == "Voltage" then
		currencyService.AddVoltage(player, amount, "DeveloperTools")
		data = getData(player)
	end

	syncPlayer(player, data, false)
	task.spawn(function()
		playerDataService.SavePlayerAsync(player)
	end)

	return true, ("Added %d %s"):format(amount, CURRENCY_LABELS[currency])
end

function DeveloperToolsService.Init(
	config,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService,
	injectedButtonService,
	injectedTycoonService,
	injectedPlayerSpawnService,
	injectedUpgradeService,
	injectedRebirthService,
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
	rebirthService = injectedRebirthService
	rngService = injectedRngService

	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	requestRemote = remotes:WaitForChild("RequestDeveloperAction")
	resultRemote = remotes:WaitForChild("DeveloperActionResult")

	requestRemote.OnServerEvent:Connect(function(player, action, payload)
		if not isDeveloper(player) then
			sendResult(player, false, "Developer tools are not available")
			warn(("[DeveloperToolsService] Unauthorized request from %s"):format(player.Name))
			return
		end

		local success, message
		if action == "AddCurrency" then
			success, message = addCurrency(player, payload)
		elseif action == "ResetData" then
			success, message = resetData(player)
		else
			success, message = false, "Unknown developer action"
		end

		sendResult(player, success, message)
	end)
end

return DeveloperToolsService
