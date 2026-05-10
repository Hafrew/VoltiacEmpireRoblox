local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")



local PROMPT_SIZE = UDim2.fromOffset(160, 46)
local KEY_SIZE = UDim2.fromOffset(32, 32)
local MAX_VISIBLE_PROMPTS = 5

pcall(function()
	ProximityPromptService.MaxPromptsVisible = MAX_VISIBLE_PROMPTS
end)

local function shouldRenderPrompt(prompt)
	return prompt.Style == Enum.ProximityPromptStyle.Custom or prompt.Name == "ManualMinePrompt"
end

local function createPromptUI(prompt)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CustomPrompt"
	billboard.AlwaysOnTop = true
	billboard.Size = PROMPT_SIZE
	billboard.StudsOffset = Vector3.new(0, 1.5, 0)
	billboard.MaxDistance = math.max(prompt.MaxActivationDistance, 8)
	billboard.LightInfluence = 0
	pcall(function()
		billboard.DistanceUpperLimit = billboard.MaxDistance
	end)

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(15, 20, 25)
	background.BackgroundTransparency = 0.2
	background.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = background

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 230, 255)
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Parent = background

	local keyFrame = Instance.new("Frame")
	keyFrame.Size = KEY_SIZE
	keyFrame.Position = UDim2.new(0, 8, 0.5, -16)
	keyFrame.BackgroundColor3 = Color3.fromRGB(30, 40, 50)
	keyFrame.Parent = background

	local keyCorner = Instance.new("UICorner")
	keyCorner.CornerRadius = UDim.new(0, 6)
	keyCorner.Parent = keyFrame

	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = Color3.fromRGB(155, 245, 255)
	keyStroke.Thickness = 1
	keyStroke.Parent = keyFrame

	local keyLabel = Instance.new("TextLabel")
	keyLabel.Size = UDim2.fromScale(1, 1)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Font = Enum.Font.GothamBold
	keyLabel.Text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	if keyLabel.Text == "" then
		keyLabel.Text = prompt.KeyboardKeyCode.Name
	end
	keyLabel.TextColor3 = Color3.fromRGB(235, 252, 255)
	keyLabel.TextSize = 17
	keyLabel.Parent = keyFrame

	local actionLabel = Instance.new("TextLabel")
	actionLabel.Position = UDim2.fromOffset(48, 6)
	actionLabel.Size = UDim2.new(1, -56, 0, 18)
	actionLabel.BackgroundTransparency = 1
	actionLabel.Font = Enum.Font.GothamBold
	actionLabel.Text = prompt.ActionText
	actionLabel.TextColor3 = Color3.fromRGB(235, 252, 255)
	actionLabel.TextSize = 13
	actionLabel.TextTruncate = Enum.TextTruncate.AtEnd
	actionLabel.TextXAlignment = Enum.TextXAlignment.Left
	actionLabel.Parent = background

	local objectLabel = Instance.new("TextLabel")
	objectLabel.Position = UDim2.fromOffset(48, 24)
	objectLabel.Size = UDim2.new(1, -56, 0, 16)
	objectLabel.BackgroundTransparency = 1
	objectLabel.Font = Enum.Font.GothamMedium
	objectLabel.Text = prompt.ObjectText
	objectLabel.TextColor3 = Color3.fromRGB(155, 245, 255)
	objectLabel.TextSize = 11
	objectLabel.TextTruncate = Enum.TextTruncate.AtEnd
	objectLabel.TextXAlignment = Enum.TextXAlignment.Left
	objectLabel.Parent = background

	local progressFrame = Instance.new("Frame")
	progressFrame.Position = UDim2.new(0, 0, 1, -4)
	progressFrame.BackgroundColor3 = Color3.fromRGB(0, 230, 255)
	progressFrame.BorderSizePixel = 0
	progressFrame.Size = UDim2.fromOffset(0, 3)
	progressFrame.Parent = background

	local progressCorner = Instance.new("UICorner")
	progressCorner.CornerRadius = UDim.new(0, 8)
	progressCorner.Parent = progressFrame

	-- Animations
	billboard.Adornee = prompt.Parent
	billboard.Parent = playerGui

	background.Size = UDim2.fromScale(0.8, 0.8)
	local tweenInfo = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(background, tweenInfo, { Size = UDim2.fromScale(1, 1) }):Play()

	local holdBegan
	local holdEnded

	holdBegan = prompt.PromptButtonHoldBegan:Connect(function()
		TweenService:Create(
			progressFrame,
			TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
			{ Size = UDim2.new(1, 0, 0, 3) }
		):Play()
		TweenService
			:Create(
				keyFrame,
				TweenInfo.new(0.1),
				{ BackgroundColor3 = Color3.fromRGB(0, 230, 255) }
			)
			:Play()
		TweenService
			:Create(keyLabel, TweenInfo.new(0.1), { TextColor3 = Color3.fromRGB(15, 20, 25) })
			:Play()
	end)

	holdEnded = prompt.PromptButtonHoldEnded:Connect(function()
		TweenService:Create(
			progressFrame,
			TweenInfo.new(0.1, Enum.EasingStyle.Quad),
			{ Size = UDim2.fromOffset(0, 3) }
		):Play()
		TweenService
			:Create(keyFrame, TweenInfo.new(0.1), { BackgroundColor3 = Color3.fromRGB(30, 40, 50) })
			:Play()
		TweenService
			:Create(keyLabel, TweenInfo.new(0.1), { TextColor3 = Color3.fromRGB(235, 252, 255) })
			:Play()
	end)

	local function cleanup()
		if holdBegan then
			holdBegan:Disconnect()
		end
		if holdEnded then
			holdEnded:Disconnect()
		end
		local closeTween = TweenService:Create(
			background,
			TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = UDim2.fromScale(0.8, 0.8), BackgroundTransparency = 1 }
		)
		TweenService:Create(stroke, TweenInfo.new(0.15), { Transparency = 1 }):Play()
		TweenService:Create(keyLabel, TweenInfo.new(0.15), { TextTransparency = 1 }):Play()
		TweenService:Create(actionLabel, TweenInfo.new(0.15), { TextTransparency = 1 }):Play()
		TweenService:Create(objectLabel, TweenInfo.new(0.15), { TextTransparency = 1 }):Play()
		TweenService:Create(keyFrame, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(keyStroke, TweenInfo.new(0.15), { Transparency = 1 }):Play()

		closeTween:Play()
		closeTween.Completed:Wait()
		billboard:Destroy()
	
	end

	return cleanup
end

local activePrompts = {}

ProximityPromptService.PromptShown:Connect(function(prompt)
	if not shouldRenderPrompt(prompt) or activePrompts[prompt] then
		return
	end

	local ok, cleanup = pcall(createPromptUI, prompt)
	if ok then
		activePrompts[prompt] = cleanup
	else
		warn("[CustomPromptClient] Failed to create prompt UI: " .. tostring(cleanup))
	end
end)

ProximityPromptService.PromptHidden:Connect(function(prompt)
	local cleanup = activePrompts[prompt]
	if cleanup then
		activePrompts[prompt] = nil
		task.spawn(cleanup)
	end
end)
