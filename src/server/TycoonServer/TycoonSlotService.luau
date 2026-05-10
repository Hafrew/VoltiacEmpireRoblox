local TycoonSlotService = {}

local config = nil
local slotsById = {}
local slotOwnersById = {}
local slotIdByUserId = {}

local function log(message)
	if config and config.Debug then
		print("[TycoonSlotService] " .. message)
	end
end

function TycoonSlotService.Init(serviceConfig, tycoonSlotsFolder)
	assert(serviceConfig, "TycoonSlotService.Init requires config")
	assert(tycoonSlotsFolder, "TycoonSlotService.Init requires tycoonSlotsFolder")

	config = serviceConfig
	slotsById = {}
	slotOwnersById = {}
	slotIdByUserId = {}

	for _, slotId in ipairs(config.SlotIds) do
		local slot = tycoonSlotsFolder:FindFirstChild(slotId)
		assert(
			slot,
			("Missing tycoon slot %s in %s"):format(slotId, tycoonSlotsFolder:GetFullName())
		)

		slotsById[slotId] = slot
		slotOwnersById[slotId] = nil
		slot:SetAttribute("OwnerUserId", config.EmptyOwnerUserId)
		slot:SetAttribute("OwnerName", "")
		slot:SetAttribute("IsOccupied", false)
	end

	log("Initialized " .. tostring(#config.SlotIds) .. " tycoon slots")
end

function TycoonSlotService.FindOpenSlotId()
	for _, slotId in ipairs(config.SlotIds) do
		if slotOwnersById[slotId] == nil then
			return slotId
		end
	end
	return nil
end

function TycoonSlotService.AssignPlayer(player)
	assert(player, "AssignPlayer requires player")

	local existingSlotId = slotIdByUserId[player.UserId]
	if existingSlotId then
		return existingSlotId
	end

	local slotId = TycoonSlotService.FindOpenSlotId()
	if not slotId then
		return nil
	end

	slotOwnersById[slotId] = player.UserId
	slotIdByUserId[player.UserId] = slotId

	local slot = slotsById[slotId]
	slot:SetAttribute("OwnerUserId", player.UserId)
	slot:SetAttribute("OwnerName", player.Name)
	slot:SetAttribute("IsOccupied", true)

	log(("Assigned %s to %s"):format(slotId, player.Name))
	return slotId
end

function TycoonSlotService.ReleasePlayer(player)
	assert(player, "ReleasePlayer requires player")

	local slotId = slotIdByUserId[player.UserId]
	if not slotId then
		return nil
	end

	slotIdByUserId[player.UserId] = nil
	slotOwnersById[slotId] = nil

	local slot = slotsById[slotId]
	if slot then
		slot:SetAttribute("OwnerUserId", config.EmptyOwnerUserId)
		slot:SetAttribute("OwnerName", "")
		slot:SetAttribute("IsOccupied", false)
	end

	log(("Cleared %s"):format(slotId))
	return slotId
end

function TycoonSlotService.GetPlayerSlotId(player)
	return slotIdByUserId[player.UserId]
end

function TycoonSlotService.GetSlot(slotId)
	return slotsById[slotId]
end

function TycoonSlotService.GetSlotCFrame(slotId)
	local slot = TycoonSlotService.GetSlot(slotId)
	if not slot then
		return nil
	end
	if slot:IsA("BasePart") then
		return slot.CFrame
	end
	if slot:IsA("Model") then
		return slot:GetPivot()
	end
	return nil
end

function TycoonSlotService.GetSnapshot()
	local snapshot = {}
	for _, slotId in ipairs(config.SlotIds) do
		snapshot[slotId] = slotOwnersById[slotId]
	end
	return snapshot
end

return TycoonSlotService
