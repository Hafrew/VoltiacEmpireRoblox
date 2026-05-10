local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PlayerDataService = {}

local DATASTORE_NAME = "VoltiacEmpire_PlayerData_v1"
local SAVE_SLOT_COUNT = 2
local AUTOSAVE_INTERVAL_SECONDS = 90
local RETRY_DELAYS_SECONDS = { 0.5, 1, 2 }

local DEFAULT_DATA = {
	Cash = 0,
	Rebirths = 0,
	RebirthPoints = 0,
	RngPoints = 0,
	Voltage = 0,
	VoltageCapacity = 0,
	RngLayerUnlocked = false,
	BaseIncomePerMinute = 0,
	IncomePerMinute = 0,
	GlobalUpgraderMultiplier = 1,
	MachineInventory = {},
	ActiveMachineBuffs = {},
	PurchasedButtons = {},
	ButtonPurchaseOrder = {},
	UnlockedZones = {},
	ProducerTiers = {},
	PermanentUpgrades = {},
	RebirthHistory = {},
	LastSavedAt = 0,
	SaveSlotVersion = 1,
}

local TABLE_DATA_KEYS = {
	"PurchasedButtons",
	"ButtonPurchaseOrder",
	"UnlockedZones",
	"ProducerTiers",
	"PermanentUpgrades",
	"RebirthHistory",
	"MachineInventory",
	"ActiveMachineBuffs",
}

local NUMBER_DATA_KEYS = {
	"Cash",
	"Rebirths",
	"RebirthPoints",
	"RngPoints",
	"Voltage",
	"VoltageCapacity",
	"BaseIncomePerMinute",
	"IncomePerMinute",
	"GlobalUpgraderMultiplier",
	"LastSavedAt",
	"SaveSlotVersion",
}

local BOOLEAN_DATA_KEYS = {
	"RngLayerUnlocked",
}

local playerDataStore = DataStoreService:GetDataStore(DATASTORE_NAME)
local sessionDataByUserId = {}
local sessionStateByUserId = {}
local autosaveRunning = false

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function normalizeData(data)
	for key, defaultValue in pairs(DEFAULT_DATA) do
		if data[key] == nil then
			data[key] = deepCopy(defaultValue)
		end
	end
	for _, tableKey in ipairs(TABLE_DATA_KEYS) do
		if type(data[tableKey]) ~= "table" then
			data[tableKey] = deepCopy(DEFAULT_DATA[tableKey])
		end
	end
	for _, numberKey in ipairs(NUMBER_DATA_KEYS) do
		if type(data[numberKey]) ~= "number" then
			data[numberKey] = DEFAULT_DATA[numberKey]
		end
	end
	for _, booleanKey in ipairs(BOOLEAN_DATA_KEYS) do
		if type(data[booleanKey]) ~= "boolean" then
			data[booleanKey] = DEFAULT_DATA[booleanKey]
		end
	end
	if data.GlobalUpgraderMultiplier <= 0 then
		data.GlobalUpgraderMultiplier = 1
	end
	data.VoltageCapacity = math.max(math.floor((data.VoltageCapacity or 0) + 0.5), 0)
	data.Voltage = math.clamp(math.floor((data.Voltage or 0) + 0.5), 0, data.VoltageCapacity)
	for buttonId, tier in pairs(data.ProducerTiers) do
		if type(buttonId) ~= "string" or type(tier) ~= "number" then
			data.ProducerTiers[buttonId] = nil
		else
			data.ProducerTiers[buttonId] = math.max(math.floor(tier), 0)
		end
	end
	for itemId, count in pairs(data.MachineInventory) do
		if type(itemId) ~= "string" or type(count) ~= "number" then
			data.MachineInventory[itemId] = nil
		else
			local normalizedCount = math.floor(count)
			if normalizedCount <= 0 then
				data.MachineInventory[itemId] = nil
			else
				data.MachineInventory[itemId] = normalizedCount
			end
		end
	end
	local now = os.time()
	for buffId, buff in pairs(data.ActiveMachineBuffs) do
		if type(buffId) ~= "string" or type(buff) ~= "table" then
			data.ActiveMachineBuffs[buffId] = nil
		else
			local multiplier = tonumber(buff.Multiplier)
			local expiresAt = tonumber(buff.ExpiresAt)
			if
				type(buff.Type) ~= "string"
				or not multiplier
				or multiplier <= 0
				or not expiresAt
				or expiresAt <= now
			then
				data.ActiveMachineBuffs[buffId] = nil
			else
				buff.Multiplier = multiplier
				buff.ExpiresAt = expiresAt
			end
		end
	end
	return data
end

local function getOrCreateState(player)
	local userId = player.UserId
	local state = sessionStateByUserId[userId]
	if not state then
		state = {
			SelectedSlot = nil,
			IsLoaded = false,
			IsLoading = false,
			IsSaving = false,
			LoadFailed = false,
			CanSave = false,
			LastError = nil,
		}
		sessionStateByUserId[userId] = state
	end
	return state
end

local function normalizeSlotIndex(slotIndex)
	if type(slotIndex) == "table" then
		slotIndex = slotIndex.SlotIndex or slotIndex.slotIndex or slotIndex.Slot or slotIndex[1]
	end

	if type(slotIndex) == "string" then
		slotIndex = tonumber(slotIndex)
	end

	if type(slotIndex) ~= "number" then
		return nil
	end
	if slotIndex ~= slotIndex or slotIndex == math.huge or slotIndex == -math.huge then
		return nil
	end

	local normalized = math.floor(slotIndex)
	if normalized ~= slotIndex or normalized < 1 or normalized > SAVE_SLOT_COUNT then
		return nil
	end

	return normalized
end

local function getDataKey(userId, slotIndex)
	return ("Player_%d_Slot_%d"):format(userId, slotIndex)
end

local function withRetries(operationName, callback)
	local lastError = nil
	for attempt, delaySeconds in ipairs(RETRY_DELAYS_SECONDS) do
		local ok, result = pcall(callback)
		if ok then
			return true, result
		end
		lastError = result
		warn(
			("[PlayerDataService] %s attempt %d failed: %s"):format(
				operationName,
				attempt,
				tostring(result)
			)
		)
		if attempt < #RETRY_DELAYS_SECONDS then
			task.wait(delaySeconds)
		end
	end
	return false, lastError
end

local function makeSlotMetadata(slotIndex, data)
	local normalized = data and normalizeData(deepCopy(data)) or nil
	return {
		SlotIndex = slotIndex,
		IsNew = normalized == nil,
		Cash = normalized and normalized.Cash or 0,
		Rebirths = normalized and normalized.Rebirths or 0,
		LastSavedAt = normalized and normalized.LastSavedAt or 0,
	}
end

local function getLoadedPlayers()
	local players = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerDataService.CanSave(player) then
			table.insert(players, player)
		end
	end
	return players
end

function PlayerDataService.GetDefaultData()
	return deepCopy(DEFAULT_DATA)
end

function PlayerDataService.NormalizeData(data)
	assert(data, "NormalizeData requires data")
	return normalizeData(data)
end

function PlayerDataService.GetSaveSlotCount()
	return SAVE_SLOT_COUNT
end

function PlayerDataService.NormalizeSlotIndex(slotIndex)
	return normalizeSlotIndex(slotIndex)
end

function PlayerDataService.GetState(player)
	return getOrCreateState(player)
end

function PlayerDataService.CanSave(player)
	local state = sessionStateByUserId[player.UserId]
	return state ~= nil
		and state.IsLoaded
		and state.CanSave
		and normalizeSlotIndex(state.SelectedSlot) ~= nil
end

function PlayerDataService.GetSlotMetadataAsync(player)
	assert(player, "GetSlotMetadataAsync requires player")
	local slots = {}
	for slotIndex = 1, SAVE_SLOT_COUNT do
		local key = getDataKey(player.UserId, slotIndex)
		local ok, result = withRetries("GetSlotMetadataAsync", function()
			return playerDataStore:GetAsync(key)
		end)
		if not ok then
			if RunService:IsStudio() then
				warn(
					("[PlayerDataService] Studio metadata fallback for %s slot %d: %s"):format(
						player.Name,
						slotIndex,
						tostring(result)
					)
				)
				table.insert(slots, makeSlotMetadata(slotIndex, nil))
			else
				return nil, tostring(result)
			end
		else
			table.insert(slots, makeSlotMetadata(slotIndex, result))
		end
	end
	return slots, nil
end

function PlayerDataService.LoadPlayerAsync(player, slotIndex)
	assert(player, "LoadPlayerAsync requires player")

	local state = getOrCreateState(player)
	slotIndex = normalizeSlotIndex(slotIndex)
	if not slotIndex then
		if not state.IsLoaded then
			state.SelectedSlot = nil
			state.CanSave = false
		end
		state.LoadFailed = true
		state.LastError = "InvalidSlot"
		warn(("[PlayerDataService] Invalid save slot requested by %s"):format(player.Name))
		return nil, "InvalidSlot"
	end

	if state.IsLoading then
		return nil, "AlreadyLoading"
	end
	if state.IsLoaded then
		local data = sessionDataByUserId[player.UserId]
		if data and state.SelectedSlot == slotIndex then
			return normalizeData(data), nil
		end
		return nil, "AlreadyLoaded"
	end

	state.SelectedSlot = slotIndex
	state.IsLoaded = false
	state.IsLoading = true
	state.LoadFailed = false
	state.CanSave = false
	state.LastError = nil

	local key = getDataKey(player.UserId, slotIndex)
	local ok, result = withRetries("LoadPlayerAsync", function()
		return playerDataStore:GetAsync(key)
	end)
	local studioDataStoreFallback = false

	state.IsLoading = false

	if not player.Parent then
		state.CanSave = false
		state.LastError = "PlayerLeftDuringLoad"
		return nil, "PlayerLeftDuringLoad"
	end

	if not ok then
		if RunService:IsStudio() then
			studioDataStoreFallback = true
			state.LastError = "StudioDataStoreFallback"
			warn(
				("[PlayerDataService] Studio load fallback for %s slot %d; using temporary default data: %s"):format(
					player.Name,
					slotIndex,
					tostring(result)
				)
			)
			result = nil
		else
			state.LoadFailed = true
			state.LastError = tostring(result)
			warn(
				("[PlayerDataService] Failed to load %s slot %d: %s"):format(
					player.Name,
					slotIndex,
					tostring(result)
				)
			)
			return nil, tostring(result)
		end
	end

	local data = result
	if data == nil then
		data = PlayerDataService.GetDefaultData()
	else
		data = deepCopy(data)
	end

	normalizeData(data)
	sessionDataByUserId[player.UserId] = data
	state.IsLoaded = true
	state.CanSave = not studioDataStoreFallback
	if studioDataStoreFallback then
		print(
			("[PlayerDataService] Loaded temporary Studio data for %s slot %d"):format(
				player.Name,
				slotIndex
			)
		)
	else
		print(("[PlayerDataService] Loaded data for %s slot %d"):format(player.Name, slotIndex))
	end
	return data, nil
end

function PlayerDataService.SavePlayerAsync(player)
	assert(player, "SavePlayerAsync requires player")

	local state = sessionStateByUserId[player.UserId]
	if
		not state
		or not state.IsLoaded
		or not state.CanSave
		or not normalizeSlotIndex(state.SelectedSlot)
	then
		return false, "NotLoaded"
	end
	if state.IsSaving then
		local timeoutAt = os.clock() + 10
		while state.IsSaving and os.clock() < timeoutAt do
			task.wait(0.1)
		end
		if state.IsSaving then
			return false, "AlreadySaving"
		end
	end

	local data = sessionDataByUserId[player.UserId]
	if not data then
		return false, "NoSessionData"
	end

	state.IsSaving = true
	normalizeData(data)
	data.LastSavedAt = os.time()
	data.SaveSlotVersion = DEFAULT_DATA.SaveSlotVersion

	local key = getDataKey(player.UserId, state.SelectedSlot)
	local payload = deepCopy(data)
	local ok, result = withRetries("SavePlayerAsync", function()
		playerDataStore:SetAsync(key, payload)
		return true
	end)

	state.IsSaving = false

	if not ok then
		warn(
			("[PlayerDataService] Failed to save %s slot %d: %s"):format(
				player.Name,
				state.SelectedSlot,
				tostring(result)
			)
		)
		return false, tostring(result)
	end

	print(("[PlayerDataService] Saved data for %s slot %d"):format(player.Name, state.SelectedSlot))
	return true, nil
end

function PlayerDataService.SaveAllLoadedPlayersAsync()
	local results = {}
	for _, player in ipairs(getLoadedPlayers()) do
		local ok, reason = PlayerDataService.SavePlayerAsync(player)
		results[player.UserId] = {
			Success = ok,
			Reason = reason,
		}
	end
	return results
end

function PlayerDataService.StartAutosave()
	if autosaveRunning then
		return
	end

	autosaveRunning = true
	task.spawn(function()
		while autosaveRunning do
			task.wait(AUTOSAVE_INTERVAL_SECONDS)
			for _, player in ipairs(getLoadedPlayers()) do
				local ok, reason = PlayerDataService.SavePlayerAsync(player)
				if not ok then
					warn(
						("[PlayerDataService] Autosave skipped/failed for %s: %s"):format(
							player.Name,
							tostring(reason)
						)
					)
				end
			end
		end
	end)
end

function PlayerDataService.StopAutosave()
	autosaveRunning = false
end

function PlayerDataService.GetSessionData(player)
	local data = sessionDataByUserId[player.UserId]
	if data then
		normalizeData(data)
	end
	return data
end

function PlayerDataService.SetSessionData(player, data)
	local state = getOrCreateState(player)
	sessionDataByUserId[player.UserId] = normalizeData(data)
	state.IsLoaded = true
	state.SelectedSlot = normalizeSlotIndex(state.SelectedSlot)
	state.CanSave = state.SelectedSlot ~= nil
	return sessionDataByUserId[player.UserId]
end

function PlayerDataService.ClearSessionData(player)
	sessionDataByUserId[player.UserId] = nil
	sessionStateByUserId[player.UserId] = nil
end

return PlayerDataService
