local OreworksService = {}

local oreworksConfig = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local buttonCatalog = nil
local tycoonService = nil
local rng = Random.new()
local statesByUserId = {}
local totalActiveOres = 0

local ROLE_PART_DEFAULTS = {
	Reactor = {
		Name = "OreworksReactorTarget",
		Size = Vector3.new(3, 0.5, 3),
		Offset = Vector3.new(0, 5, 0),
		Color = Color3.fromRGB(245, 240, 108),
		Material = Enum.Material.Neon,
	},
	Dropper = {
		Name = "OreworksDropperNozzle",
		Size = Vector3.new(2.4, 0.6, 2.4),
		Offset = Vector3.new(0, 4, -2.5),
		Color = Color3.fromRGB(82, 255, 186),
		Material = Enum.Material.Neon,
	},
	Collector = {
		Name = "OreworksCollectorPad",
		Size = Vector3.new(7, 0.55, 7),
		Offset = Vector3.new(0, 1, 0),
		Color = Color3.fromRGB(67, 230, 255),
		Material = Enum.Material.SmoothPlastic,
	},
	ArcAmplifier = {
		Name = "OreworksArcTarget",
		Size = Vector3.new(3, 0.45, 3),
		Offset = Vector3.new(0, 4.2, 0),
		Color = Color3.fromRGB(190, 120, 255),
		Material = Enum.Material.Neon,
	},
}

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

local function isPurchased(data, buttonId)
	return data and data.PurchasedButtons and data.PurchasedButtons[buttonId] == true
end

local function disconnectConnections(connections)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function destroyTrackedInstances(instances)
	for _, instance in ipairs(instances) do
		if instance and instance.Parent then
			instance:Destroy()
		end
	end
	table.clear(instances)
end

local function getOrCreate(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing, false
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance, true
end

local function getButtonModel(tycoon, buttonId)
	local production = tycoon and tycoon:FindFirstChild("Production")
	return production and production:FindFirstChild("Build_" .. buttonId) or nil
end

local function getButtonDef(buttonId)
	return buttonCatalog and buttonCatalog.GetButton(buttonId) or nil
end

local function getRolePart(state, model, roleName)
	if not model then
		return nil
	end

	local defaults = ROLE_PART_DEFAULTS[roleName]
	local existing = model:FindFirstChild(defaults.Name, true)
	if existing and existing:IsA("BasePart") then
		return existing
	end

	local primaryPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	local baseCFrame = primaryPart and primaryPart.CFrame or model:GetPivot()
	local part = Instance.new("Part")
	part.Name = defaults.Name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = roleName == "Collector"
	part.Size = defaults.Size
	part.CFrame = baseCFrame * CFrame.new(defaults.Offset)
	part.Color = defaults.Color
	part.Material = defaults.Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	table.insert(state.GeneratedInstances, part)
	return part
end

local function addStatusGui(state, part, title, statusText)
	local old = part:FindFirstChild("OreworksStatusGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "OreworksStatusGui"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(230, 68)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 48
	gui.LightInfluence = 0
	gui.Parent = part
	table.insert(state.GeneratedInstances, gui)

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.fromRGB(12, 18, 22)
	frame.BackgroundTransparency = 0.12
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(67, 230, 255)
	stroke.Thickness = 1
	stroke.Transparency = 0.25
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.06, 0.08)
	titleLabel.Size = UDim2.fromScale(0.88, 0.36)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Text = title
	titleLabel.TextColor3 = Color3.fromRGB(235, 252, 255)
	titleLabel.TextScaled = true
	titleLabel.Parent = frame

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.BackgroundTransparency = 1
	statusLabel.Position = UDim2.fromScale(0.06, 0.52)
	statusLabel.Size = UDim2.fromScale(0.88, 0.34)
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.Text = statusText
	statusLabel.TextColor3 = Color3.fromRGB(160, 245, 255)
	statusLabel.TextScaled = true
	statusLabel.Parent = frame

	return statusLabel
end

local function setStatus(label, text)
	if label and label.Parent then
		label.Text = text
	end
end

local function syncOreworksAttributes(state)
	local player = state.Player
	local data = state.Data
	local activeOreCount = 0
	for _ in pairs(state.ActiveOres) do
		activeOreCount += 1
	end

	if isPlayerInstance(player) then
		player:SetAttribute("OreworksActiveOres", activeOreCount)
		player:SetAttribute("OvervoltSurgeEndsAt", state.SurgeEndsAt or 0)
		player:SetAttribute("ArcAmplifierCharge", state.ArcCharge or 0)
	end

	local tycoon = state.Tycoon
	if tycoon then
		tycoon:SetAttribute("Voltage", data.Voltage or 0)
		tycoon:SetAttribute("VoltageCapacity", data.VoltageCapacity or 0)
		tycoon:SetAttribute("OreworksActiveOres", activeOreCount)
		tycoon:SetAttribute("OvervoltSurgeEndsAt", state.SurgeEndsAt or 0)
		tycoon:SetAttribute("ArcAmplifierCharge", state.ArcCharge or 0)
	end
end

local function syncPlayerValues(state)
	currencyService.SyncPlayerValues(state.Player, state.Data)
	syncOreworksAttributes(state)
end

local function getVoltageCostText()
	return ("%d Voltage/roll"):format(oreworksConfig.Dropper.VoltageCostPerRoll or 0)
end

local function calculateOreCashValue(state, ore)
	local data = state.Data
	local cashReward = ore.CashReward * (ore.Multiplier or 1)
	if oreworksConfig.Rewards.ApplyCashMultiplier and data then
		cashReward *= economyService.GetCashMultiplier(data)
	end
	if oreworksConfig.Rewards.ApplyGlobalUpgraderMultiplier and data then
		cashReward *= data.GlobalUpgraderMultiplier or 1
	end
	return math.max(math.floor(cashReward + 0.5), 0)
end

local function getOreValueText(state, ore)
	local lines = {
		("%s T%d"):format(ore.DisplayName or ore.OutcomeId or "Ore", ore.Tier or 1),
		economyService.FormatCash(calculateOreCashValue(state, ore)),
	}
	if (ore.RngPointsReward or 0) > 0 then
		table.insert(lines, "+" .. tostring(ore.RngPointsReward) .. " RNG")
	end
	if (ore.Multiplier or 1) > 1 then
		table.insert(lines, ("%.2fx"):format(ore.Multiplier))
	end
	return table.concat(lines, "\n")
end

local function addOreValueGui(ore)
	local part = ore.Part
	if not part or not part.Parent then
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "OreValueGui"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(120, 56)
	gui.StudsOffset = Vector3.new(0, 2.1, 0)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.BackgroundColor3 = Color3.fromRGB(9, 13, 17)
	label.BackgroundTransparency = 0.18
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(245, 255, 245)
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = 1
	stroke.Transparency = 0.35
	stroke.Parent = label

	ore.ValueGui = gui
	ore.ValueLabel = label
end

local function updateOreValueGui(state, ore)
	if not ore then
		return
	end
	local cashValue = calculateOreCashValue(state, ore)
	if ore.Part and ore.Part.Parent then
		ore.Part:SetAttribute("OreCashValue", cashValue)
		ore.Part:SetAttribute("OreRngPointsValue", ore.RngPointsReward or 0)
		ore.Part:SetAttribute("OreMultiplier", ore.Multiplier or 1)
	end
	if ore.ValueLabel and ore.ValueLabel.Parent then
		ore.ValueLabel.Text = getOreValueText(state, ore)
	end
end

local function getPathPoint(state, offset)
	return (state.Tycoon:GetPivot() * CFrame.new(offset)).Position
end

local function getOrePosition(state, progress)
	local path = oreworksConfig.Path
	local spawnPosition = getPathPoint(state, path.SpawnOffset)
	local arcPosition = getPathPoint(state, path.ArcOffset)
	local collectorPosition = getPathPoint(state, path.CollectorOffset)
	local arcProgress = math.clamp(path.ArcUpgradeProgress or 0.55, 0.1, 0.9)

	if progress <= arcProgress then
		local alpha = math.clamp(progress / arcProgress, 0, 1)
		return spawnPosition:Lerp(arcPosition, alpha)
	end

	local alpha = math.clamp((progress - arcProgress) / (1 - arcProgress), 0, 1)
	return arcPosition:Lerp(collectorPosition, alpha)
end

local function getEffectiveDropperTier(state)
	if not oreworksConfig.Dropper.UseProducerTier then
		return 1
	end
	local tier = economyService.GetProducerTier(
		state.Data,
		oreworksConfig.Dropper.TierSourceButtonId or oreworksConfig.Buttons.Dropper
	)
	return oreworksConfig.GetEffectiveTier(math.max(tier, 1))
end

local function getDropInterval(state)
	local interval = oreworksConfig.Dropper.DropIntervalSeconds
	local now = os.clock()
	if (state.SurgeEndsAt or 0) > now then
		interval /= oreworksConfig.OvervoltSurge.DropperSpeedMultiplier
	end
	return math.max(interval, 0.5)
end

local function hasDropperRequirements(data)
	for _, buttonId in ipairs(oreworksConfig.Dropper.RequiredButtons or {}) do
		if not isPurchased(data, buttonId) then
			return false, buttonId
		end
	end
	return true, nil
end

local function getOreCount(state)
	local count = 0
	for _ in pairs(state.ActiveOres) do
		count += 1
	end
	return count
end

local function destroyOre(state, oreId)
	local ore = state.ActiveOres[oreId]
	if not ore then
		return
	end
	state.ActiveOres[oreId] = nil
	totalActiveOres = math.max(totalActiveOres - 1, 0)
	if ore.Part and ore.Part.Parent then
		ore.Part:Destroy()
	end
	syncOreworksAttributes(state)
end

local function triggerSurge(state)
	local now = os.clock()
	local surge = oreworksConfig.OvervoltSurge
	local refreshedUntil = now + surge.DurationSeconds
	local cappedUntil = now + (surge.MaxRefreshSeconds or surge.DurationSeconds)
	state.SurgeEndsAt = math.min(math.max(state.SurgeEndsAt or 0, refreshedUntil), cappedUntil)
	syncOreworksAttributes(state)
end

local function collectOre(state, oreId)
	local ore = state.ActiveOres[oreId]
	if not ore or ore.Collected then
		return
	end

	local now = os.clock()
	local lastCollectedAt = state.CollectorDebounces[oreId] or 0
	if now - lastCollectedAt < 0.25 then
		return
	end
	state.CollectorDebounces[oreId] = now
	ore.Collected = true

	local data = getData(state.Player)
	if not data then
		destroyOre(state, oreId)
		return
	end
	state.Data = data

	local cashReward = ore.CashReward * (ore.Multiplier or 1)
	if oreworksConfig.Rewards.ApplyCashMultiplier then
		cashReward *= economyService.GetCashMultiplier(data)
	end
	if oreworksConfig.Rewards.ApplyGlobalUpgraderMultiplier then
		cashReward *= data.GlobalUpgraderMultiplier or 1
	end
	cashReward = math.max(math.floor(cashReward + 0.5), 0)

	if cashReward > 0 then
		currencyService.AddCash(state.Player, cashReward, "OreworksCollector")
	end

	if ore.RngPointsReward > 0 then
		data.RngPoints = math.max((data.RngPoints or 0) + ore.RngPointsReward, 0)
	end

	if ore.TriggerSurge then
		triggerSurge(state)
	end

	syncPlayerValues(state)
	destroyOre(state, oreId)
end

local function applyArcAmplifier(state, ore)
	if not state.ArcOnline or ore.ArcApplied then
		return
	end
	if
		not oreworksConfig.ArcAmplifier.AllowRepeatUpgrade and ore.UpgradedBy[state.ArcUpgraderId]
	then
		return
	end

	local multiplier = oreworksConfig.GetArcMultiplier(state.ArcCharge or 0)
	ore.Multiplier *= multiplier
	ore.ArcApplied = true
	ore.UpgradedBy[state.ArcUpgraderId] = true
	if ore.Part and ore.Part.Parent then
		ore.Part.Color = ore.Part.Color:Lerp(Color3.fromRGB(255, 255, 255), 0.25)
	end
	updateOreValueGui(state, ore)
	setStatus(
		state.ArcStatusLabel,
		("Charge %.0f%%  %.2fx"):format(state.ArcCharge or 0, multiplier)
	)
end

local function updateArcDecay(state, now, elapsedSeconds)
	if not state.ArcOnline or (state.ArcCharge or 0) <= 0 then
		return
	end
	local delaySeconds = oreworksConfig.ArcAmplifier.DecayDelaySeconds
	if now - (state.LastArcChargeAt or 0) < delaySeconds then
		return
	end
	state.ArcCharge = math.max(
		(state.ArcCharge or 0) - oreworksConfig.ArcAmplifier.DecayPerSecond * elapsedSeconds,
		0
	)
	setStatus(
		state.ArcStatusLabel,
		("Charge %.0f%%  %.2fx"):format(
			state.ArcCharge,
			oreworksConfig.GetArcMultiplier(state.ArcCharge)
		)
	)
end

local function updateOres(state, now)
	local path = oreworksConfig.Path
	for oreId, ore in pairs(state.ActiveOres) do
		if not ore.Part or not ore.Part.Parent then
			destroyOre(state, oreId)
			continue
		end

		local age = now - ore.CreatedAt
		if age >= oreworksConfig.OreLimits.OreLifetimeSeconds then
			destroyOre(state, oreId)
			continue
		end

		if ore.Part.Position.Y < oreworksConfig.OreLimits.OutOfBoundsY then
			destroyOre(state, oreId)
			continue
		end

		local progress = math.clamp(age / path.TravelSeconds, 0, 1)
		ore.Progress = progress
		ore.Part.CFrame = CFrame.new(getOrePosition(state, progress))

		if progress >= path.ArcUpgradeProgress then
			applyArcAmplifier(state, ore)
		end

		if progress >= 1 then
			collectOre(state, oreId)
		end
	end
end

local function spawnOre(state, outcomeId, tier)
	local rewards = oreworksConfig.GetOutcomeRewards(outcomeId, tier)
	if not rewards then
		return false, "UnknownOutcome"
	end

	if getOreCount(state) >= oreworksConfig.OreLimits.MaxOresPerPlayer then
		return false, "PlayerOreLimit"
	end
	if totalActiveOres >= oreworksConfig.OreLimits.MaxOresServerWide then
		return false, "ServerOreLimit"
	end

	state.NextOreSerial += 1
	local oreId = ("%d_%d"):format(state.Player.UserId, state.NextOreSerial)
	local orePart = Instance.new("Part")
	orePart.Name = rewards.DisplayName:gsub("%s+", "") .. "_" .. tostring(state.NextOreSerial)
	orePart.Anchored = true
	orePart.CanCollide = false
	orePart.CanTouch = true
	orePart.Size = oreworksConfig.OreVisuals.Size
	orePart.Shape = Enum.PartType.Block
	orePart.Material = outcomeId == "SuperOre" and Enum.Material.Neon or Enum.Material.Metal
	orePart.Color = rewards.Color
	orePart.CFrame = CFrame.new(getPathPoint(state, oreworksConfig.Path.SpawnOffset))
	orePart:SetAttribute("OreId", oreId)
	orePart:SetAttribute("OwnerUserId", state.Player.UserId)
	orePart:SetAttribute("OreOutcome", outcomeId)
	orePart:SetAttribute("OreTier", tier)
	orePart:SetAttribute("OreMultiplier", 1)
	orePart.Parent = state.OresFolder

	local ore = {
		Part = orePart,
		CreatedAt = os.clock(),
		DisplayName = rewards.DisplayName,
		OutcomeId = outcomeId,
		Tier = tier,
		CashReward = rewards.Cash,
		RngPointsReward = rewards.RngPoints,
		TriggerSurge = rewards.TriggerSurge,
		Multiplier = 1,
		Progress = 0,
		ArcApplied = false,
		UpgradedBy = {},
	}
	addOreValueGui(ore)
	state.ActiveOres[oreId] = ore
	updateOreValueGui(state, ore)
	totalActiveOres += 1
	syncOreworksAttributes(state)
	return true, "Spawned"
end

local function tryDropOre(state)
	local data = getData(state.Player)
	if not data then
		return false, "NoData"
	end
	state.Data = data

	local hasRequirements, missingButtonId = hasDropperRequirements(data)
	if not hasRequirements then
		setStatus(
			state.DropperStatusLabel,
			("Waiting for %s  Cost: %s"):format(tostring(missingButtonId), getVoltageCostText())
		)
		return false, "MissingRequirements"
	end

	local voltageCost = oreworksConfig.Dropper.VoltageCostPerRoll
	local spentVoltage = currencyService.SpendVoltage(state.Player, voltageCost, "OreworksDropper")
	if not spentVoltage then
		setStatus(state.DropperStatusLabel, ("Need %s"):format(getVoltageCostText()))
		return false, "NotEnoughVoltage"
	end

	state.Data = getData(state.Player) or data
	local tier = getEffectiveDropperTier(state)
	local outcomeId = oreworksConfig.RollOutcome(tier, rng)
	if outcomeId == "Nothing" then
		setStatus(state.DropperStatusLabel, ("Tier %d dud  -%dV"):format(tier, voltageCost))
		syncPlayerValues(state)
		return true, "Nothing"
	end

	local spawned, reason = spawnOre(state, outcomeId, tier)
	if spawned then
		setStatus(
			state.DropperStatusLabel,
			("Tier %d %s  -%dV"):format(tier, outcomeId, voltageCost)
		)
	else
		setStatus(
			state.DropperStatusLabel,
			("%s  Cost: %s"):format(tostring(reason), getVoltageCostText())
		)
	end
	syncPlayerValues(state)
	return spawned, reason
end

local function startLoop(state)
	if state.LoopRunning then
		return
	end

	state.LoopRunning = true
	state.NextDropAt = os.clock() + oreworksConfig.Dropper.StartDelaySeconds
	state.LastLoopAt = os.clock()

	task.spawn(function()
		while statesByUserId[state.Player.UserId] == state and state.Player.Parent do
			local now = os.clock()
			local elapsedSeconds = math.max(now - (state.LastLoopAt or now), 0)
			state.LastLoopAt = now

			updateArcDecay(state, now, elapsedSeconds)
			updateOres(state, now)

			if state.DropperOnline and now >= (state.NextDropAt or 0) then
				tryDropOre(state)
				state.NextDropAt = now + getDropInterval(state)
			end

			task.wait(oreworksConfig.Path.MovementStepSeconds)
		end
		state.LoopRunning = false
	end)
end

local function generateVoltage(state)
	local now = os.clock()
	local cooldownEndsAt = state.ReactorCooldownEndsAt or 0
	if now < cooldownEndsAt then
		local remaining = math.max(1, math.ceil(cooldownEndsAt - now))
		setStatus(state.ReactorStatusLabel, ("Cooling %ds"):format(remaining))
		return false, "Cooldown"
	end

	local amount = oreworksConfig.Voltage.ReactorGenerateAmount
	local newVoltage = currencyService.AddVoltage(state.Player, amount, "VoltCoreReactor")
	state.Data = getData(state.Player) or state.Data
	state.ReactorCooldownEndsAt = now + oreworksConfig.Voltage.ReactorCooldownSeconds
	setStatus(
		state.ReactorStatusLabel,
		("Voltage %d/%d"):format(newVoltage, currencyService.GetVoltageCapacity(state.Player))
	)
	syncPlayerValues(state)
	return true, "Generated", amount
end

local function chargeArc(state)
	if not state.ArcOnline then
		return false, "MissingArcAmplifier"
	end

	local now = os.clock()
	if
		now - (state.LastArcInteractionAt or 0)
		< oreworksConfig.ArcAmplifier.InteractionCooldownSeconds
	then
		return false, "Cooldown"
	end
	state.LastArcInteractionAt = now
	state.LastArcChargeAt = now
	state.ArcCharge = math.clamp(
		(state.ArcCharge or 0) + oreworksConfig.ArcAmplifier.ChargePerInteraction,
		0,
		oreworksConfig.ArcAmplifier.MaxCharge
	)
	setStatus(
		state.ArcStatusLabel,
		("Charge %.0f%%  %.2fx"):format(
			state.ArcCharge,
			oreworksConfig.GetArcMultiplier(state.ArcCharge)
		)
	)
	syncOreworksAttributes(state)
	return true, "Charged"
end

local function setupReactor(state)
	local model = getButtonModel(state.Tycoon, oreworksConfig.Buttons.Reactor)
	if not model then
		return
	end
	local part = getRolePart(state, model, "Reactor")
	local buttonDef = getButtonDef(oreworksConfig.Buttons.Reactor)
	state.ReactorStatusLabel = addStatusGui(
		state,
		part,
		buttonDef and buttonDef.DisplayName or "Volt Core Reactor",
		("Voltage %d/%d"):format(
			state.Data.Voltage or 0,
			currencyService.GetVoltageCapacity(state.Player)
		)
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OreworksReactorPrompt"
	prompt.ActionText = "Charge"
	prompt.ObjectText = "Volt Core Reactor"
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = part
	table.insert(state.GeneratedInstances, prompt)
	table.insert(
		state.Connections,
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == state.Player then
				generateVoltage(state)
			end
		end)
	)
end

local function setupDropper(state)
	if not isPurchased(state.Data, oreworksConfig.Buttons.Dropper) then
		return
	end
	local model = getButtonModel(state.Tycoon, oreworksConfig.Buttons.Dropper)
	if not model then
		return
	end
	local part = getRolePart(state, model, "Dropper")
	state.DropperStatusLabel =
		addStatusGui(state, part, "Voltage Ore Dropper", "Cost: " .. getVoltageCostText())
	state.DropperOnline = true
	model:SetAttribute("OreworksRole", "Dropper")
	model:SetAttribute("VoltageCostPerRoll", oreworksConfig.Dropper.VoltageCostPerRoll)
	model:SetAttribute("OreDropIntervalSeconds", oreworksConfig.Dropper.DropIntervalSeconds)
end

local function setupConveyor(state)
	if not isPurchased(state.Data, oreworksConfig.Buttons.Conveyor) then
		return
	end
	local model = getButtonModel(state.Tycoon, oreworksConfig.Buttons.Conveyor)
	if not model then
		return
	end

	local belt = model:FindFirstChild("OreworksConveyorBelt", true)
	if not belt then
		local startPosition = getPathPoint(state, oreworksConfig.Path.SpawnOffset)
		local endPosition = getPathPoint(state, oreworksConfig.Path.CollectorOffset)
		local midpoint = startPosition:Lerp(endPosition, 0.5)
		local distance = (endPosition - startPosition).Magnitude
		belt = Instance.new("Part")
		belt.Name = "OreworksConveyorBelt"
		belt.Anchored = true
		belt.CanCollide = false
		belt.Size = Vector3.new(4, 0.35, math.max(distance, 8))
		belt.CFrame = CFrame.lookAt(midpoint, endPosition)
		belt.Color = Color3.fromRGB(24, 34, 40)
		belt.Material = Enum.Material.Metal
		belt.Parent = model
		table.insert(state.GeneratedInstances, belt)
	end
	state.ConveyorOnline = true
	model:SetAttribute("OreworksRole", "Conveyor")
end

local function setupCollector(state)
	if not isPurchased(state.Data, oreworksConfig.Buttons.Collector) then
		return
	end
	local model = getButtonModel(state.Tycoon, oreworksConfig.Buttons.Collector)
	if not model then
		return
	end
	local part = getRolePart(state, model, "Collector")
	state.CollectorStatusLabel = addStatusGui(state, part, "Ore Collector", "Ready")
	state.CollectorOnline = true
	model:SetAttribute("OreworksRole", "Collector")
	table.insert(
		state.Connections,
		part.Touched:Connect(function(hit)
			if not hit or not hit.Parent then
				return
			end
			local oreId = hit:GetAttribute("OreId")
			local ownerUserId = hit:GetAttribute("OwnerUserId")
			if type(oreId) == "string" and ownerUserId == state.Player.UserId then
				collectOre(state, oreId)
			end
		end)
	)
end

local function setupArcAmplifier(state)
	if not isPurchased(state.Data, oreworksConfig.Buttons.ArcAmplifier) then
		return
	end
	local model = getButtonModel(state.Tycoon, oreworksConfig.Buttons.ArcAmplifier)
	if not model then
		return
	end
	local part = getRolePart(state, model, "ArcAmplifier")
	state.ArcStatusLabel = addStatusGui(state, part, "Arc Amplifier", "Charge 0%  1.00x")
	state.ArcOnline = true
	state.ArcUpgraderId = oreworksConfig.Buttons.ArcAmplifier
	model:SetAttribute("OreworksRole", "ArcAmplifier")

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OreworksArcPrompt"
	prompt.ActionText = "Charge"
	prompt.ObjectText = "Arc Amplifier"
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = part
	table.insert(state.GeneratedInstances, prompt)
	table.insert(
		state.Connections,
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == state.Player then
				chargeArc(state)
			end
		end)
	)

	local clickDetector = Instance.new("ClickDetector")
	clickDetector.Name = "OreworksArcClickDetector"
	clickDetector.MaxActivationDistance = 45
	clickDetector.Parent = part
	table.insert(state.GeneratedInstances, clickDetector)
	table.insert(
		state.Connections,
		clickDetector.MouseClick:Connect(function(clickingPlayer)
			if clickingPlayer == state.Player then
				chargeArc(state)
			end
		end)
	)
end

function OreworksService.Init(
	config,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService,
	injectedButtonCatalog,
	injectedTycoonService
)
	oreworksConfig = config
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	economyService = injectedEconomyService
	buttonCatalog = injectedButtonCatalog
	tycoonService = injectedTycoonService
end

function OreworksService.SetupPlayer(player, tycoon, data)
	if not player then
		return
	end
	tycoon = tycoon or (tycoonService and tycoonService.GetActiveTycoon(player))
	data = data or getData(player)
	if not tycoon or not data then
		return
	end

	OreworksService.ClearPlayer(player)
	data = playerDataService.NormalizeData(data)
	currencyService.NormalizeVoltageData(data)

	local runtimeFolder = getOrCreate(tycoon, "Folder", "Oreworks")
	local oresFolder = getOrCreate(runtimeFolder, "Folder", "Ores")
	for _, child in ipairs(oresFolder:GetChildren()) do
		child:Destroy()
	end

	local state = {
		Player = player,
		Tycoon = tycoon,
		Data = data,
		RuntimeFolder = runtimeFolder,
		OresFolder = oresFolder,
		Connections = {},
		GeneratedInstances = {},
		ActiveOres = {},
		CollectorDebounces = {},
		ArcCharge = 0,
		ArcUpgraderId = oreworksConfig.Buttons.ArcAmplifier,
		NextOreSerial = 0,
	}
	statesByUserId[player.UserId] = state

	setupReactor(state)
	setupConveyor(state)
	setupCollector(state)
	setupDropper(state)
	setupArcAmplifier(state)
	syncPlayerValues(state)

	if
		isPurchased(data, oreworksConfig.Buttons.Foundation)
		or isPurchased(data, oreworksConfig.Buttons.Dropper)
	then
		startLoop(state)
	end

	return state
end

function OreworksService.ClearActiveOres(player)
	local state = player and statesByUserId[player.UserId]
	if not state then
		return
	end
	for oreId in pairs(table.clone(state.ActiveOres)) do
		destroyOre(state, oreId)
	end
end

function OreworksService.ClearPlayer(player)
	if not player then
		return
	end
	local state = statesByUserId[player.UserId]
	if not state then
		return
	end
	disconnectConnections(state.Connections)
	for oreId in pairs(table.clone(state.ActiveOres)) do
		destroyOre(state, oreId)
	end
	destroyTrackedInstances(state.GeneratedInstances)
	if state.RuntimeFolder and state.RuntimeFolder.Parent then
		state.RuntimeFolder:Destroy()
	end
	statesByUserId[player.UserId] = nil
	if isPlayerInstance(player) then
		player:SetAttribute("OreworksActiveOres", 0)
		player:SetAttribute("OvervoltSurgeEndsAt", 0)
		player:SetAttribute("ArcAmplifierCharge", 0)
	end
end

function OreworksService.GenerateVoltage(player)
	local state = player and statesByUserId[player.UserId]
	if not state then
		return false, "NoOreworksState"
	end
	return generateVoltage(state)
end

function OreworksService.ChargeArcAmplifier(player)
	local state = player and statesByUserId[player.UserId]
	if not state then
		return false, "NoOreworksState"
	end
	return chargeArc(state)
end

function OreworksService.GetState(player)
	return player and statesByUserId[player.UserId] or nil
end

return OreworksService
