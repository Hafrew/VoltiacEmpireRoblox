local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local TycoonWorldBuilder = {}

local SLOT_SPACING = 130
local TEMPLATE_SIZE = Vector3.new(112, 1, 112)
local GRID_EXTENT = 5
local GRID_SPACING = 10

local function log(config, message)
	if config and config.Debug then
		print("[TycoonWorldBuilder] " .. message)
	end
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

local function applyPartDefaults(part, anchored, canCollide)
	part.Anchored = anchored ~= false
	part.CanCollide = canCollide == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function createBlock(parent, name, size, cframe, color, material, canCollide, updateExisting)
	local part, created = getOrCreate(parent, "Part", name)
	if not part:IsA("BasePart") then
		return part
	end
	if created or updateExisting then
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		applyPartDefaults(part, true, canCollide)
	end
	return part
end

local function createGridLine(parent, name, size, cframe)
	local line = createBlock(
		parent,
		name,
		size,
		cframe,
		Color3.fromRGB(32, 112, 126),
		Enum.Material.SmoothPlastic,
		false,
		true
	)
	if line:IsA("BasePart") then
		line.Transparency = 0.35
	end
	return line
end

local function ensureSlots(config)
	local slotsFolder = getOrCreate(Workspace, "Folder", config.Folders.TycoonSlots)

	for index, slotId in ipairs(config.SlotIds) do
		local row = math.floor((index - 1) / 2)
		local column = (index - 1) % 2
		local x = (column == 0 and -0.5 or 0.5) * SLOT_SPACING
		local z = (row == 0 and -0.5 or 0.5) * SLOT_SPACING
		local slot = createBlock(
			slotsFolder,
			slotId,
			Vector3.new(12, 1, 12),
			CFrame.new(x, 0.5, z),
			Color3.fromRGB(40, 48, 58),
			Enum.Material.Metal,
			false
		)
		if slot:IsA("BasePart") then
			slot.Transparency = 0.65
			slot:SetAttribute("IsTycoonSlot", true)
		end
	end

	return slotsFolder
end

local function ensureActiveTycoons(config)
	local folder = getOrCreate(Workspace, "Folder", config.Folders.ActiveTycoons)
	return folder
end

local function ensureOwnerSign(template)
	local sign = createBlock(
		template,
		"OwnerSign",
		Vector3.new(18, 5, 0.5),
		CFrame.new(0, 5, -34),
		Color3.fromRGB(20, 25, 32),
		Enum.Material.Metal,
		false
	)
	if not sign:IsA("BasePart") then
		return
	end

	local gui = sign:FindFirstChildOfClass("SurfaceGui")
	if not gui then
		gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = sign
	end

	local label = gui:FindFirstChild("OwnerLabel")
	if not label then
		label = Instance.new("TextLabel")
		label.Name = "OwnerLabel"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.Text = "Open Grid"
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(235, 252, 255)
		label.Parent = gui
	end
end

local function ensureSpawn(template)
	local spawn = template:FindFirstChild("PlayerSpawn", true)
	if spawn and spawn:IsA("SpawnLocation") then
		return spawn
	end

	spawn = Instance.new("SpawnLocation")
	spawn.Name = "PlayerSpawn"
	spawn.Size = Vector3.new(7, 1, 7)
	spawn.CFrame = CFrame.new(0, 1.2, -26)
	spawn.Color = Color3.fromRGB(72, 185, 255)
	spawn.Material = Enum.Material.Neon
	spawn.Enabled = false
	spawn.Neutral = true
	spawn.Transparency = 0.25
	spawn.Duration = 0
	applyPartDefaults(spawn, true, true)
	spawn.Parent = template
	return spawn
end

local function ensureTemplateContents(template)
	getOrCreate(template, "Folder", "Buttons")
	getOrCreate(template, "Folder", "Production")
	getOrCreate(template, "Folder", "Metadata")

	local pivot = createBlock(
		template,
		"Pivot",
		Vector3.new(0.2, 0.2, 0.2),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		false
	)
	if pivot:IsA("BasePart") then
		pivot.Transparency = 1
		template.PrimaryPart = pivot
	end

	createBlock(
		template,
		"BasePlate",
		TEMPLATE_SIZE,
		CFrame.new(0, -0.5, 0),
		Color3.fromRGB(28, 32, 40),
		Enum.Material.Metal,
		true,
		true
	)
	createBlock(
		template,
		"BuildPadGlow",
		Vector3.new(TEMPLATE_SIZE.X + 1, 0.12, TEMPLATE_SIZE.Z + 1),
		CFrame.new(0, 0.08, 0),
		Color3.fromRGB(18, 80, 96),
		Enum.Material.SmoothPlastic,
		false,
		true
	)
	local buildPadGlow = template:FindFirstChild("BuildPadGlow")
	if buildPadGlow and buildPadGlow:IsA("BasePart") then
		buildPadGlow.Transparency = 0.68
	end

	for i = -GRID_EXTENT, GRID_EXTENT do
		if i ~= 0 then
			createGridLine(
				template,
				"GridLineX_" .. tostring(i),
				Vector3.new(0.12, 0.14, TEMPLATE_SIZE.Z),
				CFrame.new(i * GRID_SPACING, 0.18, 0)
			)
			createGridLine(
				template,
				"GridLineZ_" .. tostring(i),
				Vector3.new(TEMPLATE_SIZE.X, 0.14, 0.12),
				CFrame.new(0, 0.18, i * GRID_SPACING)
			)
		end
	end

	ensureSpawn(template)
	ensureOwnerSign(template)
end

local function ensureTemplate(config)
	local templateFolder = getOrCreate(ServerStorage, "Folder", config.Folders.TycoonTemplates)
	local template = templateFolder:FindFirstChild(config.TemplateName)
	if not template then
		template = Instance.new("Model")
		template.Name = config.TemplateName
		template.Parent = templateFolder
	end

	if template:IsA("Model") then
		ensureTemplateContents(template)
	else
		warn(
			("[TycoonWorldBuilder] %s.%s must be a Model, got %s"):format(
				templateFolder:GetFullName(),
				config.TemplateName,
				template.ClassName
			)
		)
	end

	return template
end

function TycoonWorldBuilder.Ensure(config)
	assert(config, "TycoonWorldBuilder.Ensure requires config")
	assert(config.Folders, "TycoonWorldBuilder.Ensure requires config.Folders")

	local slotsFolder = ensureSlots(config)
	ensureActiveTycoons(config)
	ensureTemplate(config)

	log(config, "World structure ready")
	return {
		TycoonSlotsFolder = slotsFolder,
	}
end

return TycoonWorldBuilder
