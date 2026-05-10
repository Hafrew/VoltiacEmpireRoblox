local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local screenGui = script.Parent

local shared = ReplicatedStorage:WaitForChild("TycoonShared")
local remotes = shared:WaitForChild("Remotes")
local configFolder = shared:WaitForChild("Config")
local economyConfig = require(configFolder:WaitForChild("EconomyConfig"))

local requestDeveloperActionRemote = remotes:WaitForChild("RequestDeveloperAction")
local developerActionResultRemote = remotes:WaitForChild("DeveloperActionResult")

local currencies = {
	{ Id = "Cash", Label = "Cash" },
	{ Id = "Rebirths", Label = "Rebirths" },
	{ Id = "RebirthPoints", Label = "RP" },
	{ Id = "RngPoints", Label = "RNG" },
	{ Id = "Voltage", Label = "Volt" },
}

local function isDeveloper()
	if economyConfig.DeveloperToolsEnabled == false then
		return false
	end

	for _, userId in ipairs(economyConfig.DeveloperUserIds or {}) do
		if player.UserId == userId then
			return true
		end
	end

	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
end

if not isDeveloper() then
	return
end

local function makeCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function styleButton(button, color)
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(244, 255, 255)
	button.TextSize = 12
	button.AutoButtonColor = true
	makeCorner(button, 6)
end

local old = screenGui:FindFirstChild("DeveloperToolsBar")
if old then
	old:Destroy()
end

local bar = Instance.new("Frame")
bar.Name = "DeveloperToolsBar"
bar.AnchorPoint = Vector2.new(1, 0)
bar.Position = UDim2.new(1, -16, 0, 64)
bar.Size = UDim2.fromOffset(404, 42)
bar.BackgroundColor3 = Color3.fromRGB(18, 12, 20)
bar.BackgroundTransparency = 0.08
bar.BorderSizePixel = 0
bar.Parent = screenGui
makeCorner(bar, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 190, 74)
stroke.Thickness = 1
stroke.Transparency = 0.25
stroke.Parent = bar

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 6)
padding.PaddingBottom = UDim.new(0, 6)
padding.PaddingLeft = UDim.new(0, 8)
padding.PaddingRight = UDim.new(0, 8)
padding.Parent = bar

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)
layout.Parent = bar

local title = Instance.new("TextLabel")
title.Name = "Title"
title.LayoutOrder = 1
title.BackgroundTransparency = 1
title.Size = UDim2.fromOffset(44, 28)
title.Font = Enum.Font.GothamBold
title.Text = "DEV"
title.TextColor3 = Color3.fromRGB(255, 230, 170)
title.TextSize = 12
title.Parent = bar

local currencyIndex = 1
local currencyButton = Instance.new("TextButton")
currencyButton.Name = "Currency"
currencyButton.LayoutOrder = 2
currencyButton.Size = UDim2.fromOffset(86, 28)
currencyButton.Text = currencies[currencyIndex].Label
currencyButton.Parent = bar
styleButton(currencyButton, Color3.fromRGB(45, 45, 58))

local amountBox = Instance.new("TextBox")
amountBox.Name = "Amount"
amountBox.LayoutOrder = 3
amountBox.Size = UDim2.fromOffset(92, 28)
amountBox.BackgroundColor3 = Color3.fromRGB(12, 16, 22)
amountBox.BorderSizePixel = 0
amountBox.ClearTextOnFocus = false
amountBox.Font = Enum.Font.GothamMedium
amountBox.PlaceholderColor3 = Color3.fromRGB(150, 160, 170)
amountBox.PlaceholderText = "Amount"
amountBox.Text = "1000"
amountBox.TextColor3 = Color3.fromRGB(235, 252, 255)
amountBox.TextSize = 12
amountBox.Parent = bar
makeCorner(amountBox, 6)

local addButton = Instance.new("TextButton")
addButton.Name = "Add"
addButton.LayoutOrder = 4
addButton.Size = UDim2.fromOffset(58, 28)
addButton.Text = "ADD"
addButton.Parent = bar
styleButton(addButton, Color3.fromRGB(0, 132, 164))

local resetButton = Instance.new("TextButton")
resetButton.Name = "Reset"
resetButton.LayoutOrder = 5
resetButton.Size = UDim2.fromOffset(84, 28)
resetButton.Text = "RESET"
resetButton.Parent = bar
styleButton(resetButton, Color3.fromRGB(150, 60, 72))

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.LayoutOrder = 6
statusLabel.BackgroundTransparency = 1
statusLabel.Size = UDim2.fromOffset(20, 28)
statusLabel.Font = Enum.Font.GothamBold
statusLabel.Text = ""
statusLabel.TextColor3 = Color3.fromRGB(255, 230, 170)
statusLabel.TextScaled = true
statusLabel.Parent = bar

local resetConfirmUntil = 0

currencyButton.Activated:Connect(function()
	currencyIndex += 1
	if currencyIndex > #currencies then
		currencyIndex = 1
	end
	currencyButton.Text = currencies[currencyIndex].Label
end)

addButton.Activated:Connect(function()
	local amount = tonumber(amountBox.Text)
	if not amount or amount <= 0 then
		statusLabel.Text = "!"
		return
	end

	requestDeveloperActionRemote:FireServer("AddCurrency", {
		Currency = currencies[currencyIndex].Id,
		Amount = amount,
	})
end)

resetButton.Activated:Connect(function()
	local now = os.clock()
	if now > resetConfirmUntil then
		resetConfirmUntil = now + 4
		resetButton.Text = "CONFIRM"
		statusLabel.Text = "?"
		task.delay(4, function()
			if os.clock() >= resetConfirmUntil then
				resetButton.Text = "RESET"
				statusLabel.Text = ""
			end
		end)
		return
	end

	resetConfirmUntil = 0
	resetButton.Text = "RESET"
	requestDeveloperActionRemote:FireServer("ResetData")
end)

developerActionResultRemote.OnClientEvent:Connect(function(result)
	if type(result) ~= "table" then
		return
	end

	statusLabel.Text = result.Success and "OK" or "!"
	task.delay(2, function()
		if statusLabel.Text == "OK" or statusLabel.Text == "!" then
			statusLabel.Text = ""
		end
	end)
end)
