local PlayerSpawnService = {}

local tycoonService = nil
local connectionsByUserId = {}

local function isPlayerInstance(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getSpawn(tycoon)
	if not tycoon then
		return nil
	end
	return tycoon:FindFirstChild("PlayerSpawn", true)
end

function PlayerSpawnService.Init(injectedTycoonService)
	tycoonService = injectedTycoonService
end

function PlayerSpawnService.TeleportToTycoon(player)
	if not isPlayerInstance(player) then
		return false
	end
	local tycoon = tycoonService.GetActiveTycoon(player)
	local spawn = getSpawn(tycoon)
	local character = player.Character
	if not spawn or not character then
		return false
	end
	local pivot = spawn.CFrame * CFrame.new(0, 4, 0)
	character:PivotTo(pivot)
	return true
end

function PlayerSpawnService.RegisterPlayer(player, tycoon)
	if not isPlayerInstance(player) then
		return
	end
	PlayerSpawnService.ClearPlayer(player)
	local spawn = getSpawn(tycoon)
	if spawn and spawn:IsA("SpawnLocation") then
		spawn.Enabled = true
		player.RespawnLocation = spawn
	end
	connectionsByUserId[player.UserId] = player.CharacterAdded:Connect(function()
		task.defer(function()
			PlayerSpawnService.TeleportToTycoon(player)
		end)
	end)
	if player.Character then
		task.defer(function()
			PlayerSpawnService.TeleportToTycoon(player)
		end)
	end
end

function PlayerSpawnService.ClearPlayer(player)
	local connection = connectionsByUserId[player.UserId]
	if connection then
		connection:Disconnect()
		connectionsByUserId[player.UserId] = nil
	end
	if isPlayerInstance(player) then
		player.RespawnLocation = nil
	end
end

return PlayerSpawnService
