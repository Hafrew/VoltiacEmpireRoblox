local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local TycoonService = {}

local config = nil
local slotService = nil
local template = nil
local activeTycoonsFolder = nil
local activeTycoonsByUserId = {}

local function log(message)
	if config and config.Debug then
		print("[TycoonService] " .. message)
	end
end

local function setOwnerDisplay(tycoon, player)
	local sign = tycoon:FindFirstChild("OwnerSign", true)
	if not sign then
		return
	end
	local surfaceGui = sign:FindFirstChildOfClass("SurfaceGui")
	if not surfaceGui then
		return
	end
	local label = surfaceGui:FindFirstChild("OwnerLabel")
	if label and label:IsA("TextLabel") then
		label.Text = player.Name .. "'s Grid"
	end
end

local function setTycoonAttributes(tycoon, player, slotId, data)
	tycoon:SetAttribute("OwnerUserId", player.UserId)
	tycoon:SetAttribute("OwnerName", player.Name)
	tycoon:SetAttribute("SlotId", slotId)
	tycoon:SetAttribute("IsActive", true)
	tycoon:SetAttribute("Cash", data and data.Cash or 0)
	tycoon:SetAttribute("Rebirths", data and data.Rebirths or 0)
	tycoon:SetAttribute("RebirthPoints", data and data.RebirthPoints or 0)
	tycoon:SetAttribute("RngPoints", data and data.RngPoints or 0)
	tycoon:SetAttribute("Voltage", data and data.Voltage or 0)
	tycoon:SetAttribute("VoltageCapacity", data and data.VoltageCapacity or 0)
	tycoon:SetAttribute("RngLayerUnlocked", data and data.RngLayerUnlocked == true)
	tycoon:SetAttribute("BaseIncomePerMinute", data and data.BaseIncomePerMinute or 0)
	tycoon:SetAttribute("IncomePerMinute", data and data.IncomePerMinute or 0)
	tycoon:SetAttribute("GlobalUpgraderMultiplier", data and data.GlobalUpgraderMultiplier or 1)
end

function TycoonService.Init(serviceConfig, injectedSlotService)
	config = serviceConfig
	slotService = injectedSlotService
	local templateFolder = ServerStorage:WaitForChild(config.Folders.TycoonTemplates)
	template = templateFolder:WaitForChild(config.TemplateName)
	activeTycoonsFolder = Workspace:WaitForChild(config.Folders.ActiveTycoons)
	log("Initialized with template " .. template:GetFullName())
end

function TycoonService.SpawnTycoonForPlayer(player, slotId, data)
	TycoonService.ClearTycoonForPlayer(player)
	local slotCFrame = slotService.GetSlotCFrame(slotId)
	assert(slotCFrame, "Could not resolve CFrame for tycoon slot " .. tostring(slotId))
	local tycoon = template:Clone()
	tycoon.Name = ("Tycoon_%s_%d"):format(player.Name, player.UserId)
	setTycoonAttributes(tycoon, player, slotId, data)
	tycoon.Parent = activeTycoonsFolder
	tycoon:PivotTo(slotCFrame)
	setOwnerDisplay(tycoon, player)
	activeTycoonsByUserId[player.UserId] = tycoon
	log(("Spawned tycoon for %s"):format(player.Name))
	return tycoon
end

function TycoonService.UpdateTycoonStats(player, data)
	local tycoon = TycoonService.GetActiveTycoon(player)
	if tycoon then
		setTycoonAttributes(tycoon, player, tycoon:GetAttribute("SlotId"), data)
	end
end

function TycoonService.ClearTycoonForPlayer(player)
	local tycoon = activeTycoonsByUserId[player.UserId]
	if tycoon then
		activeTycoonsByUserId[player.UserId] = nil
		if tycoon.Parent then
			tycoon:Destroy()
		end
		return true
	end
	for _, child in ipairs(activeTycoonsFolder and activeTycoonsFolder:GetChildren() or {}) do
		if child:GetAttribute("OwnerUserId") == player.UserId then
			child:Destroy()
			return true
		end
	end
	return false
end

function TycoonService.GetActiveTycoon(player)
	return activeTycoonsByUserId[player.UserId]
end

return TycoonService
