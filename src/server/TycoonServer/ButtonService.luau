local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ButtonService = {}

local economyConfig = nil
local buttonCatalog = nil
local playerDataService = nil
local currencyService = nil
local economyService = nil
local oreworksService = nil
local buttonPurchasedRemote = nil
local purchaseFailedRemote = nil
local manualMineActivatedRemote = nil
local statesByUserId = {}

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function log(message)
	if economyConfig and economyConfig.Debug then
		print("[ButtonService] " .. message)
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

local function getData(player)
	local data = playerDataService.GetSessionData(player)
	return data and playerDataService.NormalizeData(data) or nil
end

local function isPurchased(data, buttonId)
	return data.PurchasedButtons and data.PurchasedButtons[buttonId] == true
end

local function hasRequirements(data, buttonDef)
	for _, requiredButtonId in ipairs(buttonDef.Requires or {}) do
		if not isPurchased(data, requiredButtonId) then
			return false
		end
	end
	return true
end

local function isAvailable(data, buttonDef)
	return not isPurchased(data, buttonDef.Id) and hasRequirements(data, buttonDef)
end

local function disconnectConnections(connections)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function clearFolder(folder)
	for _, child in ipairs(folder:GetChildren()) do
		child:Destroy()
	end
end

local function relativeCFrame(tycoon, position)
	return tycoon:GetPivot() * CFrame.new(position)
end

local function addPartLabel(part, title, subtitle)
	local old = part:FindFirstChild("LabelGui")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LabelGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 35
	gui.Parent = part
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.05, 0.08)
	titleLabel.Size = UDim2.fromScale(0.9, 0.48)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Text = title
	titleLabel.TextColor3 = Color3.fromRGB(235, 252, 255)
	titleLabel.TextScaled = true
	titleLabel.Parent = frame
	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Position = UDim2.fromScale(0.05, 0.55)
	subtitleLabel.Size = UDim2.fromScale(0.9, 0.34)
	subtitleLabel.Font = Enum.Font.GothamMedium
	subtitleLabel.Text = subtitle
	subtitleLabel.TextColor3 = Color3.fromRGB(155, 245, 255)
	subtitleLabel.TextScaled = true
	subtitleLabel.Parent = frame
end

local function addMachineStatusLabel(part, title, statusText)
	local old = part:FindFirstChild("MachineStatusGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "MachineStatusGui"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(220, 70)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Parent = part

	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.BackgroundColor3 = Color3.fromRGB(13, 18, 24)
	frame.BackgroundTransparency = 0.18
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 230, 255)
	stroke.Thickness = 1
	stroke.Transparency = 0.35
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.05, 0.1)
	titleLabel.Size = UDim2.fromScale(0.9, 0.34)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Text = title
	titleLabel.TextColor3 = Color3.fromRGB(235, 252, 255)
	titleLabel.TextScaled = true
	titleLabel.Parent = frame

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.BackgroundTransparency = 1
	statusLabel.Position = UDim2.fromScale(0.05, 0.5)
	statusLabel.Size = UDim2.fromScale(0.9, 0.36)
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.Text = statusText
	statusLabel.TextColor3 = Color3.fromRGB(155, 245, 255)
	statusLabel.TextScaled = true
	statusLabel.Parent = frame

	return statusLabel
end

local function setTycoonEconomyAttributes(tycoon, data)
	tycoon:SetAttribute("Cash", data.Cash or 0)
	tycoon:SetAttribute("Rebirths", data.Rebirths or 0)
	tycoon:SetAttribute("RebirthPoints", data.RebirthPoints or 0)
	tycoon:SetAttribute("RngPoints", data.RngPoints or 0)
	tycoon:SetAttribute("Voltage", data.Voltage or 0)
	tycoon:SetAttribute("VoltageCapacity", data.VoltageCapacity or 0)
	tycoon:SetAttribute("RngLayerUnlocked", data.RngLayerUnlocked == true)
	tycoon:SetAttribute("BaseIncomePerMinute", data.BaseIncomePerMinute or 0)
	tycoon:SetAttribute("IncomePerMinute", data.IncomePerMinute or 0)
	tycoon:SetAttribute(
		"GlobalUpgraderMultiplier",
		data.EffectiveGlobalUpgraderMultiplier or data.GlobalUpgraderMultiplier or 1
	)
	tycoon:SetAttribute("ProductionSpeedMultiplier", data.EffectiveProductionSpeedMultiplier or 1)
	tycoon:SetAttribute(
		"FluxBlocks",
		data.MachineInventory and data.MachineInventory.FluxBlock or 0
	)
end

local function getInteractionId(interactionDef, index)
	return interactionDef.Id or interactionDef.Name or ("Interaction" .. tostring(index))
end

local function getInteractionKey(buttonId, interactionId)
	return buttonId .. ":" .. interactionId
end

local function formatInteractionStatus(template, context)
	local text = template or ""
	text = text:gsub("{cash}", context.CashText or "")
	text = text:gsub("{cooldown}", tostring(context.CooldownSeconds or 0))
	text = text:gsub("{machine}", context.MachineName or "")
	text = text:gsub("{item}", context.ItemText or "")
	text = text:gsub("{count}", tostring(context.ItemCount or 0))
	text = text:gsub("{duration}", context.DurationText or "")
	text = text:gsub("{multiplier}", context.MultiplierText or "")
	return text
end

local function formatDuration(seconds)
	seconds = math.max(math.floor(seconds or 0), 0)
	if seconds >= 60 and seconds % 60 == 0 then
		return tostring(seconds / 60) .. "m"
	end
	return tostring(seconds) .. "s"
end

local function getMachineInventory(data)
	data.MachineInventory = data.MachineInventory or {}
	return data.MachineInventory
end

local function getMachineInventoryCount(data, itemId)
	local inventory = getMachineInventory(data)
	return math.max(math.floor(inventory[itemId] or 0), 0)
end

local function addMachineInventoryItem(data, itemId, amount)
	local inventory = getMachineInventory(data)
	local count = getMachineInventoryCount(data, itemId) + math.max(math.floor(amount or 1), 1)
	inventory[itemId] = count
	return count
end

local function spendMachineInventoryItem(data, itemId, amount)
	local inventory = getMachineInventory(data)
	amount = math.max(math.floor(amount or 1), 1)
	local count = getMachineInventoryCount(data, itemId)
	if count < amount then
		return false, count
	end
	local remaining = count - amount
	inventory[itemId] = remaining > 0 and remaining or nil
	return true, remaining
end

local function applyTimedMachineBuff(data, buffKey, interactionDef)
	local action = interactionDef.Action or {}
	local duration = action.DurationSeconds or interactionDef.DurationSeconds or 120
	local multiplier = action.Multiplier or interactionDef.Multiplier or 1.2
	local buffType = action.BuffType or interactionDef.BuffType or "GlobalUpgrader"
	data.ActiveMachineBuffs = data.ActiveMachineBuffs or {}
	data.ActiveMachineBuffs[buffKey] = {
		Type = buffType,
		Multiplier = multiplier,
		ExpiresAt = os.time() + duration,
	}
	return duration, multiplier, buffType
end

local function setInteractionStatus(interactionState, statusText)
	if not interactionState then
		return
	end
	local label = interactionState.StatusLabel
	if label and label.Parent then
		label.Text = statusText
	end
	interactionState.Part:SetAttribute("StatusText", statusText)
end

local function createManualMineInteraction(state, buttonDef, part)
	local function activateForOwner(triggeringPlayer)
		if triggeringPlayer == state.Player then
			ButtonService.ActivateManualMine(state.Player, buttonDef.Id, "Manual")
		end
	end

	local clickDetector = Instance.new("ClickDetector")
	clickDetector.Name = "ManualMineClickDetector"
	clickDetector.MaxActivationDistance = 50
	clickDetector.Parent = part
	table.insert(state.ProductionConnections, clickDetector.MouseClick:Connect(activateForOwner))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ManualMinePrompt"
	prompt.ActionText = "Mine"
	prompt.ObjectText = buttonDef.DisplayName
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = false
	prompt.Parent = part

	-- Delay enabling the prompt to avoid Roblox client-side overlap bugs on rebirth
	task.defer(function()
		if prompt and prompt.Parent then
			prompt.Enabled = true
		end
	end)

	table.insert(state.ProductionConnections, prompt.Triggered:Connect(activateForOwner))
end

local function getMachineInteractionPart(model, interactionDef, interactionId, buttonDef)
	local partNames = {}
	if interactionDef.PartName then
		table.insert(partNames, interactionDef.PartName)
	end
	if interactionDef.PointName then
		table.insert(partNames, interactionDef.PointName)
	end
	table.insert(partNames, "InteractionPoint_" .. interactionId)
	table.insert(partNames, "InteractionPoint")

	for _, partName in ipairs(partNames) do
		local found = model:FindFirstChild(partName, true)
		if found and found:IsA("BasePart") then
			return found
		end
	end

	local offset = interactionDef.Offset or Vector3.new(0, 3, 0)
	local part = Instance.new("Part")
	part.Name = "InteractionPoint_" .. interactionId
	part.Anchored = true
	part.CanCollide = false
	part.Size = interactionDef.Size or Vector3.new(2.4, 0.45, 2.4)
	part.CFrame = model:GetPivot() * CFrame.new(offset)
	part.Color = buttonDef.Color or Color3.fromRGB(0, 230, 255)
	part.Material = Enum.Material.Neon
	part.Transparency = 0.35
	part.Parent = model
	return part
end

local function calculateMachineInteractionReward(data, interactionDef)
	local action = interactionDef.Action or {}
	if action.Type == "FlatCash" then
		return math.max(action.Amount or 0, 0)
	end

	local incomePerMinute = economyService.GetCurrentIncomePerMinute(data)
	local incomeSeconds = action.IncomeSeconds or interactionDef.RewardIncomeSeconds or 6
	local multiplier = action.Multiplier or interactionDef.RewardMultiplier or 1
	local reward = incomePerMinute * (incomeSeconds / 60) * multiplier
	reward = math.max(reward, action.MinimumCash or interactionDef.MinimumCash or 1)
	if action.MaximumCash then
		reward = math.min(reward, action.MaximumCash)
	end
	return math.floor(reward + 0.5)
end

local function findMachineInteractionDef(buttonDef, interactionId)
	for index, interactionDef in ipairs(buttonDef.MachineInteractions or {}) do
		if getInteractionId(interactionDef, index) == interactionId then
			return interactionDef
		end
	end
	return nil
end

local function createMachineInteraction(state, buttonDef, model, interactionDef, index)
	local interactionId = getInteractionId(interactionDef, index)
	local interactionKey = getInteractionKey(buttonDef.Id, interactionId)
	local part = getMachineInteractionPart(model, interactionDef, interactionId, buttonDef)
	part:SetAttribute("ButtonId", buttonDef.Id)
	part:SetAttribute("OwnerUserId", state.Player.UserId)
	part:SetAttribute("MachineInteractionId", interactionId)

	local readyText = interactionDef.ReadyStatusText
		or interactionDef.StatusText
		or "Ready for operator assist"
	local statusLabel =
		addMachineStatusLabel(part, interactionDef.DisplayName or buttonDef.DisplayName, readyText)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MachineInteractionPrompt"
	prompt.ActionText = interactionDef.ActionText or "Assist"
	prompt.ObjectText = interactionDef.ObjectText or buttonDef.DisplayName
	prompt.HoldDuration = interactionDef.HoldDuration or 0.25
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = interactionDef.MaxActivationDistance or 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = false
	prompt.Parent = part

	local interactionState = {
		ButtonId = buttonDef.Id,
		InteractionId = interactionId,
		Part = part,
		Prompt = prompt,
		StatusLabel = statusLabel,
		ReadyText = readyText,
	}
	state.MachineInteractions[interactionKey] = interactionState

	task.defer(function()
		if prompt and prompt.Parent then
			prompt.Enabled = true
		end
	end)

	table.insert(
		state.ProductionConnections,
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == state.Player then
				ButtonService.ActivateMachineInteraction(state.Player, buttonDef.Id, interactionId)
			end
		end)
	)
end

local function createMachineInteractions(state, buttonDef, model)
	if not buttonDef.MachineInteractions then
		return
	end
	for index, interactionDef in ipairs(buttonDef.MachineInteractions) do
		createMachineInteraction(state, buttonDef, model, interactionDef, index)
	end
end

local function resolveModelTemplate(buttonDef)
	local path = buttonDef.ModelTemplatePath
	if not path then
		return nil
	end

	local current = ReplicatedStorage
	for _, childName in ipairs(path) do
		current = current:FindFirstChild(childName)
		if not current then
			warn(
				("[ButtonService] Missing model template path for %s: %s"):format(
					buttonDef.Id,
					table.concat(path, ".")
				)
			)
			return nil
		end
	end

	return current
end

local function getManualMineInteractionPart(model)
	local clickTarget = model:FindFirstChild("ClickTarget", true)
	if clickTarget and clickTarget:IsA("BasePart") then
		return clickTarget
	end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function clearManualMineTemplateInteractions(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if
			descendant.Name == "ManualMinePrompt"
			or descendant.Name == "ManualMineClickDetector"
		then
			descendant:Destroy()
		end
	end
end

local function clearMachineTemplateInteractions(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if
			descendant.Name == "MachineInteractionPrompt"
			or descendant.Name == "MachineStatusGui"
			or descendant.Name == "MachineScrapPickup"
		then
			descendant:Destroy()
		end
	end
end

local scrapRandom = Random.new()

local function getModelAnchorPart(model)
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function getRandomBetween(range, fallback)
	if type(range) == "table" then
		local minimum = range.Min or range[1] or fallback
		local maximum = range.Max or range[2] or minimum
		return scrapRandom:NextNumber(minimum, maximum)
	end
	return range or fallback
end

local function createScrapPickupLabel(part, cashText)
	local gui = Instance.new("BillboardGui")
	gui.Name = "ScrapPickupGui"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(120, 36)
	gui.StudsOffset = Vector3.new(0, 1.1, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = "Scrap +" .. cashText
	label.TextColor3 = Color3.fromRGB(255, 224, 120)
	label.TextScaled = true
	label.Parent = gui
end

local function createScrapPickups(state, buttonDef, model)
	local config = buttonDef.ScrapPickups
	if not config then
		return
	end
	local anchor = getModelAnchorPart(model)
	if not anchor then
		return
	end

	local activePickups = {}
	local maxActive = math.max(math.floor(config.MaxActive or 4), 1)
	local respawnRange = config.RespawnSeconds or { 5, 10 }
	local cashRange = config.Cash or { 50, 125 }
	local spread = config.Spread or Vector3.new(6, 0, 5)
	local yOffset = config.YOffset or 2.4

	local function spawnOne()
		if statesByUserId[state.Player.UserId] ~= state or not model.Parent then
			return
		end
		if #activePickups >= maxActive then
			return
		end

		local cashAmount = math.floor(getRandomBetween(cashRange, 50) + 0.5)
		local pickup = Instance.new("Part")
		pickup.Name = "MachineScrapPickup"
		pickup.Anchored = true
		pickup.CanCollide = false
		pickup.Size = config.Size or Vector3.new(1.2, 0.35, 0.8)
		pickup.Color = config.Color or Color3.fromRGB(255, 205, 88)
		pickup.Material = Enum.Material.Metal
		pickup.TopSurface = Enum.SurfaceType.Smooth
		pickup.BottomSurface = Enum.SurfaceType.Smooth
		pickup:SetAttribute("OwnerUserId", state.Player.UserId)
		pickup:SetAttribute("CashValue", cashAmount)
		pickup.CFrame = anchor.CFrame
			* CFrame.new(
				scrapRandom:NextNumber(-spread.X, spread.X),
				yOffset,
				scrapRandom:NextNumber(-spread.Z, spread.Z)
			)
			* CFrame.Angles(0, scrapRandom:NextNumber(0, math.pi), 0)
		pickup.Parent = model
		createScrapPickupLabel(pickup, economyService.FormatCash(cashAmount))

		local clickDetector = Instance.new("ClickDetector")
		clickDetector.Name = "ScrapPickupClickDetector"
		clickDetector.MaxActivationDistance = config.MaxActivationDistance or 35
		clickDetector.Parent = pickup
		table.insert(activePickups, pickup)

		table.insert(
			state.ProductionConnections,
			clickDetector.MouseClick:Connect(function(triggeringPlayer)
				if triggeringPlayer ~= state.Player or not pickup.Parent then
					return
				end
				local amount = pickup:GetAttribute("CashValue") or cashAmount
				currencyService.AddCash(state.Player, amount, "ScrapPickup")
				setTycoonEconomyAttributes(state.Tycoon, state.Data)
				local index = table.find(activePickups, pickup)
				if index then
					table.remove(activePickups, index)
				end
				pickup:Destroy()
				task.delay(getRandomBetween(respawnRange, 6), spawnOne)
			end)
		)
	end

	for index = 1, maxActive do
		task.delay((index - 1) * 0.35, spawnOne)
	end
end

local function toneDownPart(part)
	if part.Material ~= Enum.Material.Neon then
		return
	end
	part.Material = Enum.Material.SmoothPlastic
	part.Color = part.Color:Lerp(Color3.fromRGB(28, 38, 46), 0.15)
	part.Transparency = math.max(part.Transparency, 0.08)
end

local function prepareModelClone(template, buttonDef, targetCFrame)
	local clone = template:Clone()
	local model

	if clone:IsA("Model") then
		model = clone
	else
		model = Instance.new("Model")
		clone.Parent = model
	end

	model.Name = "Build_" .. buttonDef.Id
	model:SetAttribute("ButtonId", buttonDef.Id)
	model:SetAttribute("Kind", buttonDef.Kind)
	model:SetAttribute("ModelTemplatePath", table.concat(buttonDef.ModelTemplatePath or {}, "."))

	local primaryPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if primaryPart then
		model.PrimaryPart = primaryPart
	end

	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			toneDownPart(descendant)
		end
	end

	model:PivotTo(targetCFrame)
	return model
end

local function createPlaceholderPart(model, name, size, cframe, color, material)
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
	part.Parent = model
	return part
end

local function createPlaceholderModel(buttonDef, targetCFrame)
	local accentColor = buttonDef.Color or Color3.fromRGB(0, 230, 255)
	local bodyColor = Color3.fromRGB(32, 39, 48)
	local model = Instance.new("Model")
	model.Name = "Build_" .. buttonDef.Id
	model:SetAttribute("ButtonId", buttonDef.Id)
	model:SetAttribute("Kind", buttonDef.Kind)
	model:SetAttribute("IsPlaceholder", true)

	local base = createPlaceholderPart(
		model,
		"PlaceholderBase",
		Vector3.new(9, 1, 7),
		CFrame.new(0, 0, 0),
		bodyColor,
		Enum.Material.Metal
	)
	model.PrimaryPart = base

	local coreHeight = buttonDef.Kind == "ZoneUnlock" and 6 or 4
	createPlaceholderPart(
		model,
		"PlaceholderCore",
		Vector3.new(5, coreHeight, 4),
		CFrame.new(0, (coreHeight / 2) + 0.5, 0),
		bodyColor,
		Enum.Material.Metal
	)
	createPlaceholderPart(
		model,
		"PlaceholderAccent",
		Vector3.new(5.4, 0.35, 4.4),
		CFrame.new(0, coreHeight + 0.85, 0),
		accentColor,
		Enum.Material.SmoothPlastic
	)

	if buttonDef.Kind == "Upgrader" then
		createPlaceholderPart(
			model,
			"AmplifierRing",
			Vector3.new(7, 0.35, 1),
			CFrame.new(0, coreHeight + 1.3, 0),
			accentColor,
			Enum.Material.SmoothPlastic
		)
	elseif buttonDef.Kind == "ZoneUnlock" then
		createPlaceholderPart(
			model,
			"GateBeam",
			Vector3.new(1, coreHeight + 2, 7),
			CFrame.new(0, (coreHeight / 2) + 1, 0),
			accentColor,
			Enum.Material.SmoothPlastic
		)
	end

	addPartLabel(base, buttonDef.DisplayName, buttonDef.Kind)
	model:PivotTo(targetCFrame)
	return model
end

local function createProductionVisual(state, buttonDef)
	local productionFolder = state.ProductionFolder
	if productionFolder:FindFirstChild("Build_" .. buttonDef.Id) then
		return
	end

	local targetCFrame = relativeCFrame(state.Tycoon, buttonDef.BuildPosition or Vector3.zero)
	local template = resolveModelTemplate(buttonDef)
	local model
	if template then
		model = prepareModelClone(template, buttonDef, targetCFrame)
	else
		model = createPlaceholderModel(buttonDef, targetCFrame)
	end
	model.Parent = productionFolder
	if buttonDef.Kind == "Producer" then
		local tier = economyService.GetProducerTier(state.Data, buttonDef.Id)
		model:SetAttribute("ProducerTier", tier)
		model:SetAttribute(
			"ProducerTierMultiplier",
			economyService.GetProducerTierMultiplier(state.Data, buttonDef)
		)
	end
	clearMachineTemplateInteractions(model)
	if buttonDef.Kind == "ManualProducer" then
		clearManualMineTemplateInteractions(model)
		local interactionPart = getManualMineInteractionPart(model)
		if interactionPart then
			createManualMineInteraction(state, buttonDef, interactionPart)
		else
			warn(
				("[ButtonService] Manual producer %s has no BasePart for interaction"):format(
					buttonDef.Id
				)
			)
		end
	else
		createMachineInteractions(state, buttonDef, model)
		createScrapPickups(state, buttonDef, model)
	end
	return model
end

local function createButtonVisual(state, buttonDef)
	local cost = economyService.CalculateButtonCost(state.Player, buttonDef)
	local buttonPart = Instance.new("Part")
	buttonPart.Name = "Button_" .. buttonDef.Id
	buttonPart.Anchored = true
	buttonPart.CanCollide = false
	buttonPart.Size = Vector3.new(8, 0.55, 8)
	buttonPart.CFrame = relativeCFrame(state.Tycoon, buttonDef.ButtonPosition or Vector3.zero)
	buttonPart.Color = (buttonDef.Color or Color3.fromRGB(0, 230, 255)):Lerp(
		Color3.fromRGB(24, 34, 40),
		0.45
	)
	buttonPart.Material = Enum.Material.SmoothPlastic
	buttonPart:SetAttribute("ButtonId", buttonDef.Id)
	buttonPart:SetAttribute("OwnerUserId", state.Player.UserId)
	buttonPart:SetAttribute("Cost", cost)
	buttonPart:SetAttribute("DisplayName", buttonDef.DisplayName)
	buttonPart.Parent = state.ButtonsFolder
	addPartLabel(buttonPart, buttonDef.DisplayName, economyService.FormatCash(cost))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PurchasePrompt"
	prompt.ActionText = "Buy"
	prompt.ObjectText = buttonDef.DisplayName .. " - " .. economyService.FormatCash(cost)
	prompt.HoldDuration = economyConfig.PurchasePromptHoldDuration
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 30
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = buttonPart
	table.insert(
		state.ButtonConnections,
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == state.Player then
				ButtonService.PurchaseButton(state.Player, buttonDef.Id)
			end
		end)
	)
	state.ButtonPartsById[buttonDef.Id] = buttonPart
	return buttonPart
end

local function renderAvailableButtons(state)
	disconnectConnections(state.ButtonConnections)
	clearFolder(state.ButtonsFolder)
	state.ButtonPartsById = {}
	local data = state.Data
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if isAvailable(data, buttonDef) then
			createButtonVisual(state, buttonDef)
		end
	end
	setTycoonEconomyAttributes(state.Tycoon, data)
end

function ButtonService.Init(
	config,
	catalog,
	injectedPlayerDataService,
	injectedCurrencyService,
	injectedEconomyService
)
	economyConfig = config
	buttonCatalog = catalog
	playerDataService = injectedPlayerDataService
	currencyService = injectedCurrencyService
	economyService = injectedEconomyService
	local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")
	buttonPurchasedRemote = remotes:FindFirstChild("ButtonPurchased")
	purchaseFailedRemote = remotes:FindFirstChild("PurchaseFailed")
	manualMineActivatedRemote = remotes:FindFirstChild("ManualMineActivated")
end

function ButtonService.SetOreworksService(injectedOreworksService)
	oreworksService = injectedOreworksService
end

function ButtonService.BuildTycoonForPlayer(player, tycoon, data)
	data = data or getData(player)
	if not data then
		return
	end
	data = playerDataService.NormalizeData(data)
	economyService.GetCurrentIncomePerMinute(data)
	ButtonService.ClearPlayer(player)
	local buttonsFolder = getOrCreate(tycoon, "Folder", "Buttons")
	local productionFolder = getOrCreate(tycoon, "Folder", "Production")
	clearFolder(buttonsFolder)
	clearFolder(productionFolder)
	local state = {
		Player = player,
		Tycoon = tycoon,
		Data = data,
		ButtonsFolder = buttonsFolder,
		ProductionFolder = productionFolder,
		ButtonConnections = {},
		ProductionConnections = {},
		ButtonPartsById = {},
		ManualLastClickAt = {},
		MachineInteractionCooldowns = {},
		MachineInteractions = {},
	}
	statesByUserId[player.UserId] = state
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if isPurchased(data, buttonDef.Id) then
			createProductionVisual(state, buttonDef)
		end
	end
	renderAvailableButtons(state)
	if oreworksService then
		oreworksService.SetupPlayer(player, tycoon, data)
	end
	log(("Built buttons for %s"):format(player.Name))
	return state
end

function ButtonService.PurchaseButton(player, buttonId)
	local state = statesByUserId[player.UserId]
	local data = getData(player)
	if not data then
		return false, "NoData"
	end
	local buttonDef = buttonCatalog.GetButton(buttonId)
	if not buttonDef then
		return false, "UnknownButton"
	end
	if isPurchased(data, buttonId) then
		return false, "AlreadyPurchased"
	end
	if not hasRequirements(data, buttonDef) then
		return false, "MissingRequirements"
	end
	local cost = economyService.CalculateButtonCost(player, buttonDef)
	local success, balance = currencyService.SpendCash(player, cost, "ButtonPurchase")
	if not success then
		if isPlayerInstance(player) and purchaseFailedRemote then
			purchaseFailedRemote:FireClient(player, buttonId, cost, balance)
		end
		return false, "NotEnoughCash", cost, balance
	end
	data.PurchasedButtons[buttonId] = true
	table.insert(data.ButtonPurchaseOrder, buttonId)
	economyService.ApplyButtonPurchase(player, buttonDef, cost)
	if state then
		createProductionVisual(state, buttonDef)
		renderAvailableButtons(state)
		if oreworksService then
			oreworksService.SetupPlayer(player, state.Tycoon, data)
		end
	end
	if isPlayerInstance(player) and buttonPurchasedRemote then
		buttonPurchasedRemote:FireClient(player, buttonId, cost)
	end
	log(("%s purchased %s for %s"):format(player.Name, buttonId, economyService.FormatCash(cost)))
	return true, "Purchased", cost
end

function ButtonService.ActivateManualMine(player, buttonId, source)
	source = source or "Manual"
	local state = statesByUserId[player.UserId]
	local data = getData(player)
	if not data then
		print(
			("%s clicked %s for 0 (%s:%s)"):format(
				player.Name,
				tostring(buttonId or "ManualMine"),
				source,
				"NoData"
			)
		)
		return false, "NoData"
	end
	local buttonDef = buttonCatalog.GetButton(buttonId or "ManualMine")
	if not buttonDef or buttonDef.Kind ~= "ManualProducer" then
		print(
			("%s clicked %s for 0 (%s:%s)"):format(
				player.Name,
				tostring(buttonId or "ManualMine"),
				source,
				"NotManualMine"
			)
		)
		return false, "NotManualMine"
	end
	if not isPurchased(data, buttonDef.Id) then
		print(
			("%s clicked %s for 0 (%s:%s)"):format(
				player.Name,
				buttonDef.DisplayName,
				source,
				"NotPurchased"
			)
		)
		return false, "NotPurchased"
	end
	if state and source ~= "AutoMine" then
		local now = os.clock()
		local maxClicksPerSecond = buttonDef.MaxClicksPerSecond
			or economyConfig.ManualMineMaxClicksPerSecond
		local minimumInterval = 1 / math.max(maxClicksPerSecond, 1)
		local lastClickAt = state.ManualLastClickAt[buttonDef.Id] or 0
		if now - lastClickAt < minimumInterval then
			print(
				("%s clicked %s for 0 (%s:%s)"):format(
					player.Name,
					buttonDef.DisplayName,
					source,
					"RateLimited"
				)
			)
			return false, "RateLimited"
		end
		state.ManualLastClickAt[buttonDef.Id] = now
	end
	local earned = economyService.CalculateManualClickValue(player, buttonDef)
	currencyService.AddCash(player, earned, "ManualMine")
	print(
		("%s clicked %s for %s (%s)"):format(
			player.Name,
			buttonDef.DisplayName,
			economyService.FormatCash(earned),
			source
		)
	)
	if state then
		setTycoonEconomyAttributes(state.Tycoon, data)
	end
	if isPlayerInstance(player) and manualMineActivatedRemote then
		manualMineActivatedRemote:FireClient(player, earned)
	end
	return true, "Mined", earned
end

function ButtonService.ActivateMachineInteraction(player, buttonId, interactionId)
	local state = statesByUserId[player.UserId]
	local data = getData(player)
	if not state or not data then
		return false, "NoData"
	end
	local buttonDef = buttonCatalog.GetButton(buttonId)
	if not buttonDef or buttonDef.Kind == "ManualProducer" then
		return false, "UnknownMachine"
	end
	if not isPurchased(data, buttonDef.Id) then
		return false, "NotPurchased"
	end
	local interactionDef = findMachineInteractionDef(buttonDef, interactionId)
	if not interactionDef then
		return false, "UnknownInteraction"
	end

	local interactionKey = getInteractionKey(buttonDef.Id, interactionId)
	local interactionState = state.MachineInteractions[interactionKey]
	local now = os.clock()
	local cooldownEndsAt = state.MachineInteractionCooldowns[interactionKey] or 0
	if now < cooldownEndsAt then
		local remaining = math.max(1, math.ceil(cooldownEndsAt - now))
		local cooldownText = formatInteractionStatus(
			interactionDef.CooldownStatusText or "Cooling down ({cooldown}s)",
			{
				CooldownSeconds = remaining,
				MachineName = buttonDef.DisplayName,
			}
		)
		setInteractionStatus(interactionState, cooldownText)
		return false, "Cooldown", remaining
	end

	local action = interactionDef.Action or {}
	local actionType = action.Type or "IncomeBurst"
	local reward = 0
	local successContext = {
		MachineName = buttonDef.DisplayName,
	}
	local successTemplate = interactionDef.SuccessStatusText or "Assisted cycle: +{cash}"
	local logDetail = ""

	if actionType == "TimedMultiplier" then
		local duration, multiplier = applyTimedMachineBuff(data, interactionKey, interactionDef)
		economyService.GetCurrentIncomePerMinute(data)
		currencyService.SyncPlayerValues(player, data)
		successContext.DurationText = formatDuration(duration)
		successContext.MultiplierText = ("%.2fx"):format(multiplier)
		successTemplate = interactionDef.SuccessStatusText
			or "Boost active: {multiplier} for {duration}"
		logDetail = ("%s for %s"):format(successContext.MultiplierText, successContext.DurationText)
	elseif actionType == "GiveInventoryItem" then
		local itemId = action.ItemId or interactionDef.ItemId
		if not itemId then
			return false, "MissingItemId"
		end
		local count = addMachineInventoryItem(data, itemId, action.Amount or 1)
		currencyService.SyncPlayerValues(player, data)
		successContext.ItemText = action.ItemName or interactionDef.ItemName or itemId
		successContext.ItemCount = count
		successTemplate = interactionDef.SuccessStatusText or "{item} ready ({count})"
		logDetail = ("%s x%d"):format(successContext.ItemText, count)
	elseif actionType == "ConsumeInventoryForTimedMultiplier" then
		local itemId = action.RequiredItemId or action.ItemId or interactionDef.ItemId
		if not itemId then
			return false, "MissingItemId"
		end
		local ok, count = spendMachineInventoryItem(data, itemId, action.Amount or 1)
		if not ok then
			local missingText =
				formatInteractionStatus(interactionDef.MissingItemStatusText or "Need {item}", {
					ItemText = action.ItemName or interactionDef.ItemName or itemId,
					ItemCount = count,
					MachineName = buttonDef.DisplayName,
				})
			setInteractionStatus(interactionState, missingText)
			return false, "MissingItem", count
		end
		local duration, multiplier = applyTimedMachineBuff(data, interactionKey, interactionDef)
		economyService.GetCurrentIncomePerMinute(data)
		currencyService.SyncPlayerValues(player, data)
		successContext.ItemText = action.ItemName or interactionDef.ItemName or itemId
		successContext.ItemCount = count
		successContext.DurationText = formatDuration(duration)
		successContext.MultiplierText = ("%.2fx"):format(multiplier)
		successTemplate = interactionDef.SuccessStatusText
			or "{item} etched: {multiplier} speed for {duration}"
		logDetail = ("%s consumed, %s for %s"):format(
			successContext.ItemText,
			successContext.MultiplierText,
			successContext.DurationText
		)
	else
		reward = calculateMachineInteractionReward(data, interactionDef)
		if reward <= 0 then
			return false, "NoReward"
		end
		currencyService.AddCash(player, reward, "MachineInteraction")
		successContext.CashText = economyService.FormatCash(reward)
		logDetail = successContext.CashText
	end

	setTycoonEconomyAttributes(state.Tycoon, data)

	local successText = formatInteractionStatus(successTemplate, successContext)
	setInteractionStatus(interactionState, successText)

	local cooldown = interactionDef.CooldownSeconds
		or action.CooldownSeconds
		or action.DurationSeconds
		or 20
	state.MachineInteractionCooldowns[interactionKey] = now + cooldown
	task.delay(math.min(cooldown, 1.2), function()
		if statesByUserId[player.UserId] ~= state then
			return
		end
		local cooldownText =
			formatInteractionStatus(interactionDef.CooldownStatusText or "Cycle stabilizing", {
				CooldownSeconds = cooldown,
				MachineName = buttonDef.DisplayName,
			})
		setInteractionStatus(interactionState, cooldownText)
	end)
	task.delay(cooldown, function()
		if statesByUserId[player.UserId] ~= state then
			return
		end
		if os.clock() >= (state.MachineInteractionCooldowns[interactionKey] or 0) then
			economyService.GetCurrentIncomePerMinute(data)
			currencyService.SyncPlayerValues(player, data)
			setTycoonEconomyAttributes(state.Tycoon, data)
			setInteractionStatus(interactionState, interactionState.ReadyText)
		end
	end)

	log(("%s assisted %s.%s for %s"):format(player.Name, buttonDef.Id, interactionId, logDetail))
	return true, "Activated", reward
end

function ButtonService.GetAvailableButtonIds(player)
	local data = getData(player)
	if not data then
		return {}
	end
	local available = {}
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if isAvailable(data, buttonDef) then
			table.insert(available, buttonDef.Id)
		end
	end
	return available
end

function ButtonService.ClearPlayer(player)
	if not player then
		return
	end
	if oreworksService then
		oreworksService.ClearPlayer(player)
	end
	local state = statesByUserId[player.UserId]
	if not state then
		return
	end
	disconnectConnections(state.ButtonConnections)
	disconnectConnections(state.ProductionConnections)
	statesByUserId[player.UserId] = nil
end

return ButtonService
