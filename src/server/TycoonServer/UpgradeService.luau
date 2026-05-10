local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpgradeService = {}

local economyConfig = nil
local upgradeCatalog = nil
local buttonCatalog = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local buttonService = nil
local tycoonService = nil
local rebirthService = nil
local requestUpgradeRemote = nil
local upgradePurchasedRemote = nil
local upgradeFailedRemote = nil
local automationLoopsByUserId = {}

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

local function getLevel(data, upgradeId)
	local level = data.PermanentUpgrades and data.PermanentUpgrades[upgradeId]
	if type(level) ~= "number" then
		return 0
	end
	return level
end

local function syncUpgradeAttributes(player, data)
	if not isPlayerInstance(player) then
		return
	end
	local totalLevels = 0
	for _, upgrade in ipairs(upgradeCatalog.GetUpgrades()) do
		local level = getLevel(data, upgrade.Id)
		totalLevels += level
		player:SetAttribute("Upgrade_" .. upgrade.Id, level)
	end
	player:SetAttribute("UpgradeCount", totalLevels)
end

local function refreshPlayerState(player, data)
	data = data or getData(player)
	if not data then
		return
	end
	economyService.GetCurrentIncomePerMinute(data)
	currencyService.SyncPlayerValues(player, data)
	syncUpgradeAttributes(player, data)
	local tycoon = tycoonService and tycoonService.GetActiveTycoon(player)
	if tycoon then
		buttonService.BuildTycoonForPlayer(player, tycoon, data)
		tycoonService.UpdateTycoonStats(player, data)
	end
	if rebirthService then
		rebirthService.UpdatePlayerAttributes(player)
	end
end

local function keepButton(data, buttonId, options)
	if data.PurchasedButtons[buttonId] then
		return
	end
	local buttonDef = buttonCatalog.GetButton(buttonId)
	if not buttonDef then
		return
	end
	local maxButtonIndex = options and options.MaxButtonIndex
	if maxButtonIndex and (buttonDef.ButtonIndex or math.huge) > maxButtonIndex then
		return
	end
	for _, requiredButtonId in ipairs(buttonDef.Requires or {}) do
		keepButton(data, requiredButtonId, options)
	end
	data.PurchasedButtons[buttonId] = true
	table.insert(data.ButtonPurchaseOrder, buttonId)
end

function UpgradeService.Init(
	config,
	injectedUpgradeCatalog,
	injectedButtonCatalog,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService,
	injectedButtonService,
	injectedTycoonService
)
	economyConfig = config
	upgradeCatalog = injectedUpgradeCatalog
	buttonCatalog = injectedButtonCatalog
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	economyService = injectedEconomyService
	buttonService = injectedButtonService
	tycoonService = injectedTycoonService
	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	requestUpgradeRemote = remotes:WaitForChild("RequestUpgradePurchase")
	upgradePurchasedRemote = remotes:WaitForChild("UpgradePurchased")
	upgradeFailedRemote = remotes:WaitForChild("UpgradePurchaseFailed")
	requestUpgradeRemote.OnServerEvent:Connect(function(player, upgradeId)
		UpgradeService.PurchaseUpgrade(player, upgradeId)
	end)
end

function UpgradeService.SetRebirthService(injectedRebirthService)
	rebirthService = injectedRebirthService
end

function UpgradeService.SetupPlayer(player)
	local data = getData(player)
	if not data then
		return
	end
	syncUpgradeAttributes(player, data)
end

function UpgradeService.GetLevel(playerOrData, upgradeId)
	if type(playerOrData) == "table" and playerOrData.Cash ~= nil then
		return getLevel(playerOrData, upgradeId)
	end
	local data = getData(playerOrData)
	if not data then
		return 0
	end
	return getLevel(data, upgradeId)
end

function UpgradeService.PurchaseUpgrade(player, upgradeId)
	local data = getData(player)
	if not data then
		return false, "NoData"
	end
	local upgrade = upgradeCatalog.GetUpgrade(upgradeId)
	if not upgrade then
		if isPlayerInstance(player) and upgradeFailedRemote then
			upgradeFailedRemote:FireClient(player, upgradeId, "UnknownUpgrade")
		end
		return false, "UnknownUpgrade"
	end
	local currentLevel = getLevel(data, upgradeId)
	if currentLevel >= upgrade.MaxLevel then
		if isPlayerInstance(player) and upgradeFailedRemote then
			upgradeFailedRemote:FireClient(player, upgradeId, "MaxLevel")
		end
		return false, "MaxLevel"
	end
	local cost = upgradeCatalog.GetNextCost(upgradeId, currentLevel)
	if (data.RebirthPoints or 0) < cost then
		if isPlayerInstance(player) and upgradeFailedRemote then
			upgradeFailedRemote:FireClient(
				player,
				upgradeId,
				"NotEnoughRebirthPoints",
				cost,
				data.RebirthPoints or 0
			)
		end
		return false, "NotEnoughRebirthPoints", cost
	end
	data.RebirthPoints -= cost
	data.PermanentUpgrades[upgradeId] = currentLevel + 1
	refreshPlayerState(player, data)
	if isPlayerInstance(player) and upgradePurchasedRemote then
		upgradePurchasedRemote:FireClient(player, upgradeId, currentLevel + 1, cost)
	end
	print(
		("[UpgradeService] %s upgraded %s to level %d for %d RP"):format(
			player.Name,
			upgradeId,
			currentLevel + 1,
			cost
		)
	)
	return true, "Purchased", cost, currentLevel + 1
end

function UpgradeService.ApplyRebirthReset(_player, data, previousRun)
	data = playerDataService.NormalizeData(data)
	previousRun = previousRun or {}
	local previousPurchased = previousRun.PurchasedButtons or {}
	local previousOrder = previousRun.ButtonPurchaseOrder or {}
	local previousZones = previousRun.UnlockedZones or {}
	data.Cash = economyConfig.StartingCash + economyService.GetStartingCashBonus(data)
	data.Voltage = 0
	data.BaseIncomePerMinute = economyConfig.StartingBaseIncomePerMinute
	data.IncomePerMinute = 0
	data.GlobalUpgraderMultiplier = economyConfig.StartingGlobalUpgraderMultiplier
	data.MachineInventory = {}
	data.ActiveMachineBuffs = {}
	data.PurchasedButtons = {}
	data.ButtonPurchaseOrder = {}
	data.UnlockedZones = {}
	local preserveOptions = {
		MaxButtonIndex = economyConfig.RebirthPreservedButtonIndexLimit,
	}
	keepButton(data, "ManualMine", preserveOptions)
	local keepButtonLevel = getLevel(data, "KeepButtons")
	local keepCount = economyConfig.KeepButtonCountByLevel[math.clamp(
		keepButtonLevel + 1,
		1,
		#economyConfig.KeepButtonCountByLevel
	)] or 0
	local kept = 0
	for _, buttonId in ipairs(previousOrder) do
		if kept >= keepCount then
			break
		end
		if previousPurchased[buttonId] then
			keepButton(data, buttonId, preserveOptions)
			if data.PurchasedButtons[buttonId] then
				kept += 1
			end
		end
	end
	if getLevel(data, "KeepStarterDropper") > 0 and previousPurchased.BasicDropper then
		keepButton(data, "BasicDropper", preserveOptions)
	end
	if getLevel(data, "KeepFirstUpgrader") > 0 and previousPurchased.ScrapRefiner then
		keepButton(data, "ScrapRefiner", preserveOptions)
	end
	if getLevel(data, "KeepZoneUnlocks") > 0 then
		for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
			local withinPreserveLimit = not preserveOptions.MaxButtonIndex
				or (buttonDef.ButtonIndex or math.huge) <= preserveOptions.MaxButtonIndex
			if
				buttonDef.Kind == "ZoneUnlock"
				and withinPreserveLimit
				and previousPurchased[buttonDef.Id]
			then
				keepButton(data, buttonDef.Id, preserveOptions)
				if buttonDef.ZoneId and previousZones[buttonDef.ZoneId] then
					data.UnlockedZones[buttonDef.ZoneId] = true
				end
			end
		end
	end
	economyService.RecalculateFromPurchasedButtons(data)
	return data
end

function UpgradeService.StartPlayer(player)
	UpgradeService.StopPlayer(player)
	automationLoopsByUserId[player.UserId] = true
	task.spawn(function()
		local nextMineAt = 0
		local nextAutoBuyAt = 0
		while automationLoopsByUserId[player.UserId] do
			local data = playerDataService.GetSessionData(player)
			local now = os.clock()
			local nextWakeAt = now + 1

			if data then
				local autoMineLevel = getLevel(data, "AutoMine")
				local mineRate = economyConfig.AutoMineClicksPerSecondByLevel[math.clamp(
					autoMineLevel + 1,
					1,
					#economyConfig.AutoMineClicksPerSecondByLevel
				)] or 0
				if mineRate > 0 and data.PurchasedButtons.ManualMine and now >= nextMineAt then
					buttonService.ActivateManualMine(player, "ManualMine", "AutoMine")
					nextMineAt = now + (1 / mineRate)
				end
				if mineRate > 0 and data.PurchasedButtons.ManualMine then
					nextWakeAt = math.min(nextWakeAt, nextMineAt)
				else
					nextMineAt = now
				end

				if getLevel(data, "AutoBuyBasic") > 0 and now >= nextAutoBuyAt then
					for _, buttonId in ipairs(economyConfig.AutoBuyBasicButtonIds) do
						if not data.PurchasedButtons[buttonId] then
							local ok = buttonService.PurchaseButton(player, buttonId)
							if ok then
								break
							end
						end
					end
					nextAutoBuyAt = now + economyConfig.AutoBuyIntervalSeconds
				end
				if getLevel(data, "AutoBuyBasic") > 0 then
					nextWakeAt = math.min(nextWakeAt, nextAutoBuyAt)
				else
					nextAutoBuyAt = now
				end
			end

			task.wait(math.max(nextWakeAt - os.clock(), economyConfig.AutomationTickSeconds))
		end
	end)
end

function UpgradeService.StopPlayer(player)
	if player then
		automationLoopsByUserId[player.UserId] = nil
	end
end

return UpgradeService
