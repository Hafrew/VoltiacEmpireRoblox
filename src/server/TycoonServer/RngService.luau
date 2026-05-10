local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RngService = {}

local rngConfig = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local buttonCatalog = nil
local tycoonService = nil
local requestUnlockRemote = nil
local requestRollRemote = nil
local resultRemote = nil
local rng = Random.new()
local rollCooldownsByUserId = {}
local promptConnectionsByUserId = {}

local function getConfig()
	if rngConfig then
		return rngConfig
	end
	local shared = ReplicatedStorage:WaitForChild("TycoonShared")
	local configFolder = shared:WaitForChild("Config")
	return require(configFolder:WaitForChild("RngConfig"))
end

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

local function disconnectPromptConnections(player)
	local connections = promptConnectionsByUserId[player.UserId]
	if not connections then
		return
	end
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	promptConnectionsByUserId[player.UserId] = nil
end

local function sendResult(player, success, message, payload)
	if not resultRemote or not isPlayerInstance(player) then
		return
	end
	payload = payload or {}
	payload.Success = success
	payload.Message = message
	resultRemote:FireClient(player, payload)
end

local function syncRngAttributes(player, data)
	if not isPlayerInstance(player) then
		return
	end
	player:SetAttribute("RngPoints", data.RngPoints or 0)
	player:SetAttribute("RngLayerUnlocked", data.RngLayerUnlocked == true)
	local tycoon = tycoonService and tycoonService.GetActiveTycoon(player)
	if tycoon then
		tycoon:SetAttribute("RngPoints", data.RngPoints or 0)
		tycoon:SetAttribute("RngLayerUnlocked", data.RngLayerUnlocked == true)
	end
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

local function createPart(parent, name, size, cframe, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addStatusGui(part)
	local gui = Instance.new("BillboardGui")
	gui.Name = "RngMachineStatusGui"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(220, 66)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Parent = part

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.fromRGB(18, 12, 20)
	frame.BackgroundTransparency = 0.12
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 190, 74)
	stroke.Thickness = 1
	stroke.Transparency = 0.25
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromScale(0.06, 0.08)
	title.Size = UDim2.fromScale(0.88, 0.38)
	title.Font = Enum.Font.GothamBold
	title.Text = "RNG Core"
	title.TextColor3 = Color3.fromRGB(255, 238, 190)
	title.TextScaled = true
	title.Parent = frame

	local status = Instance.new("TextLabel")
	status.BackgroundTransparency = 1
	status.Position = UDim2.fromScale(0.06, 0.52)
	status.Size = UDim2.fromScale(0.88, 0.34)
	status.Font = Enum.Font.GothamMedium
	status.Text = "Roll for producer tiers"
	status.TextColor3 = Color3.fromRGB(190, 236, 255)
	status.TextScaled = true
	status.Parent = frame
end

local function buildRngMachine(player, tycoon)
	disconnectPromptConnections(player)
	local folder = getOrCreate(tycoon, "Folder", "RngLayer")
	for _, child in ipairs(folder:GetChildren()) do
		child:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "RngRollMachine"
	model:SetAttribute("OwnerUserId", player.UserId)
	model.Parent = folder

	local baseCFrame = tycoon:GetPivot() * CFrame.new(rngConfig.MachinePosition)
	local base = createPart(
		model,
		"Base",
		Vector3.new(8, 0.8, 8),
		baseCFrame,
		Color3.fromRGB(38, 34, 48),
		Enum.Material.Metal
	)
	model.PrimaryPart = base
	createPart(
		model,
		"Core",
		Vector3.new(4, 4, 4),
		baseCFrame * CFrame.new(0, 2.4, 0),
		Color3.fromRGB(255, 190, 74),
		Enum.Material.Neon
	)
	local promptPart = createPart(
		model,
		"RollTarget",
		Vector3.new(3, 0.4, 3),
		baseCFrame * CFrame.new(0, 4.7, 0),
		Color3.fromRGB(96, 255, 170),
		Enum.Material.Neon
	)
	addStatusGui(promptPart)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RngRollPrompt"
	prompt.ActionText = "Roll"
	prompt.ObjectText = "RNG Core"
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = false
	prompt.Parent = promptPart

	task.defer(function()
		if prompt and prompt.Parent then
			prompt.Enabled = true
		end
	end)

	promptConnectionsByUserId[player.UserId] = {
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == player then
				RngService.TryManualRoll(player, "MachinePrompt")
			end
		end),
	}
end

function RngService.GetEligibleProducerButtons(catalog, data)
	local purchased = data and data.PurchasedButtons or {}
	local purchasedProducers = {}
	local allProducers = {}
	for _, buttonDef in ipairs(catalog.GetButtons()) do
		if buttonDef.Kind == "Producer" then
			table.insert(allProducers, buttonDef)
			if purchased[buttonDef.Id] then
				table.insert(purchasedProducers, buttonDef)
			end
		end
	end
	return #purchasedProducers > 0 and purchasedProducers or allProducers
end

function RngService.ApplyTierRoll(data, buttonId, rolledTier)
	data.ProducerTiers = data.ProducerTiers or {}
	local previousTier = data.ProducerTiers[buttonId] or 0
	local bestTier = getConfig().GetBestTier(previousTier, rolledTier)
	data.ProducerTiers[buttonId] = bestTier
	return bestTier > previousTier, previousTier, bestTier
end

function RngService.ApplyUnlockToData(data)
	local config = getConfig()
	if not data then
		return false, "NoData"
	end
	if data.RngLayerUnlocked then
		return false, "AlreadyUnlocked"
	end
	if (data.RebirthPoints or 0) < config.UnlockRebirthPointCost then
		return false, "NotEnoughRebirthPoints"
	end
	data.RebirthPoints -= config.UnlockRebirthPointCost
	data.RngLayerUnlocked = true
	return true, "Unlocked"
end

function RngService.SyncPlayer(player, data)
	data = data or getData(player)
	if not data then
		return
	end
	syncRngAttributes(player, data)
end

function RngService.SetupPlayer(player)
	local data = getData(player)
	if not data then
		return
	end
	syncRngAttributes(player, data)

	local tycoon = tycoonService.GetActiveTycoon(player)
	if not tycoon then
		return
	end

	if not data.RngLayerUnlocked then
		disconnectPromptConnections(player)
		local existing = tycoon:FindFirstChild("RngLayer")
		if existing then
			existing:Destroy()
		end
		return
	end

	buildRngMachine(player, tycoon)
end

function RngService.TryUnlock(player)
	local data = getData(player)
	if not data then
		sendResult(player, false, "Load a save slot first")
		return false, "NoData"
	end
	if data.RngLayerUnlocked then
		sendResult(player, false, "RNG layer already unlocked")
		return false, "AlreadyUnlocked"
	end
	local success, reason = RngService.ApplyUnlockToData(data)
	if not success then
		sendResult(player, false, "Not enough Rebirth Points")
		return false, reason
	end
	currencyService.SyncPlayerValues(player, data)
	economyService.GetCurrentIncomePerMinute(data)
	RngService.SetupPlayer(player)
	sendResult(player, true, "RNG layer unlocked", {
		RngPoints = data.RngPoints or 0,
		RngLayerUnlocked = true,
	})
	return true, "Unlocked"
end

function RngService.TryManualRoll(player, source)
	local config = getConfig()
	local data = getData(player)
	if not data then
		sendResult(player, false, "Load a save slot first")
		return false, "NoData"
	end
	if not data.RngLayerUnlocked then
		sendResult(player, false, "Unlock the RNG layer first")
		return false, "Locked"
	end

	local now = os.clock()
	local minimumInterval = config.RollCooldownSeconds
		or (1 / math.max(config.RollMaxPerSecond or 1, 1))
	local lastRollAt = rollCooldownsByUserId[player.UserId] or 0
	if now - lastRollAt < minimumInterval then
		sendResult(player, false, "RNG core is cooling down")
		return false, "Cooldown"
	end
	rollCooldownsByUserId[player.UserId] = now

	data.RngPoints = (data.RngPoints or 0) + config.RollRewardRngPoints
	local eligible = RngService.GetEligibleProducerButtons(buttonCatalog, data)
	if #eligible == 0 then
		currencyService.SyncPlayerValues(player, data)
		RngService.SyncPlayer(player, data)
		sendResult(player, true, "Gained RNG Point", {
			RngPoints = data.RngPoints,
		})
		return true, "RolledNoProducer", data.RngPoints
	end

	local buttonDef = eligible[rng:NextInteger(1, #eligible)]
	local rolledTier = config.RollTier(rng)
	local improved, previousTier, currentTier =
		RngService.ApplyTierRoll(data, buttonDef.Id, rolledTier)
	economyService.RecalculateFromPurchasedButtons(data)
	currencyService.SyncPlayerValues(player, data)
	RngService.SyncPlayer(player, data)

	if isPlayerInstance(player) then
		player:SetAttribute("RngLastRollTier", rolledTier)
		player:SetAttribute("RngLastRollButtonId", buttonDef.Id)
	end

	local tycoon = tycoonService.GetActiveTycoon(player)
	if tycoon then
		tycoon:SetAttribute("RngLastRollTier", rolledTier)
		tycoon:SetAttribute("RngLastRollButtonId", buttonDef.Id)
		local productionFolder = tycoon:FindFirstChild("Production")
		local productionModel = productionFolder
			and productionFolder:FindFirstChild("Build_" .. buttonDef.Id)
		if productionModel then
			productionModel:SetAttribute("ProducerTier", currentTier)
			productionModel:SetAttribute(
				"ProducerTierMultiplier",
				config.GetTierMultiplier(currentTier)
			)
		end
		tycoonService.UpdateTycoonStats(player, data)
	end

	local message
	if improved then
		message = ("%s improved to Tier %d"):format(buttonDef.DisplayName, currentTier)
	else
		message = ("%s stayed Tier %d"):format(buttonDef.DisplayName, currentTier)
	end

	sendResult(player, true, message, {
		ButtonId = buttonDef.Id,
		DisplayName = buttonDef.DisplayName,
		Improved = improved,
		PreviousTier = previousTier,
		RolledTier = rolledTier,
		CurrentTier = currentTier,
		RngPoints = data.RngPoints,
		Source = source or "Remote",
	})
	return true, "Rolled", buttonDef.Id, rolledTier, improved
end

function RngService.ClearPlayer(player)
	if not player then
		return
	end
	disconnectPromptConnections(player)
	rollCooldownsByUserId[player.UserId] = nil
end

function RngService.Init(
	config,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService,
	injectedButtonCatalog,
	injectedTycoonService
)
	rngConfig = config
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	economyService = injectedEconomyService
	buttonCatalog = injectedButtonCatalog
	tycoonService = injectedTycoonService

	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	requestUnlockRemote = remotes:WaitForChild("RequestRngLayerUnlock")
	requestRollRemote = remotes:WaitForChild("RequestRngManualRoll")
	resultRemote = remotes:WaitForChild("RngActionResult")

	requestUnlockRemote.OnServerEvent:Connect(function(player)
		RngService.TryUnlock(player)
	end)
	requestRollRemote.OnServerEvent:Connect(function(player)
		RngService.TryManualRoll(player, "Hud")
	end)
end

return RngService
