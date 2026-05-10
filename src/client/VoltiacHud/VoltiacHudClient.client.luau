local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local screenGui = script.Parent

local shared = ReplicatedStorage:WaitForChild("TycoonShared")
local remotes = shared:WaitForChild("Remotes")
local config = shared:WaitForChild("Config")
local requestRebirthRemote = remotes:WaitForChild("RequestRebirth")
local requestUpgradeRemote = remotes:WaitForChild("RequestUpgradePurchase")
local requestRngUnlockRemote = remotes:WaitForChild("RequestRngLayerUnlock")
local requestRngRollRemote = remotes:WaitForChild("RequestRngManualRoll")
local rngActionResultRemote = remotes:WaitForChild("RngActionResult")
local incomeTickEarnedRemote = remotes:FindFirstChild("IncomeTickEarned")

local function requireOptionalConfig(moduleName)
	local module = config:FindFirstChild(moduleName)
	if not module then
		return nil
	end
	local ok, result = pcall(require, module)
	if ok then
		return result
	end
	warn(("[VoltiacHudClient] Failed to require %s: %s"):format(moduleName, tostring(result)))
	return nil
end

local buttonCatalog = requireOptionalConfig("ButtonCatalog")
local upgradeCatalog = requireOptionalConfig("UpgradeCatalog")
local economyConfig = requireOptionalConfig("EconomyConfig")
local rngConfig = requireOptionalConfig("RngConfig")
local oreworksConfig = requireOptionalConfig("OreworksConfig")

screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 20
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

for _, childName in ipairs({ "Panel", "UpgradePanel", "RngPanel", "TabPanel" }) do
	local existing = screenGui:FindFirstChild(childName)
	if existing then
		existing:Destroy()
	end
end

local function formatNumber(value)
	value = tonumber(value) or 0
	local absValue = math.abs(value)
	if absValue >= 1000000000 then
		return string.format("%.1fB", value / 1000000000)
	elseif absValue >= 1000000 then
		return string.format("%.1fM", value / 1000000)
	elseif absValue >= 1000 then
		return string.format("%.1fK", value / 1000)
	end
	return tostring(math.floor(value + 0.5))
end

local function makeCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local frame = Instance.new("Frame")
frame.Name = "Panel"
frame.AnchorPoint = Vector2.new(0, 0)
frame.Position = UDim2.fromOffset(16, 64)
frame.Size = UDim2.fromOffset(230, 230)
frame.BackgroundColor3 = Color3.fromRGB(10, 14, 18)
frame.BackgroundTransparency = 0.12
frame.BorderSizePixel = 0
frame.Parent = screenGui
makeCorner(frame, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(0, 230, 255)
stroke.Thickness = 1
stroke.Transparency = 0.25
stroke.Parent = frame

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 10)
padding.PaddingBottom = UDim.new(0, 10)
padding.PaddingLeft = UDim.new(0, 12)
padding.PaddingRight = UDim.new(0, 12)
padding.Parent = frame

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)
layout.Parent = frame

local function makeLabel(name, order, textSize, color, parent)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 22)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = ""
	label.Parent = parent or frame
	return label
end

local cashLabel = makeLabel("Cash", 1, 18, Color3.fromRGB(235, 255, 246))
local rebirthLabel = makeLabel("Rebirths", 2, 15, Color3.fromRGB(190, 236, 255))
local rebirthPointsLabel = makeLabel("RebirthPoints", 3, 15, Color3.fromRGB(225, 205, 255))
local voltageLabel = makeLabel("Voltage", 4, 14, Color3.fromRGB(245, 240, 108))
local passiveLabel = makeLabel("Passive", 5, 14, Color3.fromRGB(160, 210, 220))
local maxLabel = makeLabel("MaxIncome", 6, 13, Color3.fromRGB(140, 190, 200))
local costLabel = makeLabel("RebirthCost", 7, 14, Color3.fromRGB(255, 225, 160))

local rebirthButton = Instance.new("TextButton")
rebirthButton.Name = "RebirthButton"
rebirthButton.LayoutOrder = 8
rebirthButton.Size = UDim2.new(1, 0, 0, 34)
rebirthButton.BackgroundColor3 = Color3.fromRGB(0, 164, 190)
rebirthButton.BorderSizePixel = 0
rebirthButton.Font = Enum.Font.GothamBold
rebirthButton.TextColor3 = Color3.fromRGB(245, 255, 255)
rebirthButton.TextSize = 14
rebirthButton.Text = "REBIRTH"
rebirthButton.AutoButtonColor = true
rebirthButton.Parent = frame
makeCorner(rebirthButton, 6)

local TAB_PANEL_WIDTH = 470
local TAB_PANEL_COLLAPSED_HEIGHT = 48
local TAB_PANEL_EXPANDED_HEIGHT = 320
local TAB_TWEEN_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local activeTab = nil
local isTabPanelOpen = false
local tabButtons = {}
local tabContents = {}
local refreshStatusTab

local tabPanel = Instance.new("Frame")
tabPanel.Name = "TabPanel"
tabPanel.AnchorPoint = Vector2.new(0, 1)
tabPanel.Position = UDim2.new(0, 16, 1, -16)
tabPanel.Size = UDim2.fromOffset(TAB_PANEL_WIDTH, TAB_PANEL_COLLAPSED_HEIGHT)
tabPanel.BackgroundColor3 = Color3.fromRGB(12, 12, 20)
tabPanel.BackgroundTransparency = 0.08
tabPanel.BorderSizePixel = 0
tabPanel.ClipsDescendants = true
tabPanel.Parent = screenGui
makeCorner(tabPanel, 8)

local tabStroke = Instance.new("UIStroke")
tabStroke.Color = Color3.fromRGB(170, 132, 255)
tabStroke.Thickness = 1
tabStroke.Transparency = 0.25
tabStroke.Parent = tabPanel

local tabPadding = Instance.new("UIPadding")
tabPadding.PaddingTop = UDim.new(0, 10)
tabPadding.PaddingBottom = UDim.new(0, 10)
tabPadding.PaddingLeft = UDim.new(0, 12)
tabPadding.PaddingRight = UDim.new(0, 12)
tabPadding.Parent = tabPanel

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Vertical
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 8)
tabLayout.Parent = tabPanel

local tabBar = Instance.new("Frame")
tabBar.Name = "Tabs"
tabBar.LayoutOrder = 1
tabBar.BackgroundTransparency = 1
tabBar.Size = UDim2.new(1, 0, 0, 32)
tabBar.Parent = tabPanel

local tabBarLayout = Instance.new("UIListLayout")
tabBarLayout.FillDirection = Enum.FillDirection.Horizontal
tabBarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
tabBarLayout.VerticalAlignment = Enum.VerticalAlignment.Center
tabBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabBarLayout.Padding = UDim.new(0, 6)
tabBarLayout.Parent = tabBar

local tabContentFrame = Instance.new("Frame")
tabContentFrame.Name = "Content"
tabContentFrame.LayoutOrder = 2
tabContentFrame.BackgroundTransparency = 1
tabContentFrame.Size = UDim2.new(1, 0, 1, -40)
tabContentFrame.Visible = false
tabContentFrame.Parent = tabPanel

local function paintTabButtons()
	for name, content in pairs(tabContents) do
		content.Visible = isTabPanelOpen and name == activeTab
	end
	for name, button in pairs(tabButtons) do
		button.BackgroundColor3 = isTabPanelOpen
				and name == activeTab
				and Color3.fromRGB(72, 60, 112)
			or Color3.fromRGB(34, 42, 56)
	end
end

local tabCloseButton = Instance.new("TextButton")
tabCloseButton.Name = "CloseTabs"
tabCloseButton.LayoutOrder = 99
tabCloseButton.Size = UDim2.fromOffset(30, 28)
tabCloseButton.BackgroundColor3 = Color3.fromRGB(82, 44, 64)
tabCloseButton.BorderSizePixel = 0
tabCloseButton.Font = Enum.Font.GothamBold
tabCloseButton.Text = "X"
tabCloseButton.TextColor3 = Color3.fromRGB(255, 235, 245)
tabCloseButton.TextSize = 12
tabCloseButton.Visible = false
tabCloseButton.AutoButtonColor = true
tabCloseButton.Parent = tabBar
makeCorner(tabCloseButton, 6)

local function animateTabPanel(open)
	local targetHeight = open and TAB_PANEL_EXPANDED_HEIGHT or TAB_PANEL_COLLAPSED_HEIGHT
	TweenService:Create(tabPanel, TAB_TWEEN_INFO, {
		Size = UDim2.fromOffset(TAB_PANEL_WIDTH, targetHeight),
	}):Play()
end

local function closeTabPanel()
	isTabPanelOpen = false
	tabContentFrame.Visible = false
	tabCloseButton.Visible = false
	animateTabPanel(false)
	paintTabButtons()
end

local function setActiveTab(tabName)
	if isTabPanelOpen and activeTab == tabName then
		closeTabPanel()
		return
	end

	activeTab = tabName
	isTabPanelOpen = true
	tabContentFrame.Visible = true
	tabCloseButton.Visible = true
	animateTabPanel(true)
	paintTabButtons()
	if tabName == "Status" and refreshStatusTab then
		refreshStatusTab()
	end
end

tabCloseButton.Activated:Connect(closeTabPanel)

local function makeTabButton(name, order)
	local button = Instance.new("TextButton")
	button.Name = "Tab_" .. name
	button.LayoutOrder = order
	button.Size = UDim2.fromOffset(92, 28)
	button.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.Text = name
	button.TextColor3 = Color3.fromRGB(245, 255, 255)
	button.TextSize = 12
	button.AutoButtonColor = true
	button.Parent = tabBar
	makeCorner(button, 6)
	button.Activated:Connect(function()
		setActiveTab(name)
	end)
	tabButtons[name] = button
	return button
end

local function makeContentFrame(name)
	local content = Instance.new("Frame")
	content.Name = name .. "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 1)
	content.Visible = false
	content.Parent = tabContentFrame
	tabContents[name] = content
	return content
end

makeTabButton("Shop", 1)
makeTabButton("RNG", 2)
makeTabButton("Status", 3)

local upgradePanel = makeContentFrame("Shop")

local upgradeLayout = Instance.new("UIListLayout")
upgradeLayout.FillDirection = Enum.FillDirection.Vertical
upgradeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
upgradeLayout.SortOrder = Enum.SortOrder.LayoutOrder
upgradeLayout.Padding = UDim.new(0, 6)
upgradeLayout.Parent = upgradePanel

local upgradeTitle = makeLabel("UpgradeTitle", 1, 16, Color3.fromRGB(245, 238, 255), upgradePanel)
upgradeTitle.Text = "Rebirth Shop"

local upgradePointsLabel =
	makeLabel("UpgradePoints", 2, 14, Color3.fromRGB(225, 205, 255), upgradePanel)

local upgradesList = Instance.new("ScrollingFrame")
upgradesList.Name = "Upgrades"
upgradesList.LayoutOrder = 3
upgradesList.BackgroundTransparency = 1
upgradesList.BorderSizePixel = 0
upgradesList.Size = UDim2.new(1, 0, 1, -52)
upgradesList.CanvasSize = UDim2.fromOffset(0, 0)
upgradesList.ScrollBarThickness = 5
upgradesList.ScrollingDirection = Enum.ScrollingDirection.Y
upgradesList.Parent = upgradePanel

local upgradesLayout = Instance.new("UIListLayout")
upgradesLayout.FillDirection = Enum.FillDirection.Vertical
upgradesLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
upgradesLayout.SortOrder = Enum.SortOrder.LayoutOrder
upgradesLayout.Padding = UDim.new(0, 6)
upgradesLayout.Parent = upgradesList
upgradesLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	upgradesList.CanvasSize = UDim2.fromOffset(0, upgradesLayout.AbsoluteContentSize.Y + 8)
end)

local upgradeRows = {}

local rngPanel = makeContentFrame("RNG")

local rngLayout = Instance.new("UIListLayout")
rngLayout.FillDirection = Enum.FillDirection.Vertical
rngLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
rngLayout.SortOrder = Enum.SortOrder.LayoutOrder
rngLayout.Padding = UDim.new(0, 6)
rngLayout.Parent = rngPanel

local rngTitle = makeLabel("RngTitle", 1, 16, Color3.fromRGB(255, 238, 190), rngPanel)
rngTitle.Text = "RNG Layer"

local rngPointsLabel = makeLabel("RngPoints", 2, 14, Color3.fromRGB(190, 236, 255), rngPanel)
local rngStatusLabel = makeLabel("RngStatus", 3, 13, Color3.fromRGB(215, 225, 235), rngPanel)
local rngResultLabel = makeLabel("RngResult", 4, 12, Color3.fromRGB(155, 245, 255), rngPanel)
rngResultLabel.Size = UDim2.new(1, 0, 0, 32)
rngResultLabel.TextWrapped = true

local rngButton = Instance.new("TextButton")
rngButton.Name = "RngActionButton"
rngButton.LayoutOrder = 5
rngButton.Size = UDim2.new(1, 0, 0, 34)
rngButton.BackgroundColor3 = Color3.fromRGB(140, 88, 28)
rngButton.BorderSizePixel = 0
rngButton.Font = Enum.Font.GothamBold
rngButton.TextColor3 = Color3.fromRGB(255, 248, 235)
rngButton.TextSize = 13
rngButton.AutoButtonColor = true
rngButton.Parent = rngPanel
makeCorner(rngButton, 6)

local latestRngResultText = ""
local selectedStatusButtonId = nil
local statusRows = {}

local statusPanel = makeContentFrame("Status")

local statusLayout = Instance.new("UIListLayout")
statusLayout.FillDirection = Enum.FillDirection.Horizontal
statusLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
statusLayout.VerticalAlignment = Enum.VerticalAlignment.Top
statusLayout.SortOrder = Enum.SortOrder.LayoutOrder
statusLayout.Padding = UDim.new(0, 10)
statusLayout.Parent = statusPanel

local statusList = Instance.new("ScrollingFrame")
statusList.Name = "MachineList"
statusList.LayoutOrder = 1
statusList.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
statusList.BackgroundTransparency = 0.12
statusList.BorderSizePixel = 0
statusList.Size = UDim2.new(0, 180, 1, 0)
statusList.CanvasSize = UDim2.fromOffset(0, 0)
statusList.ScrollBarThickness = 5
statusList.ScrollingDirection = Enum.ScrollingDirection.Y
statusList.Parent = statusPanel
makeCorner(statusList, 6)

local statusListPadding = Instance.new("UIPadding")
statusListPadding.PaddingTop = UDim.new(0, 6)
statusListPadding.PaddingBottom = UDim.new(0, 6)
statusListPadding.PaddingLeft = UDim.new(0, 6)
statusListPadding.PaddingRight = UDim.new(0, 6)
statusListPadding.Parent = statusList

local statusListLayout = Instance.new("UIListLayout")
statusListLayout.FillDirection = Enum.FillDirection.Vertical
statusListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
statusListLayout.SortOrder = Enum.SortOrder.LayoutOrder
statusListLayout.Padding = UDim.new(0, 5)
statusListLayout.Parent = statusList
statusListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	statusList.CanvasSize = UDim2.fromOffset(0, statusListLayout.AbsoluteContentSize.Y + 12)
end)

local statusDetails = Instance.new("Frame")
statusDetails.Name = "Details"
statusDetails.LayoutOrder = 2
statusDetails.BackgroundTransparency = 1
statusDetails.Size = UDim2.new(1, -190, 1, 0)
statusDetails.Parent = statusPanel

local statusDetailsLayout = Instance.new("UIListLayout")
statusDetailsLayout.FillDirection = Enum.FillDirection.Vertical
statusDetailsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
statusDetailsLayout.SortOrder = Enum.SortOrder.LayoutOrder
statusDetailsLayout.Padding = UDim.new(0, 6)
statusDetailsLayout.Parent = statusDetails

local statusTitle = makeLabel("StatusTitle", 1, 16, Color3.fromRGB(245, 255, 255), statusDetails)
local statusKind = makeLabel("StatusKind", 2, 13, Color3.fromRGB(190, 236, 255), statusDetails)
local statusStats = makeLabel("StatusStats", 3, 12, Color3.fromRGB(215, 225, 235), statusDetails)
statusStats.Size = UDim2.new(1, 0, 1, -62)
statusStats.TextWrapped = true
statusStats.TextYAlignment = Enum.TextYAlignment.Top

local function makeUpgradeHeader(category, order)
	local label = Instance.new("TextLabel")
	label.Name = "Category_" .. category.Id
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -8, 0, 20)
	label.Font = Enum.Font.GothamBold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(180, 224, 255)
	label.Text = category.DisplayName
	label.Parent = upgradesList
	return label
end

local function makeUpgradeButton(upgrade, order)
	local button = Instance.new("TextButton")
	button.Name = "Upgrade_" .. upgrade.Id
	button.LayoutOrder = order
	button.Size = UDim2.new(1, -8, 0, 34)
	button.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.TextColor3 = Color3.fromRGB(245, 255, 255)
	button.TextSize = 12
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.AutoButtonColor = true
	button.Parent = upgradesList
	makeCorner(button, 6)
	button.Activated:Connect(function()
		requestUpgradeRemote:FireServer(upgrade.Id)
	end)
	upgradeRows[upgrade.Id] = button
	return button
end

if upgradeCatalog then
	local order = 1
	for _, category in ipairs(upgradeCatalog.GetCategories()) do
		makeUpgradeHeader(category, order)
		order += 1
		for _, upgrade in ipairs(upgradeCatalog.GetByCategory(category.Id)) do
			makeUpgradeButton(upgrade, order)
			order += 1
		end
	end
end

local function getUpgradeLevel(upgradeId)
	return player:GetAttribute("Upgrade_" .. upgradeId) or 0
end

local function getNextUpgradeCost(upgrade)
	local level = getUpgradeLevel(upgrade.Id)
	if level >= upgrade.MaxLevel then
		return nil, level
	end
	if upgradeCatalog and type(upgradeCatalog.GetNextCost) == "function" then
		return upgradeCatalog.GetNextCost(upgrade.Id, level), level
	end
	return upgrade.Costs[level + 1], level
end

local function refreshUpgradePanel(rebirthPoints)
	upgradePointsLabel.Text = "RP: " .. tostring(rebirthPoints)
	if not upgradeCatalog then
		return
	end
	for _, upgrade in ipairs(upgradeCatalog.GetUpgrades()) do
		local button = upgradeRows[upgrade.Id]
		if button then
			local cost, level = getNextUpgradeCost(upgrade)
			local levelText = upgradeCatalog.GetLevelText(upgrade.Id, level)
			if cost then
				local canBuy = rebirthPoints >= cost
				button.Text =
					string.format("%s  %s  Cost: %d RP", upgrade.DisplayName, levelText, cost)
				button.BackgroundColor3 = canBuy and Color3.fromRGB(72, 60, 112)
					or Color3.fromRGB(34, 42, 56)
				button.Active = canBuy
				button.AutoButtonColor = canBuy
			else
				button.Text = string.format("%s  %s  MAX", upgrade.DisplayName, levelText)
				button.BackgroundColor3 = Color3.fromRGB(38, 58, 48)
				button.Active = false
				button.AutoButtonColor = false
			end
		end
	end
end

local function refreshRngPanel(rebirthPoints, rngPoints, rngUnlocked)
	local unlockCost = rngConfig and rngConfig.UnlockRebirthPointCost or 3
	rngPointsLabel.Text = "RNG Points: " .. tostring(rngPoints)
	rngStatusLabel.Text = rngUnlocked and "Unlocked: RNG Core online"
		or ("Locked: " .. tostring(unlockCost) .. " RP")
	rngResultLabel.Text = latestRngResultText

	if rngUnlocked then
		rngButton.Text = "ROLL  +1 RNG"
		rngButton.BackgroundColor3 = Color3.fromRGB(140, 88, 28)
		rngButton.Active = true
		rngButton.AutoButtonColor = true
	else
		local canUnlock = rebirthPoints >= unlockCost
		rngButton.Text = "UNLOCK  " .. tostring(unlockCost) .. " RP"
		rngButton.BackgroundColor3 = canUnlock and Color3.fromRGB(140, 88, 28)
			or Color3.fromRGB(64, 52, 48)
		rngButton.Active = canUnlock
		rngButton.AutoButtonColor = canUnlock
	end
end

local function estimateButtonCost(buttonDef)
	if buttonDef.FixedCost then
		return buttonDef.FixedCost
	end
	local index = buttonDef.ButtonIndex or 1
	local total = math.max(buttonDef.TotalButtonsInLayer or 1, 1)
	local paybackMinutes = 1 + math.clamp(index / total, 0, 1) * 4
	local baselineIncome =
		math.max(50, (buttonDef.MinimumCost or 25) / math.max(paybackMinutes, 0.001))
	return math.max(buttonDef.MinimumCost or 25, baselineIncome * paybackMinutes)
end

local function calculateMaxIncome(cashMultiplier, speedMultiplier)
	if not buttonCatalog or type(buttonCatalog.GetButtons) ~= "function" then
		return 0
	end

	local simBaseIncome = 0
	local simGlobalMultiplier = 1
	for _, buttonDef in ipairs(buttonCatalog.GetButtons()) do
		if buttonDef.Kind == "Producer" then
			local incomeGain = buttonDef.FixedBaseIncomePerMinute
			if not incomeGain then
				local total = math.max(buttonDef.TotalButtonsInLayer or 1, 1)
				local paybackMinutes = 1
					+ math.clamp((buttonDef.ButtonIndex or total) / total, 0, 1) * 4
				incomeGain = estimateButtonCost(buttonDef) / math.max(paybackMinutes, 0.001)
			end
			simBaseIncome += incomeGain
		elseif buttonDef.Kind == "Upgrader" then
			local tier = buttonDef.UpgraderTier or 0
			local upgraderMult = buttonDef.UpgraderMultiplier or (1.10 + tier * 0.05)
			simGlobalMultiplier *= upgraderMult
		end
	end

	return simBaseIncome * cashMultiplier * simGlobalMultiplier * speedMultiplier
end

local function getButtonDef(buttonId)
	if not buttonCatalog or type(buttonCatalog.GetButton) ~= "function" then
		return nil
	end
	return buttonCatalog.GetButton(buttonId)
end

local function getPaybackMinutes(buttonDef)
	local paybackConfig = economyConfig and economyConfig.PaybackMinutes
	local minimum = paybackConfig and paybackConfig.Minimum or 1
	local maximum = paybackConfig and paybackConfig.Maximum or 5
	local total = math.max(buttonDef.TotalButtonsInLayer or 1, 1)
	local alpha = math.clamp((buttonDef.ButtonIndex or total) / total, 0, 1)
	return minimum + (maximum - minimum) * alpha
end

local function getProducerTierMultiplier(tier)
	if rngConfig and type(rngConfig.GetTierMultiplier) == "function" then
		return rngConfig.GetTierMultiplier(tier)
	end
	return 1 + math.max(tier or 0, 0) * 0.1
end

local function getCashMultiplier()
	return player:GetAttribute("CashMultiplier") or 1
end

local function getGlobalUpgraderMultiplier()
	return player:GetAttribute("GlobalUpgraderMultiplier") or 1
end

local function getProductionSpeedMultiplier()
	local replicatedMultiplier = player:GetAttribute("ProductionSpeedMultiplier")
	if type(replicatedMultiplier) == "number" and replicatedMultiplier > 0 then
		return replicatedMultiplier
	end
	local fasterDroppersLevel = player:GetAttribute("Upgrade_FasterDroppers") or 0
	local speedPerLevel = economyConfig and economyConfig.ProductionSpeedPerLevel or 0.05
	return 1 + fasterDroppersLevel * speedPerLevel
end

local function getIncomeTickSeconds()
	return economyConfig and economyConfig.IncomeTickSeconds or 1
end

local function getProducerBaseIncomePerMinute(buttonDef, model)
	local modelValue = model and model:GetAttribute("BaseIncomePerMinute")
	if type(modelValue) == "number" and modelValue > 0 then
		return modelValue
	end

	local tier = model and model:GetAttribute("ProducerTier") or 0
	local tierMultiplier = model and model:GetAttribute("ProducerTierMultiplier")
		or getProducerTierMultiplier(tier)
	local baseIncome = buttonDef.FixedBaseIncomePerMinute
	if not baseIncome then
		local estimatedCost = estimateButtonCost(buttonDef)
		baseIncome = estimatedCost / math.max(getPaybackMinutes(buttonDef), 0.001)
	end
	return baseIncome * tierMultiplier
end

local function getProducerCurrentIncomePerMinute(buttonDef, model)
	local modelValue = model and model:GetAttribute("CurrentIncomePerMinute")
	if type(modelValue) == "number" and modelValue > 0 then
		return modelValue
	end
	return getProducerBaseIncomePerMinute(buttonDef, model)
		* getCashMultiplier()
		* getGlobalUpgraderMultiplier()
		* getProductionSpeedMultiplier()
end

local function getManualBaseClickValue(buttonDef)
	return buttonDef.ManualCashPerClick
		or (economyConfig and economyConfig.ManualMineBaseCashPerClick)
		or 0
end

local function getManualCurrentClickValue(buttonDef)
	local value = getManualBaseClickValue(buttonDef)
		* getCashMultiplier()
		* getGlobalUpgraderMultiplier()
	return math.max(1, math.floor(value + 0.5))
end

local function getActiveTycoon()
	local activeTycoons = Workspace:FindFirstChild("ActiveTycoons")
	if not activeTycoons then
		return nil
	end
	for _, tycoon in ipairs(activeTycoons:GetChildren()) do
		if tycoon:GetAttribute("OwnerUserId") == player.UserId then
			return tycoon
		end
	end
	return nil
end

local function getOwnedMachineInfos()
	local tycoon = getActiveTycoon()
	local productionFolder = tycoon and tycoon:FindFirstChild("Production")
	if not productionFolder then
		return {}
	end

	local infos = {}
	for _, model in ipairs(productionFolder:GetChildren()) do
		local buttonId = model:GetAttribute("ButtonId")
		if type(buttonId) == "string" then
			local buttonDef = getButtonDef(buttonId)
			table.insert(infos, {
				ButtonId = buttonId,
				ButtonDef = buttonDef,
				Model = model,
				Order = buttonDef and buttonDef.Order or 999,
			})
		end
	end

	table.sort(infos, function(a, b)
		return a.Order < b.Order
	end)
	return infos
end

local function clearStatusRows()
	for _, row in pairs(statusRows) do
		row:Destroy()
	end
	table.clear(statusRows)
end

local function formatRequirements(buttonDef)
	local requirements = buttonDef and buttonDef.Requires or {}
	if #requirements == 0 then
		return "None"
	end
	return table.concat(requirements, ", ")
end

local function formatInteractions(buttonDef)
	local interactions = buttonDef and buttonDef.MachineInteractions or {}
	if #interactions == 0 then
		return "None"
	end
	local names = {}
	for _, interaction in ipairs(interactions) do
		table.insert(names, interaction.DisplayName or interaction.Id or "Interaction")
	end
	return table.concat(names, ", ")
end

local function getMachineStatsText(info)
	local buttonDef = info.ButtonDef
	local model = info.Model
	if not buttonDef then
		return "Missing catalog entry for " .. info.ButtonId
	end

	local lines = {
		"Button ID: " .. buttonDef.Id,
		"Requires: " .. formatRequirements(buttonDef),
		"Model: " .. (model.Name or "Unknown"),
	}
	if buttonDef.OreworksRole then
		table.insert(lines, "Oreworks Role: " .. buttonDef.OreworksRole)
	end

	if buttonDef.Kind == "Producer" then
		local tier = model:GetAttribute("ProducerTier") or 0
		local tierMultiplier = model:GetAttribute("ProducerTierMultiplier")
			or getProducerTierMultiplier(tier)
		local baseIncome = getProducerBaseIncomePerMinute(buttonDef, model)
		local currentIncome = getProducerCurrentIncomePerMinute(buttonDef, model)
		local tickValue = currentIncome * (getIncomeTickSeconds() / 60)
		table.insert(lines, ("RNG Tier: %d (%.2fx)"):format(tier, tierMultiplier))
		table.insert(lines, "Estimated Cost: $" .. formatNumber(estimateButtonCost(buttonDef)))
		table.insert(lines, "Base Income: $" .. formatNumber(baseIncome) .. "/min")
		table.insert(lines, "Current Value: $" .. formatNumber(currentIncome) .. "/min")
		table.insert(lines, "Current Tick: +" .. formatNumber(tickValue))
		if buttonDef.OreworksRole == "Dropper" and oreworksConfig then
			table.insert(
				lines,
				"Voltage Cost: "
					.. tostring(oreworksConfig.Dropper.VoltageCostPerRoll or 0)
					.. " Voltage/roll"
			)
		end
	elseif buttonDef.Kind == "Upgrader" then
		local tier = buttonDef.UpgraderTier or 0
		local multiplier = buttonDef.UpgraderMultiplier or (1.10 + tier * 0.05)
		table.insert(lines, ("Upgrader Tier: %d"):format(tier))
		table.insert(lines, ("Global Multiplier: %.2fx"):format(multiplier))
		table.insert(
			lines,
			("Current Value: %.2fx total output"):format(getGlobalUpgraderMultiplier())
		)
	elseif buttonDef.Kind == "ManualProducer" then
		table.insert(lines, "Base Click: $" .. formatNumber(getManualBaseClickValue(buttonDef)))
		table.insert(
			lines,
			"Current Value: $" .. formatNumber(getManualCurrentClickValue(buttonDef)) .. "/click"
		)
		table.insert(lines, "Click Cap: " .. tostring(buttonDef.MaxClicksPerSecond or 0) .. "/sec")
	elseif buttonDef.Kind == "ZoneUnlock" then
		table.insert(lines, "Zone: " .. tostring(buttonDef.ZoneId or buttonDef.Id))
		table.insert(lines, "Current Value: Unlocked")
	elseif buttonDef.OreworksRole then
		table.insert(lines, "Current Value: Oreworks infrastructure")
	end

	table.insert(lines, "Interactions: " .. formatInteractions(buttonDef))
	if info.ButtonId == "CrushingMill" or info.ButtonId == "CopperSorter" then
		table.insert(lines, "Flux Blocks: " .. tostring(player:GetAttribute("FluxBlocks") or 0))
	end
	table.insert(lines, "Template: " .. table.concat(buttonDef.ModelTemplatePath or {}, "."))
	return table.concat(lines, "\n")
end

local function updateStatusDetails(infos)
	local selectedInfo = nil
	for _, info in ipairs(infos) do
		if info.ButtonId == selectedStatusButtonId then
			selectedInfo = info
			break
		end
	end
	if not selectedInfo then
		selectedInfo = infos[1]
		selectedStatusButtonId = selectedInfo and selectedInfo.ButtonId or nil
	end

	if not selectedInfo then
		statusTitle.Text = "No Machines Built"
		statusKind.Text = "Buy a machine to inspect it here."
		statusStats.Text = ""
		return
	end

	local buttonDef = selectedInfo.ButtonDef
	statusTitle.Text = buttonDef and buttonDef.DisplayName or selectedInfo.ButtonId
	statusKind.Text = buttonDef and buttonDef.Kind or "Unknown"
	statusStats.Text = getMachineStatsText(selectedInfo)
end

refreshStatusTab = function()
	local infos = getOwnedMachineInfos()
	clearStatusRows()

	for order, info in ipairs(infos) do
		local buttonDef = info.ButtonDef
		local row = Instance.new("TextButton")
		row.Name = "Machine_" .. info.ButtonId
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -2, 0, 32)
		row.BackgroundColor3 = info.ButtonId == selectedStatusButtonId
				and Color3.fromRGB(72, 60, 112)
			or Color3.fromRGB(34, 42, 56)
		row.BorderSizePixel = 0
		row.Font = Enum.Font.GothamMedium
		row.Text = buttonDef and buttonDef.DisplayName or info.ButtonId
		row.TextColor3 = Color3.fromRGB(245, 255, 255)
		row.TextSize = 12
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.AutoButtonColor = true
		row.Parent = statusList
		makeCorner(row, 6)
		row.Activated:Connect(function()
			selectedStatusButtonId = info.ButtonId
			refreshStatusTab()
		end)
		statusRows[info.ButtonId] = row
	end

	updateStatusDetails(infos)
	for buttonId, row in pairs(statusRows) do
		row.BackgroundColor3 = buttonId == selectedStatusButtonId and Color3.fromRGB(72, 60, 112)
			or Color3.fromRGB(34, 42, 56)
	end
end

local function getMachinePopupAdornee(model)
	if not model then
		return nil
	end
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function showEarnedPopup(model, amount)
	amount = tonumber(amount) or 0
	if amount <= 0 then
		return
	end

	local adornee = getMachinePopupAdornee(model)
	if not adornee then
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "EarnedPopup"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 80
	gui.Size = UDim2.fromOffset(110, 34)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = "+" .. formatNumber(math.max(amount, 1))
	label.TextColor3 = Color3.fromRGB(120, 255, 190)
	label.TextStrokeColor3 = Color3.fromRGB(8, 16, 14)
	label.TextStrokeTransparency = 0.15
	label.TextScaled = true
	label.Parent = gui

	TweenService
		:Create(gui, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			StudsOffset = Vector3.new(0, 5.8, 0),
		})
		:Play()
	TweenService
		:Create(label, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		:Play()
	task.delay(0.9, function()
		if gui then
			gui:Destroy()
		end
	end)
end

local function showPopupForButton(buttonId, amount)
	for _, info in ipairs(getOwnedMachineInfos()) do
		if info.ButtonId == buttonId then
			showEarnedPopup(info.Model, amount)
			return
		end
	end
end

local function showPassiveTickPopups(totalGain)
	totalGain = tonumber(totalGain) or 0
	if totalGain <= 0 then
		return
	end

	local producers = {}
	local totalCurrentIncome = 0
	for _, info in ipairs(getOwnedMachineInfos()) do
		local buttonDef = info.ButtonDef
		if buttonDef and buttonDef.Kind == "Producer" then
			local currentIncome = getProducerCurrentIncomePerMinute(buttonDef, info.Model)
			if currentIncome > 0 then
				table.insert(producers, {
					Model = info.Model,
					CurrentIncome = currentIncome,
				})
				totalCurrentIncome += currentIncome
			end
		end
	end

	if totalCurrentIncome <= 0 then
		return
	end

	for _, producer in ipairs(producers) do
		local share = producer.CurrentIncome / totalCurrentIncome
		showEarnedPopup(producer.Model, totalGain * share)
	end
end

local latestCash = nil
local latestIncome = nil

local function update()
	local cash = latestCash or player:GetAttribute("Cash") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	local rebirthPoints = player:GetAttribute("RebirthPoints") or 0
	local rngPoints = player:GetAttribute("RngPoints") or 0
	local voltage = player:GetAttribute("Voltage") or 0
	local voltageCapacity = player:GetAttribute("VoltageCapacity") or 0
	local rngUnlocked = player:GetAttribute("RngLayerUnlocked") == true
	local income = latestIncome or player:GetAttribute("IncomePerMinute") or 0
	local rebirthCost = player:GetAttribute("RebirthCost") or 0
	local targetMinutes = player:GetAttribute("TargetRebirthMinutes") or 60
	local cashMultiplier = getCashMultiplier()
	local speedMultiplier = getProductionSpeedMultiplier()
	local maxIncome = calculateMaxIncome(cashMultiplier, speedMultiplier)

	cashLabel.Text = "Cash: $" .. formatNumber(cash)
	rebirthLabel.Text = "Rebirths: " .. tostring(rebirths)
	rebirthPointsLabel.Text = "Rebirth Points: " .. tostring(rebirthPoints)
	voltageLabel.Text = "Voltage: " .. formatNumber(voltage) .. "/" .. formatNumber(voltageCapacity)
	refreshUpgradePanel(rebirthPoints)
	refreshRngPanel(rebirthPoints, rngPoints, rngUnlocked)
	passiveLabel.Text = "Passive: $" .. formatNumber(income) .. "/min"
	maxLabel.Text = "Max: $" .. formatNumber(maxIncome) .. "/min"
	costLabel.Text = "Rebirth: $"
		.. formatNumber(rebirthCost)
		.. "  Target: "
		.. tostring(math.floor(targetMinutes + 0.5))
		.. "m"

	local canRebirth = cash >= rebirthCost and rebirthCost > 0
	rebirthButton.BackgroundColor3 = canRebirth and Color3.fromRGB(0, 164, 190)
		or Color3.fromRGB(62, 79, 86)
	rebirthButton.Text = canRebirth and "REBIRTH READY" or "REBIRTH"
	if isTabPanelOpen and activeTab == "Status" and refreshStatusTab then
		refreshStatusTab()
	end
end

for _, attributeName in ipairs({
	"Cash",
	"Rebirths",
	"RebirthPoints",
	"RngPoints",
	"Voltage",
	"VoltageCapacity",
	"RngLayerUnlocked",
	"RngLastRollTier",
	"RngLastRollButtonId",
	"IncomePerMinute",
	"CashMultiplier",
	"GlobalUpgraderMultiplier",
	"ProductionSpeedMultiplier",
	"FluxBlocks",
	"Upgrade_FasterDroppers",
	"RebirthCost",
	"TargetRebirthMinutes",
}) do
	player:GetAttributeChangedSignal(attributeName):Connect(function()
		if attributeName == "Cash" then
			latestCash = nil
		elseif attributeName == "IncomePerMinute" then
			latestIncome = nil
		end
		update()
	end)
end

local cashChangedRemote = remotes:FindFirstChild("CashChanged")
if cashChangedRemote then
	cashChangedRemote.OnClientEvent:Connect(function(cash, incomePerMinute)
		latestCash = cash
		latestIncome = incomePerMinute
		update()
	end)
end

if incomeTickEarnedRemote then
	incomeTickEarnedRemote.OnClientEvent:Connect(function(totalGain)
		showPassiveTickPopups(totalGain)
	end)
end

local manualMineActivatedRemote = remotes:FindFirstChild("ManualMineActivated")
if manualMineActivatedRemote then
	manualMineActivatedRemote.OnClientEvent:Connect(function(earned)
		showPopupForButton("ManualMine", earned)
	end)
end

for _, remoteName in ipairs({
	"ManualMineActivated",
	"ButtonPurchased",
	"PurchaseFailed",
	"RebirthCompleted",
	"RebirthFailed",
	"UpgradePurchased",
	"UpgradePurchaseFailed",
	"RngActionResult",
}) do
	local remote = remotes:FindFirstChild(remoteName)
	if remote then
		remote.OnClientEvent:Connect(function()
			update()
		end)
	end
end

rebirthButton.Activated:Connect(function()
	requestRebirthRemote:FireServer()
end)

rngButton.Activated:Connect(function()
	local rngUnlocked = player:GetAttribute("RngLayerUnlocked") == true
	if rngUnlocked then
		requestRngRollRemote:FireServer()
	else
		requestRngUnlockRemote:FireServer()
	end
end)

rngActionResultRemote.OnClientEvent:Connect(function(result)
	if type(result) ~= "table" then
		update()
		return
	end

	if result.DisplayName and result.CurrentTier then
		latestRngResultText = ("%s: Tier %d"):format(result.DisplayName, result.CurrentTier)
	elseif result.Message then
		latestRngResultText = tostring(result.Message)
	end
	update()
end)

closeTabPanel()
update()
