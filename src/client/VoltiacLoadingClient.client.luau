--!strict
-- VoltiacLoadingClient
-- Standalone, dependency-free loading screen.
-- Lives in ReplicatedFirst so it replicates before the rest of the game.
--
-- Behaviour:
--   * Removes the default Roblox loading screen and hides core GUIs.
--   * Tracks real asset progress via ContentProvider:PreloadAsync over
--     workspace + ReplicatedStorage.
--   * Enforces a minimum on-screen time of MIN_DISPLAY_TIME seconds.
--   * Reveals a Skip button after SKIP_AVAILABLE_AT seconds.
--   * Sinks WASD/jump input via ContextActionService so the character
--     cannot walk during loading. Restores input on completion.

local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local CoreGui = game:GetService("StarterGui")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local MIN_DISPLAY_TIME = 3
local SKIP_AVAILABLE_AT = 2
local MAX_DISPLAY_TIME = 8
local FADE_OUT_TIME = 0.85

local PALETTE = {
	Void = Color3.fromRGB(6, 4, 16),
	DeepInk = Color3.fromRGB(14, 8, 38),
	Indigo = Color3.fromRGB(28, 14, 78),
	Electric = Color3.fromRGB(80, 180, 255),
	Plasma = Color3.fromRGB(180, 80, 255),
	Magenta = Color3.fromRGB(255, 80, 200),
	Highlight = Color3.fromRGB(245, 248, 255),
	Subtle = Color3.fromRGB(180, 190, 220),
	BarShadow = Color3.fromRGB(8, 6, 20),
}

local TIPS = {
	"Stack production lines side-by-side to chain bonuses.",
	"Rebirth multipliers compound — bank cash before you reset.",
	"Hold a button pad to see its full upgrade preview.",
	"Permanent upgrades survive every rebirth.",
	"Layer 1 income scales with the slowest unlocked dropper.",
	"Tap your tycoon sign to teleport home from anywhere.",
}

-- ---------------------------------------------------------------------------
-- Bootstrap
-- ---------------------------------------------------------------------------

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local hiddenCoreGuis = {
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.EmotesMenu,
	Enum.CoreGuiType.Chat,
}
for _, coreType in hiddenCoreGuis do
	pcall(function()
		CoreGui:SetCoreGuiEnabled(coreType, false)
	end)
end

local FREEZE_ACTION = "VoltiacLoadingFreeze"
local function freezeMovement()
	ContextActionService:BindActionAtPriority(
		FREEZE_ACTION,
		function()
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump
	)
end
local function thawMovement()
	ContextActionService:UnbindAction(FREEZE_ACTION)
end
freezeMovement()

-- Cinematic blur during the load.
local blur = Instance.new("BlurEffect")
blur.Name = "VoltiacLoadingBlur"
blur.Size = 24
blur.Parent = Lighting

-- ---------------------------------------------------------------------------
-- UI helpers
-- ---------------------------------------------------------------------------

local function newInstance(
	class: string,
	props: { [string]: any },
	children: { Instance }?
): Instance
	local inst = Instance.new(class)
	for key, value in props do
		(inst :: any)[key] = value
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	return inst
end

-- ---------------------------------------------------------------------------
-- Build the UI tree
-- ---------------------------------------------------------------------------

local screenGui = newInstance("ScreenGui", {
	Name = "VoltiacLoading",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	DisplayOrder = 2_000_000,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local root = newInstance("Frame", {
	Name = "Root",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = PALETTE.Void,
	BorderSizePixel = 0,
	Parent = screenGui,
})

-- Layer 1: deep gradient background.
newInstance("UIGradient", {
	Name = "BaseGradient",
	Rotation = 110,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PALETTE.Void),
		ColorSequenceKeypoint.new(0.55, PALETTE.DeepInk),
		ColorSequenceKeypoint.new(1, PALETTE.Indigo),
	}),
	Parent = root,
})

-- Layer 2: rotating accent gradient (slowly spins behind the content).
local accentLayer = newInstance("Frame", {
	Name = "AccentLayer",
	Size = UDim2.fromScale(1.6, 1.6),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = PALETTE.Electric,
	BackgroundTransparency = 0.86,
	BorderSizePixel = 0,
	Parent = root,
})
local accentGradient = newInstance("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, PALETTE.Electric),
		ColorSequenceKeypoint.new(0.5, PALETTE.Plasma),
		ColorSequenceKeypoint.new(1.0, PALETTE.Magenta),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1),
		NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(0.65, 0.55),
		NumberSequenceKeypoint.new(1.0, 1),
	}),
	Rotation = 0,
	Parent = accentLayer,
})

-- Layer 3: drifting glow orbs. Each is a Frame with circular UICorner.
local function makeOrb(sizePx: number, color: Color3, x: number, y: number): Frame
	local orb = newInstance("Frame", {
		Name = "Orb",
		Size = UDim2.fromOffset(sizePx, sizePx),
		Position = UDim2.fromScale(x, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Parent = root,
	}) :: Frame
	newInstance("UICorner", { CornerRadius = UDim.new(1, 0), Parent = orb })
	newInstance("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.6, 0.85),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = orb,
	})
	return orb
end

local orbA = makeOrb(520, PALETTE.Electric, 0.15, 0.25)
local orbB = makeOrb(640, PALETTE.Plasma, 0.85, 0.78)
local orbC = makeOrb(360, PALETTE.Magenta, 0.78, 0.18)

-- Layer 4: subtle vignette over the whole screen.
local vignette = newInstance("Frame", {
	Name = "Vignette",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = PALETTE.Void,
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
	Parent = root,
})
newInstance("UIGradient", {
	Color = ColorSequence.new(PALETTE.Void),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1),
		NumberSequenceKeypoint.new(0.45, 0.85),
		NumberSequenceKeypoint.new(1.0, 0),
	}),
	Rotation = 90,
	Parent = vignette,
})

-- ---------------------------------------------------------------------------
-- Center content column
-- ---------------------------------------------------------------------------

local centerHolder = newInstance("Frame", {
	Name = "Center",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = root,
})

local column = newInstance("Frame", {
	Name = "Column",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(720, 320),
	BackgroundTransparency = 1,
	Parent = centerHolder,
})

newInstance("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 18),
	Parent = column,
})

-- Title
local title = newInstance("TextLabel", {
	Name = "Title",
	Size = UDim2.new(1, 0, 0, 96),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "VOLTIAC",
	TextColor3 = PALETTE.Highlight,
	TextSize = 88,
	TextXAlignment = Enum.TextXAlignment.Center,
	LayoutOrder = 1,
	Parent = column,
}) :: TextLabel
local titleStroke = newInstance("UIStroke", {
	Color = PALETTE.Electric,
	Thickness = 2,
	Transparency = 0.1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	Parent = title,
}) :: UIStroke
newInstance("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PALETTE.Highlight),
		ColorSequenceKeypoint.new(0.5, PALETTE.Electric),
		ColorSequenceKeypoint.new(1, PALETTE.Plasma),
	}),
	Rotation = 90,
	Parent = title,
})

-- Subtitle
newInstance("TextLabel", {
	Name = "Subtitle",
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "E  M  P  I  R  E",
	TextColor3 = PALETTE.Subtle,
	TextSize = 18,
	TextTransparency = 0.15,
	LayoutOrder = 2,
	Parent = column,
})

-- Separator: a thin gradient line.
local separator = newInstance("Frame", {
	Name = "Separator",
	Size = UDim2.fromOffset(360, 1),
	BackgroundColor3 = PALETTE.Electric,
	BorderSizePixel = 0,
	LayoutOrder = 3,
	Parent = column,
})
newInstance("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Parent = separator,
})

-- Status line
local statusLabel = newInstance("TextLabel", {
	Name = "Status",
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Code,
	Text = "INITIALIZING SYSTEMS",
	TextColor3 = PALETTE.Subtle,
	TextSize = 14,
	LayoutOrder = 4,
	Parent = column,
}) :: TextLabel

-- Progress bar
local barFrame = newInstance("Frame", {
	Name = "ProgressBar",
	Size = UDim2.fromOffset(540, 14),
	BackgroundColor3 = PALETTE.BarShadow,
	BorderSizePixel = 0,
	LayoutOrder = 5,
	Parent = column,
}) :: Frame
newInstance("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barFrame })
newInstance("UIStroke", {
	Color = PALETTE.Electric,
	Thickness = 1,
	Transparency = 0.6,
	Parent = barFrame,
})

local barFill = newInstance("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = PALETTE.Electric,
	BorderSizePixel = 0,
	Parent = barFrame,
}) :: Frame
newInstance("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barFill })
newInstance("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PALETTE.Plasma),
		ColorSequenceKeypoint.new(0.5, PALETTE.Electric),
		ColorSequenceKeypoint.new(1, PALETTE.Highlight),
	}),
	Parent = barFill,
})

-- Shimmer: a gradient whose Transparency sweeps left to right.
local shimmer = newInstance("Frame", {
	Name = "Shimmer",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = PALETTE.Highlight,
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
	Parent = barFill,
}) :: Frame
newInstance("UICorner", { CornerRadius = UDim.new(1, 0), Parent = shimmer })
local shimmerGradient = newInstance("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.00, 1),
		NumberSequenceKeypoint.new(0.45, 1),
		NumberSequenceKeypoint.new(0.50, 0.4),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1.00, 1),
	}),
	Offset = Vector2.new(-1, 0),
	Parent = shimmer,
}) :: UIGradient

-- Detail line (asset count + percentage)
local detailLabel = newInstance("TextLabel", {
	Name = "Detail",
	Size = UDim2.new(1, 0, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.Code,
	Text = "0%   ·   0 / 0 ASSETS",
	TextColor3 = PALETTE.Highlight,
	TextSize = 13,
	TextTransparency = 0.2,
	LayoutOrder = 6,
	Parent = column,
}) :: TextLabel

-- ---------------------------------------------------------------------------
-- Bottom row: tip + skip button
-- ---------------------------------------------------------------------------

local bottom = newInstance("Frame", {
	Name = "Bottom",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -42),
	Size = UDim2.new(1, -120, 0, 60),
	BackgroundTransparency = 1,
	Parent = root,
})

local tipFrame = newInstance("Frame", {
	Name = "TipFrame",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.new(1, -220, 1, 0),
	BackgroundTransparency = 1,
	Parent = bottom,
}) :: Frame

newInstance("TextLabel", {
	Name = "TipPrefix",
	AnchorPoint = Vector2.new(0, 0),
	Size = UDim2.fromOffset(64, 18),
	Position = UDim2.fromOffset(0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.Code,
	Text = "// TIP",
	TextColor3 = PALETTE.Electric,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = tipFrame,
})

local tipLabel = newInstance("TextLabel", {
	Name = "TipBody",
	AnchorPoint = Vector2.new(0, 0),
	Size = UDim2.new(1, 0, 0, 32),
	Position = UDim2.fromOffset(0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = TIPS[1],
	TextColor3 = PALETTE.Subtle,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	TextTransparency = 0,
	Parent = tipFrame,
}) :: TextLabel

local skipButton = newInstance("TextButton", {
	Name = "SkipButton",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	Size = UDim2.fromOffset(180, 44),
	BackgroundColor3 = PALETTE.DeepInk,
	BackgroundTransparency = 0.1,
	AutoButtonColor = false,
	Font = Enum.Font.GothamBold,
	Text = "SKIP  ›",
	TextColor3 = PALETTE.Highlight,
	TextSize = 16,
	Visible = false,
	Active = false,
	Parent = bottom,
}) :: TextButton
newInstance("UICorner", { CornerRadius = UDim.new(0, 8), Parent = skipButton })
local skipStroke = newInstance("UIStroke", {
	Color = PALETTE.Electric,
	Thickness = 1.5,
	Transparency = 0.2,
	Parent = skipButton,
}) :: UIStroke

-- Logo block stays sharp on tiny phones, soft scale on huge displays.
newInstance("UIScale", { Scale = 1, Parent = column })

-- ---------------------------------------------------------------------------
-- Animation loops
-- ---------------------------------------------------------------------------

local active = true

-- Continuous accent rotation + orb drift.
task.spawn(function()
	local clock0 = os.clock()
	while active do
		local t = os.clock() - clock0
		accentGradient.Rotation = (t * 8) % 360
		orbA.Position =
			UDim2.fromScale(0.15 + math.sin(t * 0.35) * 0.04, 0.25 + math.cos(t * 0.3) * 0.05)
		orbB.Position =
			UDim2.fromScale(0.85 + math.cos(t * 0.28) * 0.04, 0.78 + math.sin(t * 0.32) * 0.05)
		orbC.Position =
			UDim2.fromScale(0.78 + math.sin(t * 0.4) * 0.05, 0.18 + math.cos(t * 0.27) * 0.03)
		RunService.RenderStepped:Wait()
	end
end)

-- Title float + subtle stroke pulse.
task.spawn(function()
	local clock0 = os.clock()
	while active do
		local t = os.clock() - clock0
		title.Position = UDim2.fromOffset(0, math.sin(t * 1.4) * 4)
		titleStroke.Transparency = 0.05 + (math.sin(t * 2) * 0.5 + 0.5) * 0.35
		RunService.RenderStepped:Wait()
	end
end)

-- Shimmer sweep across the bar.
task.spawn(function()
	while active do
		shimmerGradient.Offset = Vector2.new(-1, 0)
		local sweep = TweenService:Create(
			shimmerGradient,
			TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
			{ Offset = Vector2.new(1, 0) }
		)
		sweep:Play()
		sweep.Completed:Wait()
	end
end)

-- Tip carousel.
local currentTip = 1
task.spawn(function()
	while active do
		task.wait(3)
		if not active then
			break
		end
		currentTip = (currentTip % #TIPS) + 1
		local fadeOut = TweenService:Create(
			tipLabel,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextTransparency = 1 }
		)
		fadeOut:Play()
		fadeOut.Completed:Wait()
		if not active then
			break
		end
		tipLabel.Text = TIPS[currentTip]
		local fadeIn = TweenService:Create(
			tipLabel,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextTransparency = 0 }
		)
		fadeIn:Play()
	end
end)

-- Status messages cycle through phases for atmosphere; the actual progress
-- comes from PreloadAsync below.
local STATUS_PHASES = {
	"INITIALIZING SYSTEMS",
	"ESTABLISHING CONNECTION",
	"STREAMING ASSETS",
	"BUILDING WORLD",
	"CALIBRATING ECONOMY",
	"FINALIZING",
}
task.spawn(function()
	local i = 1
	while active do
		statusLabel.Text = STATUS_PHASES[i]
		i = (i % #STATUS_PHASES) + 1
		task.wait(1.4)
	end
end)

-- ---------------------------------------------------------------------------
-- Real asset preloading
-- ---------------------------------------------------------------------------

local function collectAssets(): { Instance }
	local out: { Instance } = {}
	local roots = { workspace, ReplicatedStorage }
	for _, parent in roots do
		for _, descendant in parent:GetDescendants() do
			if
				descendant:IsA("Decal")
				or descendant:IsA("Texture")
				or descendant:IsA("ImageLabel")
				or descendant:IsA("ImageButton")
				or descendant:IsA("MeshPart")
				or descendant:IsA("SpecialMesh")
				or descendant:IsA("Sound")
				or descendant:IsA("Animation")
				or descendant:IsA("ParticleEmitter")
			then
				table.insert(out, descendant)
			end
		end
	end
	return out
end

local assets = collectAssets()
local totalAssets = math.max(#assets, 1)
local loadedAssets = 0
local assetsDone = false

task.spawn(function()
	if #assets == 0 then
		assetsDone = true
		return
	end
	for _, asset in assets do
		pcall(function()
			ContentProvider:PreloadAsync({ asset })
		end)
		loadedAssets += 1
	end
	assetsDone = true
end)

-- ---------------------------------------------------------------------------
-- Progress driver
-- ---------------------------------------------------------------------------

local startClock = os.clock()
local skipped = false
local lastDisplayed = 0
local skipPromptShown = false

local function setBar(target: number)
	target = math.clamp(target, 0, 1)
	-- Lerp toward target so motion is smooth even if asset progress jumps.
	lastDisplayed = lastDisplayed + (target - lastDisplayed) * 0.18
	barFill.Size = UDim2.fromScale(lastDisplayed, 1)
	detailLabel.Text = string.format(
		"%d%%   ·   %d / %d ASSETS",
		math.floor(lastDisplayed * 100 + 0.5),
		math.min(loadedAssets, totalAssets),
		totalAssets
	)
end

skipButton.MouseEnter:Connect(function()
	TweenService:Create(skipButton, TweenInfo.new(0.18), {
		BackgroundTransparency = 0,
		BackgroundColor3 = PALETTE.Indigo,
	}):Play()
	TweenService:Create(skipStroke, TweenInfo.new(0.18), { Transparency = 0 }):Play()
end)
skipButton.MouseLeave:Connect(function()
	TweenService:Create(skipButton, TweenInfo.new(0.18), {
		BackgroundTransparency = 0.1,
		BackgroundColor3 = PALETTE.DeepInk,
	}):Play()
	TweenService:Create(skipStroke, TweenInfo.new(0.18), { Transparency = 0.2 }):Play()
end)
skipButton.Activated:Connect(function()
	skipped = true
end)

-- Main progress loop runs on RenderStepped so the bar stays buttery.
local progressConnection: RBXScriptConnection
progressConnection = RunService.RenderStepped:Connect(function()
	local elapsed = os.clock() - startClock
	local timeProgress = math.clamp(elapsed / MIN_DISPLAY_TIME, 0, 1)
	local assetProgress = math.clamp(loadedAssets / totalAssets, 0, 1)

	-- The bar shows the SLOWER of the two so it never deceives the player:
	-- if assets are still streaming the bar waits; if time hasn't elapsed
	-- the bar paces itself to the 10s floor.
	local target = math.min(timeProgress, assetProgress)
	if (skipped and elapsed >= SKIP_AVAILABLE_AT) or elapsed >= MAX_DISPLAY_TIME then
		target = 1
	end
	setBar(target)

	-- Reveal the skip button at SKIP_AVAILABLE_AT.
	if not skipPromptShown and elapsed >= SKIP_AVAILABLE_AT then
		skipPromptShown = true
		skipButton.Visible = true
		skipButton.Active = true
		skipButton.Size = UDim2.fromOffset(0, 44)
		skipButton.BackgroundTransparency = 1
		skipStroke.Transparency = 1
		TweenService
			:Create(
				skipButton,
				TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{
					Size = UDim2.fromOffset(180, 44),
					BackgroundTransparency = 0.1,
				}
			)
			:Play()
		TweenService:Create(skipStroke, TweenInfo.new(0.45), { Transparency = 0.2 }):Play()
	end
end)

-- ---------------------------------------------------------------------------
-- Wait for completion conditions
-- ---------------------------------------------------------------------------

while active do
	local elapsed = os.clock() - startClock
	if skipped and elapsed >= SKIP_AVAILABLE_AT then
		break
	end
	if elapsed >= MAX_DISPLAY_TIME then
		warn("[VoltiacLoadingClient] Asset preload timed out; continuing to save slots")
		break
	end
	if assetsDone and elapsed >= MIN_DISPLAY_TIME then
		break
	end
	RunService.RenderStepped:Wait()
end

-- Stop the per-frame progress driver before snapping, otherwise the
-- RenderStepped lerp will fight the snap tween every frame.
if progressConnection then
	progressConnection:Disconnect()
end

-- Snap the bar to 100% before the final fade so the eye registers completion.
local snap = TweenService:Create(
	barFill,
	TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	{ Size = UDim2.fromScale(1, 1) }
)
snap:Play()
detailLabel.Text = "100%   ·   READY"
statusLabel.Text = "WELCOME"
snap.Completed:Wait()
task.wait(0.25)

-- ---------------------------------------------------------------------------
-- Fade out & cleanup
-- ---------------------------------------------------------------------------

active = false

local fadeTween = TweenService:Create(
	root,
	TweenInfo.new(FADE_OUT_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	{ BackgroundTransparency = 1 }
)
fadeTween:Play()

-- Fade every TextLabel/Frame inside root so the whole composition lifts away.
for _, descendant in root:GetDescendants() do
	if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
		TweenService:Create(descendant, TweenInfo.new(FADE_OUT_TIME), {
			TextTransparency = 1,
			BackgroundTransparency = 1,
		}):Play()
		local stroke = descendant:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(FADE_OUT_TIME), { Transparency = 1 }):Play()
		end
	elseif descendant:IsA("Frame") then
		TweenService:Create(descendant, TweenInfo.new(FADE_OUT_TIME), {
			BackgroundTransparency = 1,
		}):Play()
	end
end

TweenService:Create(blur, TweenInfo.new(FADE_OUT_TIME), { Size = 0 }):Play()

fadeTween.Completed:Wait()

-- Restore everything we touched.
thawMovement()
for _, coreType in hiddenCoreGuis do
	pcall(function()
		CoreGui:SetCoreGuiEnabled(coreType, true)
	end)
end
blur:Destroy()
screenGui:Destroy()
