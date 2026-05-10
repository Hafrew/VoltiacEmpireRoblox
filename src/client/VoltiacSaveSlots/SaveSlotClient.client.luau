local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local screenGui = script.Parent
local remotes = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Remotes")

local saveSlotsSnapshotRemote = remotes:WaitForChild("SaveSlotsSnapshot")
local requestSaveSlotRemote = remotes:WaitForChild("RequestSaveSlot")
local saveSlotSelectedRemote = remotes:WaitForChild("SaveSlotSelected")
local saveSlotLoadFailedRemote = remotes:WaitForChild("SaveSlotLoadFailed")

screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 2_000_100
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Enabled = true

print(("[SaveSlotClient] loaded for %s"):format(player.Name))

local hud = playerGui:FindFirstChild("VoltiacHud")
local slotLoaded = false

local function hideHudIfNeeded(candidate)
	if
		not slotLoaded
		and candidate
		and candidate:IsA("ScreenGui")
		and candidate.Name == "VoltiacHud"
	then
		hud = candidate
		hud.Enabled = false
	end
end

hideHudIfNeeded(hud)
playerGui.ChildAdded:Connect(hideHudIfNeeded)

local slotButtons = {}
local selectedSlotIndex = nil
local snapshotReceived = false

local function formatCash(value)
	value = tonumber(value) or 0
	if value >= 1000000 then
		return ("$%.1fM"):format(value / 1000000)
	end
	if value >= 1000 then
		return ("$%.1fK"):format(value / 1000)
	end
	return "$" .. tostring(math.floor(value + 0.5))
end

local function formatSavedAt(timestamp)
	timestamp = tonumber(timestamp) or 0
	if timestamp <= 0 then
		return "NEW"
	end
	local date = os.date("*t", timestamp)
	return ("%02d/%02d %02d:%02d"):format(date.month, date.day, date.hour, date.min)
end

local function makeCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local root = Instance.new("Frame")
root.Name = "Root"
root.BackgroundColor3 = Color3.fromRGB(6, 9, 12)
root.BackgroundTransparency = 0.08
root.BorderSizePixel = 0
root.Size = UDim2.fromScale(1, 1)
root.Parent = screenGui

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(520, 330)
panel.BackgroundColor3 = Color3.fromRGB(15, 21, 26)
panel.BorderSizePixel = 0
panel.Parent = root
makeCorner(panel, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(0, 232, 255)
stroke.Thickness = 1
stroke.Transparency = 0.25
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(24, 20)
title.Size = UDim2.new(1, -48, 0, 38)
title.Font = Enum.Font.GothamBlack
title.Text = "VOLTIAC SAVE SLOT"
title.TextColor3 = Color3.fromRGB(230, 252, 255)
title.TextSize = 24
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "Status"
statusLabel.BackgroundTransparency = 1
statusLabel.Position = UDim2.fromOffset(24, 58)
statusLabel.Size = UDim2.new(1, -48, 0, 28)
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.Text = "Loading save slots..."
statusLabel.TextColor3 = Color3.fromRGB(142, 229, 238)
statusLabel.TextSize = 15
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = panel

local slotsFrame = Instance.new("Frame")
slotsFrame.Name = "Slots"
slotsFrame.BackgroundTransparency = 1
slotsFrame.Position = UDim2.fromOffset(24, 105)
slotsFrame.Size = UDim2.new(1, -48, 0, 170)
slotsFrame.Parent = panel

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 18)
layout.Parent = slotsFrame

local function setButtonsEnabled(enabled)
	for _, button in ipairs(slotButtons) do
		button.Active = enabled
		button.AutoButtonColor = enabled
		button.BackgroundTransparency = enabled and 0 or 0.35
	end
end

local function makeSlotButton(slot)
	local button = Instance.new("TextButton")
	button.Name = "Slot" .. tostring(slot.SlotIndex)
	button.LayoutOrder = slot.SlotIndex
	button.Size = UDim2.fromOffset(225, 165)
	button.BackgroundColor3 = Color3.fromRGB(24, 33, 38)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.Text = ""
	button.Parent = slotsFrame
	makeCorner(button, 8)

	local buttonStroke = Instance.new("UIStroke")
	buttonStroke.Color = Color3.fromRGB(255, 213, 56)
	buttonStroke.Thickness = 1
	buttonStroke.Transparency = 0.15
	buttonStroke.Parent = button

	local slotTitle = Instance.new("TextLabel")
	slotTitle.BackgroundTransparency = 1
	slotTitle.Position = UDim2.fromOffset(16, 14)
	slotTitle.Size = UDim2.new(1, -32, 0, 30)
	slotTitle.Font = Enum.Font.GothamBlack
	slotTitle.Text = "SLOT " .. tostring(slot.SlotIndex)
	slotTitle.TextColor3 = Color3.fromRGB(255, 225, 90)
	slotTitle.TextSize = 21
	slotTitle.TextXAlignment = Enum.TextXAlignment.Left
	slotTitle.Parent = button

	local cash = Instance.new("TextLabel")
	cash.BackgroundTransparency = 1
	cash.Position = UDim2.fromOffset(16, 56)
	cash.Size = UDim2.new(1, -32, 0, 24)
	cash.Font = Enum.Font.GothamBold
	cash.Text = "Cash  " .. formatCash(slot.Cash)
	cash.TextColor3 = Color3.fromRGB(227, 255, 245)
	cash.TextSize = 16
	cash.TextXAlignment = Enum.TextXAlignment.Left
	cash.Parent = button

	local rebirths = Instance.new("TextLabel")
	rebirths.BackgroundTransparency = 1
	rebirths.Position = UDim2.fromOffset(16, 84)
	rebirths.Size = UDim2.new(1, -32, 0, 24)
	rebirths.Font = Enum.Font.GothamMedium
	rebirths.Text = "Rebirths  " .. tostring(slot.Rebirths or 0)
	rebirths.TextColor3 = Color3.fromRGB(178, 225, 232)
	rebirths.TextSize = 15
	rebirths.TextXAlignment = Enum.TextXAlignment.Left
	rebirths.Parent = button

	local saved = Instance.new("TextLabel")
	saved.BackgroundTransparency = 1
	saved.Position = UDim2.fromOffset(16, 118)
	saved.Size = UDim2.new(1, -32, 0, 24)
	saved.Font = Enum.Font.GothamMedium
	saved.Text = slot.IsNew and "NEW SAVE" or ("Saved  " .. formatSavedAt(slot.LastSavedAt))
	saved.TextColor3 = slot.IsNew and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(155, 193, 198)
	saved.TextSize = 14
	saved.TextXAlignment = Enum.TextXAlignment.Left
	saved.Parent = button

	button.Activated:Connect(function()
		if selectedSlotIndex then
			return
		end
		selectedSlotIndex = slot.SlotIndex
		statusLabel.Text = "Loading Slot " .. tostring(slot.SlotIndex) .. "..."
		setButtonsEnabled(false)
		requestSaveSlotRemote:FireServer(slot.SlotIndex)
	end)

	table.insert(slotButtons, button)
end

local function makeFallbackSlots()
	local slots = {}
	for slotIndex = 1, 2 do
		table.insert(slots, {
			SlotIndex = slotIndex,
			IsNew = true,
			Cash = 0,
			Rebirths = 0,
			LastSavedAt = 0,
		})
	end
	return slots
end

local function clearSlots()
	table.clear(slotButtons)
	selectedSlotIndex = nil
	for _, child in ipairs(slotsFrame:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

saveSlotsSnapshotRemote.OnClientEvent:Connect(function(snapshot)
	snapshotReceived = true
	clearSlots()
	local slots = if type(snapshot) == "table" then snapshot.Slots else nil
	if type(slots) ~= "table" or #slots <= 0 then
		warn("[SaveSlotClient] received an empty save slot snapshot; showing fallback slots")
		slots = makeFallbackSlots()
		statusLabel.Text = "Slot preview unavailable. Choose a slot to continue."
	else
		statusLabel.Text = "Choose a save slot"
	end
	for _, slot in ipairs(slots) do
		makeSlotButton(slot)
	end
	print("[SaveSlotClient] received save slot snapshot")
end)

saveSlotSelectedRemote.OnClientEvent:Connect(function(payload)
	if payload.Status == "Loaded" then
		slotLoaded = true
		statusLabel.Text = "Slot " .. tostring(payload.SlotIndex) .. " loaded"
		if hud and hud:IsA("ScreenGui") then
			hud.Enabled = true
		end
		screenGui.Enabled = false
	elseif payload.Status == "Loading" then
		statusLabel.Text = "Loading Slot " .. tostring(payload.SlotIndex) .. "..."
	end
end)

saveSlotLoadFailedRemote.OnClientEvent:Connect(function(payload)
	selectedSlotIndex = nil
	statusLabel.Text = payload.Message or "Save load failed. Please retry."
	setButtonsEnabled(true)
	warn("[SaveSlotClient] save slot load failed: " .. tostring(payload.Reason or payload.Message))
end)

task.delay(6, function()
	if snapshotReceived or selectedSlotIndex or slotLoaded or not screenGui.Enabled then
		return
	end
	warn("[SaveSlotClient] save slot snapshot timed out; showing fallback slot choices")
	clearSlots()
	statusLabel.Text = "Slot preview timed out. Choose a slot to continue."
	for _, slot in ipairs(makeFallbackSlots()) do
		makeSlotButton(slot)
	end
end)
