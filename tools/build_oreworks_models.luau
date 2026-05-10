-- tools/build_oreworks_models.luau
--
-- Run this from the Roblox Studio Command Bar to (re)build the six Oreworks
-- model templates inside ReplicatedStorage.TycoonModelAssets.
--
-- Usage in Studio:
--   1. Open the place file (voltiac.rbxl).
--   2. View > Command Bar.
--   3. Paste the entire contents of this file and press Enter.
--   4. Save the place. Templates will be picked up next play.
--
-- Safe to re-run; existing models with the same names are replaced.
--
-- Models created (under ReplicatedStorage.TycoonModelAssets):
--   - VoltCoreReactor               (PowerYardGate -> Reactor role)
--   - Build_OreworksFoundation      (Foundation pad)
--   - Build_OreConveyor             (Conveyor frame)
--   - Build_OreCollector            (Collector receptacle)
--   - Build_VoltageOreDropper       (Voltage Ore Dropper)
--   - Build_ArcAmplifier            (Arc Amplifier upgrader)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PALETTE = {
	ChassisDark = Color3.fromRGB(20, 25, 32),
	ChassisMid = Color3.fromRGB(28, 32, 40),
	ChassisLight = Color3.fromRGB(40, 48, 58),
	Trim = Color3.fromRGB(32, 112, 126),
	Cyan = Color3.fromRGB(67, 230, 255),
	Yellow = Color3.fromRGB(245, 240, 108),
	Green = Color3.fromRGB(82, 255, 186),
	Purple = Color3.fromRGB(190, 120, 255),
	GlowDeep = Color3.fromRGB(18, 80, 96),
	Black = Color3.fromRGB(8, 10, 14),
}

local function newPart(parent, name, size, cframe, color, material, props)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.Metal
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for key, value in pairs(props) do
			part[key] = value
		end
	end
	part.Parent = parent
	return part
end

local function neon(parent, name, size, cframe, color)
	local part = newPart(parent, name, size, cframe, color, Enum.Material.Neon)
	part.CastShadow = false
	return part
end

local function ball(parent, name, diameter, cframe, color, material)
	local part = newPart(parent, name, Vector3.new(diameter, diameter, diameter), cframe, color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

local function light(adornee, color, range, brightness)
	local pl = Instance.new("PointLight")
	pl.Color = color or PALETTE.Cyan
	pl.Range = range or 12
	pl.Brightness = brightness or 1.6
	pl.Shadows = false
	pl.Parent = adornee
	return pl
end

local function getOrCreateModelsFolder()
	local folder = ReplicatedStorage:FindFirstChild("TycoonModelAssets")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "TycoonModelAssets"
		folder.Parent = ReplicatedStorage
	end
	return folder
end

local function newModel(folder, name)
	local existing = folder:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = folder
	return model
end

-- ---------------------------------------------------------------------------
-- VoltCoreReactor (Reactor)
-- ---------------------------------------------------------------------------
local function buildVoltCoreReactor(folder)
	local model = newModel(folder, "VoltCoreReactor")
	model:SetAttribute("OreworksRole", "Reactor")

	local base = newPart(model, "Base",
		Vector3.new(8, 1.5, 8),
		CFrame.new(0, 0.75, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = base

	neon(model, "BaseGlow",
		Vector3.new(8.4, 0.18, 8.4),
		CFrame.new(0, 0.05, 0),
		PALETTE.Cyan)

	newPart(model, "Step",
		Vector3.new(6, 1, 6),
		CFrame.new(0, 2, 0),
		PALETTE.ChassisMid, Enum.Material.Metal)

	neon(model, "StepStrip",
		Vector3.new(6.2, 0.12, 6.2),
		CFrame.new(0, 2.55, 0),
		PALETTE.Cyan)

	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local px, pz = sx * 2.5, sz * 2.5
			newPart(model, ("Pylon_%d_%d"):format(sx, sz),
				Vector3.new(0.8, 4, 0.8),
				CFrame.new(px, 4.5, pz),
				PALETTE.ChassisLight, Enum.Material.Metal)
			neon(model, ("PylonTip_%d_%d"):format(sx, sz),
				Vector3.new(0.95, 0.18, 0.95),
				CFrame.new(px, 6.6, pz),
				PALETTE.Yellow)
		end
	end

	newPart(model, "Column",
		Vector3.new(2.4, 3, 2.4),
		CFrame.new(0, 4, 0),
		PALETTE.ChassisDark, Enum.Material.Metal)

	local core = neon(model, "ReactorCore",
		Vector3.new(1.4, 2.6, 1.4),
		CFrame.new(0, 4, 0),
		PALETTE.Yellow)
	light(core, PALETTE.Yellow, 16, 2)

	for index, y in ipairs({ 3.0, 4.0, 5.0 }) do
		neon(model, "CoilRing_" .. index,
			Vector3.new(3.0, 0.18, 3.0),
			CFrame.new(0, y, 0),
			PALETTE.Cyan)
	end

	-- Glowing top platform — also acts as the OreworksReactorTarget the
	-- Oreworks script looks up by name (3, 0.5, 3 neon).
	neon(model, "OreworksReactorTarget",
		Vector3.new(3, 0.5, 3),
		CFrame.new(0, 5.75, 0),
		PALETTE.Yellow)

	newPart(model, "ClickTarget",
		Vector3.new(2.4, 0.4, 2.4),
		CFrame.new(0, 5.4, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ Transparency = 1, CanQuery = true })
end

-- ---------------------------------------------------------------------------
-- Build_OreworksFoundation
-- ---------------------------------------------------------------------------
local function buildOreworksFoundation(folder)
	local model = newModel(folder, "Build_OreworksFoundation")
	model:SetAttribute("OreworksRole", "Foundation")

	local base = newPart(model, "Base",
		Vector3.new(24, 0.6, 16),
		CFrame.new(0, 0.3, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = base

	newPart(model, "Underglow",
		Vector3.new(25, 0.18, 17),
		CFrame.new(0, 0, 0),
		PALETTE.GlowDeep, Enum.Material.SmoothPlastic,
		{ Transparency = 0.6 })

	-- edge trim strips
	neon(model, "EdgeTrim_North",
		Vector3.new(24, 0.18, 0.4),
		CFrame.new(0, 0.65, -8),
		PALETTE.Cyan)
	neon(model, "EdgeTrim_South",
		Vector3.new(24, 0.18, 0.4),
		CFrame.new(0, 0.65, 8),
		PALETTE.Cyan)
	neon(model, "EdgeTrim_East",
		Vector3.new(0.4, 0.18, 16),
		CFrame.new(12, 0.65, 0),
		PALETTE.Cyan)
	neon(model, "EdgeTrim_West",
		Vector3.new(0.4, 0.18, 16),
		CFrame.new(-12, 0.65, 0),
		PALETTE.Cyan)

	-- corner posts
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local px, pz = sx * 11.4, sz * 7.4
			newPart(model, ("CornerPost_%d_%d"):format(sx, sz),
				Vector3.new(0.8, 1.4, 0.8),
				CFrame.new(px, 1, pz),
				PALETTE.ChassisLight, Enum.Material.Metal)
			neon(model, ("CornerCap_%d_%d"):format(sx, sz),
				Vector3.new(0.95, 0.18, 0.95),
				CFrame.new(px, 1.8, pz),
				PALETTE.Cyan)
		end
	end

	-- center cross logo
	neon(model, "LogoX",
		Vector3.new(8, 0.06, 0.32),
		CFrame.new(0, 0.62, 0),
		PALETTE.Cyan)
	neon(model, "LogoZ",
		Vector3.new(0.32, 0.06, 6),
		CFrame.new(0, 0.62, 0),
		PALETTE.Cyan)
	neon(model, "LogoCore",
		Vector3.new(1.5, 0.08, 1.5),
		CFrame.new(0, 0.65, 0),
		PALETTE.Cyan)
end

-- ---------------------------------------------------------------------------
-- Build_OreConveyor
-- ---------------------------------------------------------------------------
local function buildOreConveyor(folder)
	local model = newModel(folder, "Build_OreConveyor")
	model:SetAttribute("OreworksRole", "Conveyor")

	-- NOTE: do not include OreworksConveyorBelt here. OreworksService
	-- generates it at runtime spanning the full path (spawn -> collector).

	local frame = newPart(model, "Frame",
		Vector3.new(12, 0.4, 4.5),
		CFrame.new(0, 0.2, 0),
		PALETTE.ChassisMid, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = frame

	for _, sz in ipairs({ -1, 1 }) do
		local rz = sz * 2.45
		newPart(model, ("Rail_%d"):format(sz),
			Vector3.new(12, 1.2, 0.6),
			CFrame.new(0, 0.7, rz),
			PALETTE.ChassisLight, Enum.Material.Metal)
		neon(model, ("RailTop_%d"):format(sz),
			Vector3.new(12, 0.18, 0.18),
			CFrame.new(0, 1.4, rz),
			PALETTE.Cyan)

		for _, sx in ipairs({ -1, 1 }) do
			newPart(model, ("Leg_%d_%d"):format(sx, sz),
				Vector3.new(0.6, 0.6, 0.6),
				CFrame.new(sx * 5.5, 0.3, sz * 2),
				PALETTE.ChassisDark, Enum.Material.Metal)
			neon(model, ("RailLamp_%d_%d"):format(sx, sz),
				Vector3.new(0.4, 0.4, 0.4),
				CFrame.new(sx * 3, 1.55, rz),
				PALETTE.Cyan)
		end
	end

	neon(model, "TroughGlow",
		Vector3.new(11, 0.06, 3.4),
		CFrame.new(0, 0.42, 0),
		PALETTE.Cyan)
end

-- ---------------------------------------------------------------------------
-- Build_OreCollector
-- ---------------------------------------------------------------------------
local function buildOreCollector(folder)
	local model = newModel(folder, "Build_OreCollector")
	model:SetAttribute("OreworksRole", "Collector")

	local base = newPart(model, "Base",
		Vector3.new(8, 1, 8),
		CFrame.new(0, 0.5, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = base

	neon(model, "BaseGlow",
		Vector3.new(8.4, 0.15, 8.4),
		CFrame.new(0, 0.05, 0),
		PALETTE.Cyan)

	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local px, pz = sx * 3.4, sz * 3.4
			newPart(model, ("Pillar_%d_%d"):format(sx, sz),
				Vector3.new(0.8, 5, 0.8),
				CFrame.new(px, 3, pz),
				PALETTE.ChassisLight, Enum.Material.Metal)
			neon(model, ("PillarTip_%d_%d"):format(sx, sz),
				Vector3.new(0.95, 0.18, 0.95),
				CFrame.new(px, 5.55, pz),
				PALETTE.Cyan)
			-- inward facing strip
			neon(model, ("PillarStrip_%d_%d"):format(sx, sz),
				Vector3.new(0.18, 4, 0.18),
				CFrame.new(px - sx * 0.45, 3, pz - sz * 0.45),
				PALETTE.Cyan)
		end
	end

	neon(model, "InnerRim",
		Vector3.new(6.2, 0.18, 6.2),
		CFrame.new(0, 1.05, 0),
		PALETTE.Cyan)

	-- Required role part: collector pad. Must be CanTouch=true so the
	-- Touched event in OreworksService.setupCollector fires.
	local pad = neon(model, "OreworksCollectorPad",
		Vector3.new(7, 0.55, 7),
		CFrame.new(0, 1.4, 0),
		PALETTE.Cyan)
	pad.CanTouch = true
	pad.CanCollide = false
	light(pad, PALETTE.Cyan, 14, 1.4)
end

-- ---------------------------------------------------------------------------
-- Build_VoltageOreDropper
-- ---------------------------------------------------------------------------
local function buildVoltageOreDropper(folder)
	local model = newModel(folder, "Build_VoltageOreDropper")
	model:SetAttribute("OreworksRole", "Dropper")

	local base = newPart(model, "Base",
		Vector3.new(4, 1, 4),
		CFrame.new(0, 0.5, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = base

	neon(model, "BaseGlow",
		Vector3.new(4.4, 0.15, 4.4),
		CFrame.new(0, 0.05, 0),
		PALETTE.Yellow)

	newPart(model, "Body",
		Vector3.new(3, 5, 3),
		CFrame.new(0, 3.5, 0),
		PALETTE.ChassisMid, Enum.Material.Metal)

	-- 4 vertical body strips (one per face)
	neon(model, "BodyStrip_Front",
		Vector3.new(0.4, 4, 0.18),
		CFrame.new(0, 3.5, 1.55),
		PALETTE.Yellow)
	neon(model, "BodyStrip_Back",
		Vector3.new(0.4, 4, 0.18),
		CFrame.new(0, 3.5, -1.55),
		PALETTE.Yellow)
	neon(model, "BodyStrip_Left",
		Vector3.new(0.18, 4, 0.4),
		CFrame.new(-1.55, 3.5, 0),
		PALETTE.Yellow)
	neon(model, "BodyStrip_Right",
		Vector3.new(0.18, 4, 0.4),
		CFrame.new(1.55, 3.5, 0),
		PALETTE.Yellow)

	-- side vents
	neon(model, "Vent_Left",
		Vector3.new(0.2, 0.8, 1.6),
		CFrame.new(-1.55, 2.4, 0),
		PALETTE.Cyan)
	neon(model, "Vent_Right",
		Vector3.new(0.2, 0.8, 1.6),
		CFrame.new(1.55, 2.4, 0),
		PALETTE.Cyan)

	-- front status window
	neon(model, "StatusWindow",
		Vector3.new(1.6, 1.0, 0.18),
		CFrame.new(0, 4.4, 1.6),
		PALETTE.Yellow)

	-- hopper cap
	newPart(model, "HopperTop",
		Vector3.new(4, 0.6, 4),
		CFrame.new(0, 6.3, 0),
		PALETTE.ChassisLight, Enum.Material.Metal)
	neon(model, "HopperRing",
		Vector3.new(4.2, 0.18, 4.2),
		CFrame.new(0, 6.65, 0),
		PALETTE.Yellow)
	newPart(model, "TopHat",
		Vector3.new(1.6, 0.8, 1.6),
		CFrame.new(0, 7.05, 0),
		PALETTE.ChassisDark, Enum.Material.Metal)
	newPart(model, "Antenna",
		Vector3.new(0.3, 1, 0.3),
		CFrame.new(0, 8.05, 0),
		PALETTE.ChassisLight, Enum.Material.Metal)
	neon(model, "AntennaTip",
		Vector3.new(0.45, 0.3, 0.45),
		CFrame.new(0, 8.7, 0),
		PALETTE.Yellow)

	-- Required role part. Default offset is (0, 4, -2.5); place it as a
	-- glowing emission pad at the back of the dropper near drop height.
	neon(model, "OreworksDropperNozzle",
		Vector3.new(2.4, 0.6, 2.4),
		CFrame.new(0, 1.5, 0),
		PALETTE.Green)
	light(model:FindFirstChild("OreworksDropperNozzle"), PALETTE.Green, 10, 1.4)
end

-- ---------------------------------------------------------------------------
-- Build_ArcAmplifier
-- ---------------------------------------------------------------------------
local function buildArcAmplifier(folder)
	local model = newModel(folder, "Build_ArcAmplifier")
	model:SetAttribute("OreworksRole", "ArcAmplifier")

	local base = newPart(model, "Base",
		Vector3.new(5, 1, 5),
		CFrame.new(0, 0.5, 0),
		PALETTE.ChassisDark, Enum.Material.Metal,
		{ CanCollide = true })
	model.PrimaryPart = base

	neon(model, "BaseGlow",
		Vector3.new(5.4, 0.15, 5.4),
		CFrame.new(0, 0.05, 0),
		PALETTE.Purple)

	newPart(model, "Step",
		Vector3.new(3.5, 0.8, 3.5),
		CFrame.new(0, 1.4, 0),
		PALETTE.ChassisMid, Enum.Material.Metal)

	neon(model, "StepStrip",
		Vector3.new(3.7, 0.12, 3.7),
		CFrame.new(0, 1.85, 0),
		PALETTE.Purple)

	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			neon(model, ("PowerNode_%d_%d"):format(sx, sz),
				Vector3.new(0.4, 0.4, 0.4),
				CFrame.new(sx * 1.5, 2.05, sz * 1.5),
				PALETTE.Purple)
		end
	end

	newPart(model, "Column",
		Vector3.new(1.4, 3.4, 1.4),
		CFrame.new(0, 3.5, 0),
		PALETTE.ChassisLight, Enum.Material.Metal)

	for index, y in ipairs({ 2.6, 3.5, 4.4 }) do
		neon(model, "CoilRing_" .. index,
			Vector3.new(2.2, 0.2, 2.2),
			CFrame.new(0, y, 0),
			PALETTE.Purple)
	end

	-- electrode arms (4 cardinal, simple cross)
	neon(model, "Electrode_PX",
		Vector3.new(1.4, 0.2, 0.2),
		CFrame.new(1.1, 2.0, 0),
		PALETTE.Purple)
	neon(model, "Electrode_NX",
		Vector3.new(1.4, 0.2, 0.2),
		CFrame.new(-1.1, 2.0, 0),
		PALETTE.Purple)
	neon(model, "Electrode_PZ",
		Vector3.new(0.2, 0.2, 1.4),
		CFrame.new(0, 2.0, 1.1),
		PALETTE.Purple)
	neon(model, "Electrode_NZ",
		Vector3.new(0.2, 0.2, 1.4),
		CFrame.new(0, 2.0, -1.1),
		PALETTE.Purple)

	-- Required role part: ArcTarget halo. Default offset is (0, 4.2, 0).
	local target = neon(model, "OreworksArcTarget",
		Vector3.new(3, 0.45, 3),
		CFrame.new(0, 5.5, 0),
		PALETTE.Purple)
	light(target, PALETTE.Purple, 12, 1.6)

	-- top orb above the target halo
	ball(model, "Orb", 1.0,
		CFrame.new(0, 6.05, 0),
		PALETTE.Purple, Enum.Material.Neon)
	newPart(model, "AntennaSpike",
		Vector3.new(0.18, 0.6, 0.18),
		CFrame.new(0, 6.85, 0),
		PALETTE.ChassisLight, Enum.Material.Metal)
end

-- ---------------------------------------------------------------------------
-- Run
-- ---------------------------------------------------------------------------
local folder = getOrCreateModelsFolder()
buildVoltCoreReactor(folder)
buildOreworksFoundation(folder)
buildOreConveyor(folder)
buildOreCollector(folder)
buildVoltageOreDropper(folder)
buildArcAmplifier(folder)

print("[build_oreworks_models] Built 6 models in ReplicatedStorage.TycoonModelAssets:")
print("  - VoltCoreReactor")
print("  - Build_OreworksFoundation")
print("  - Build_OreConveyor")
print("  - Build_OreCollector")
print("  - Build_VoltageOreDropper")
print("  - Build_ArcAmplifier")
print("Save the place to keep them.")
