local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TycoonServer = script.Parent
local Shared = ReplicatedStorage:WaitForChild("TycoonShared")
local ConfigFolder = Shared:WaitForChild("Config")
local Remotes = Shared:WaitForChild("Remotes")

local Config = require(ConfigFolder:WaitForChild("Layer1Config"))
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig"))
local ButtonCatalog = require(ConfigFolder:WaitForChild("ButtonCatalog"))
local UpgradeCatalog = require(ConfigFolder:WaitForChild("UpgradeCatalog"))
local RngConfig = require(ConfigFolder:WaitForChild("RngConfig"))
local OreworksConfig = require(ConfigFolder:WaitForChild("OreworksConfig"))

local TycoonWorldBuilder = require(TycoonServer:WaitForChild("TycoonWorldBuilder"))
local TycoonSlotService = require(TycoonServer:WaitForChild("TycoonSlotService"))
local TycoonService = require(TycoonServer:WaitForChild("TycoonService"))
local PlayerDataService = require(TycoonServer:WaitForChild("PlayerDataService"))
local CurrencyService = require(TycoonServer:WaitForChild("CurrencyService"))
local EconomyService = require(TycoonServer:WaitForChild("EconomyService"))
local ButtonService = require(TycoonServer:WaitForChild("ButtonService"))
local PlayerSpawnService = require(TycoonServer:WaitForChild("PlayerSpawnService"))
local UpgradeService = require(TycoonServer:WaitForChild("UpgradeService"))
local RebirthService = require(TycoonServer:WaitForChild("RebirthService"))
local RngService = require(TycoonServer:WaitForChild("RngService"))
local OreworksService = require(TycoonServer:WaitForChild("OreworksService"))
local DeveloperToolsService = require(TycoonServer:WaitForChild("DeveloperToolsService"))

local requestSaveSlotRemote = Remotes:WaitForChild("RequestSaveSlot")
local saveSlotsSnapshotRemote = Remotes:WaitForChild("SaveSlotsSnapshot")
local saveSlotSelectedRemote = Remotes:WaitForChild("SaveSlotSelected")
local saveSlotLoadFailedRemote = Remotes:WaitForChild("SaveSlotLoadFailed")

local world = TycoonWorldBuilder.Ensure(Config)
local tycoonSlotsFolder = world.TycoonSlotsFolder
	or Workspace:WaitForChild(Config.Folders.TycoonSlots)
local removingPlayersByUserId = {}
local initializingPlayersByUserId = {}
local selectedPlayersByUserId = {}

TycoonSlotService.Init(Config, tycoonSlotsFolder)
TycoonService.Init(Config, TycoonSlotService)
CurrencyService.Init(EconomyConfig, PlayerDataService, OreworksConfig)
EconomyService.Init(EconomyConfig, PlayerDataService, CurrencyService, ButtonCatalog, RngConfig)
ButtonService.Init(EconomyConfig, ButtonCatalog, PlayerDataService, CurrencyService, EconomyService)
PlayerSpawnService.Init(TycoonService)
RngService.Init(
	RngConfig,
	PlayerDataService,
	CurrencyService,
	EconomyService,
	ButtonCatalog,
	TycoonService
)
OreworksService.Init(
	OreworksConfig,
	PlayerDataService,
	CurrencyService,
	EconomyService,
	ButtonCatalog,
	TycoonService
)
ButtonService.SetOreworksService(OreworksService)
UpgradeService.Init(
	EconomyConfig,
	UpgradeCatalog,
	ButtonCatalog,
	PlayerDataService,
	CurrencyService,
	EconomyService,
	ButtonService,
	TycoonService
)
RebirthService.Init(
	EconomyConfig,
	PlayerDataService,
	CurrencyService,
	EconomyService,
	ButtonService,
	TycoonService,
	PlayerSpawnService,
	UpgradeService,
	RngService
)
UpgradeService.SetRebirthService(RebirthService)
RebirthService.SetOreworksService(OreworksService)
DeveloperToolsService.Init(
	EconomyConfig,
	PlayerDataService,
	CurrencyService,
	EconomyService,
	ButtonService,
	TycoonService,
	PlayerSpawnService,
	UpgradeService,
	RebirthService,
	RngService
)
PlayerDataService.StartAutosave()

local function cleanupPlayer(player)
	if removingPlayersByUserId[player.UserId] then
		return
	end
	removingPlayersByUserId[player.UserId] = true

	UpgradeService.StopPlayer(player)
	EconomyService.StopIncomeLoop(player)
	OreworksService.ClearPlayer(player)
	ButtonService.ClearPlayer(player)
	RngService.ClearPlayer(player)
	PlayerSpawnService.ClearPlayer(player)

	local saveSuccess, saveReason = PlayerDataService.SavePlayerAsync(player)
	if not saveSuccess and saveReason ~= "NotLoaded" then
		warn(
			("[VoltiacTycoonBootstrap] Final save failed for %s: %s"):format(
				player.Name,
				tostring(saveReason)
			)
		)
	end

	TycoonService.ClearTycoonForPlayer(player)
	TycoonSlotService.ReleasePlayer(player)
	PlayerDataService.ClearSessionData(player)
	initializingPlayersByUserId[player.UserId] = nil
	selectedPlayersByUserId[player.UserId] = nil
	removingPlayersByUserId[player.UserId] = nil
end

local function initializeLoadedPlayer(player, slotId, data)
	if removingPlayersByUserId[player.UserId] or not player.Parent then
		return false
	end

	EconomyService.GetCurrentIncomePerMinute(data)
	CurrencyService.SetupPlayer(player, data)
	UpgradeService.SetupPlayer(player)
	local tycoon = TycoonService.SpawnTycoonForPlayer(player, slotId, data)
	ButtonService.BuildTycoonForPlayer(player, tycoon, data)
	PlayerSpawnService.RegisterPlayer(player, tycoon)
	RebirthService.SetupPlayer(player)
	RngService.SetupPlayer(player)
	EconomyService.StartIncomeLoop(player)
	UpgradeService.StartPlayer(player)
	return true
end

local function sendSlotSnapshot(player)
	local slots, reason = PlayerDataService.GetSlotMetadataAsync(player)
	if not player.Parent then
		return
	end

	if slots then
		saveSlotsSnapshotRemote:FireClient(player, {
			Slots = slots,
			SaveSlotCount = PlayerDataService.GetSaveSlotCount(),
		})
	else
		saveSlotLoadFailedRemote:FireClient(player, {
			Message = "Could not load save slots. Please close the game and rejoin.",
			Reason = reason,
		})
	end
end

local function onPlayerAdded(player)
	local slotId = TycoonSlotService.AssignPlayer(player)
	if not slotId then
		warn(("[VoltiacTycoonBootstrap] No tycoon slot available for %s"):format(player.Name))
		player:Kick("No open Tycoon plots available! Please rejoin.")
		return
	end

	task.spawn(function()
		sendSlotSnapshot(player)
	end)
end

local function onSaveSlotRequested(player, slotIndex)
	if removingPlayersByUserId[player.UserId] or selectedPlayersByUserId[player.UserId] then
		return
	end
	local normalizedSlotIndex = PlayerDataService.NormalizeSlotIndex(slotIndex)
	if not normalizedSlotIndex then
		saveSlotLoadFailedRemote:FireClient(player, {
			Message = "That save slot is not available. Please choose another slot.",
			Reason = "InvalidSlot",
		})
		return
	end

	local slotId = TycoonSlotService.GetPlayerSlotId(player)
	if not slotId then
		player:Kick("No open Tycoon plots available! Please rejoin.")
		return
	end

	selectedPlayersByUserId[player.UserId] = true
	initializingPlayersByUserId[player.UserId] = true
	saveSlotSelectedRemote:FireClient(player, {
		SlotIndex = normalizedSlotIndex,
		Status = "Loading",
	})

	task.spawn(function()
		local loadOk, data, reason = pcall(function()
			return PlayerDataService.LoadPlayerAsync(player, normalizedSlotIndex)
		end)
		initializingPlayersByUserId[player.UserId] = nil
		if not loadOk then
			reason = tostring(data)
			data = nil
			warn(
				("[VoltiacTycoonBootstrap] LoadPlayerAsync errored for %s slot %d: %s"):format(
					player.Name,
					normalizedSlotIndex,
					reason
				)
			)
		end

		if not data then
			selectedPlayersByUserId[player.UserId] = nil
			if player.Parent then
				saveSlotLoadFailedRemote:FireClient(player, {
					SlotIndex = normalizedSlotIndex,
					Message = "Your save failed to load. Please try again.",
					Reason = reason,
				})
			end
			return
		end

		if initializeLoadedPlayer(player, slotId, data) then
			saveSlotSelectedRemote:FireClient(player, {
				SlotIndex = normalizedSlotIndex,
				Status = "Loaded",
			})
		end
	end)
end

local function onPlayerRemoving(player)
	cleanupPlayer(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
requestSaveSlotRemote.OnServerEvent:Connect(onSaveSlotRequested)

game:BindToClose(function()
	PlayerDataService.StopAutosave()

	local deadline = os.clock() + 25
	local threads = 0
	local completed = 0

	for _, player in ipairs(Players:GetPlayers()) do
		threads += 1
		task.spawn(function()
			if removingPlayersByUserId[player.UserId] then
				while removingPlayersByUserId[player.UserId] and os.clock() < deadline do
					task.wait(0.1)
				end
			else
				cleanupPlayer(player)
			end
			completed += 1
		end)
	end

	while completed < threads and os.clock() < deadline do
		task.wait(0.1)
	end
end)

for _, player in ipairs(Players:GetPlayers()) do
	task.defer(onPlayerAdded, player)
end
