--!strict
-- Custom look for every ProximityPrompt: a glossy card with an animated key badge (keyboard key,
-- gamepad button or tap), action + object text and a hold-progress bar. Tapping/clicking the card
-- triggers the prompt, so it works the same on PC, mobile and console.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Parent.UI.Theme)

local new = Theme.new
local C = Theme.C
local player = Players.LocalPlayer

local Prompts = {}

local GAMEPAD_LABEL: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local ACTION_COLOR: { [string]: Color3 } = {
	Sell = Color3.fromRGB(255, 200, 60),
	Eggs = Color3.fromRGB(110, 220, 120),
	Portal = Color3.fromRGB(120, 190, 255),
	Incubator = Color3.fromRGB(255, 130, 210),
	Upgrades = Color3.fromRGB(90, 170, 255),
	Extractor = Color3.fromRGB(120, 235, 255),
	Beacon = Color3.fromRGB(255, 120, 200),
	Display = Color3.fromRGB(190, 140, 255),
	Shaft = Color3.fromRGB(90, 220, 180),
	Forge = Color3.fromRGB(200, 120, 255),
}

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD_LABEL[prompt.GamepadKeyCode] or "X"
	end
	local k = prompt.KeyboardKeyCode.Name
	return #k <= 2 and k or string.sub(k, 1, 3)
end

local function build(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType, gui: Instance): () -> ()
	local accent = ACTION_COLOR[prompt:GetAttribute("Action") or ""] or C.purple
	local bb = new("BillboardGui", {
		Name = "Prompt",
		Size = UDim2.fromOffset(320, 96),
		StudsOffset = Vector3.new(0, 3, 0),
		AlwaysOnTop = true,
		Active = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Adornee = prompt.Parent,
		Parent = gui,
	})
	local holder = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = bb })
	local scale = new("UIScale", { Scale = 0, Parent = holder })
	local card = Theme.glass({ Size = UDim2.new(1, -40, 0, 70), Position = UDim2.new(0, 40, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Radius = 22, Parent = holder })
	-- accent strip
	local strip = new("Frame", { Size = UDim2.new(0, 6, 1, -20), Position = UDim2.new(1, -14, 0, 10), BackgroundColor3 = accent, Parent = card })
	Theme.corner(3).Parent = strip
	-- key badge (candy button)
	local badge = Theme.button({ Size = UDim2.fromOffset(76, 80), Position = UDim2.new(0, 0, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Color = Color3.fromRGB(250, 246, 255), Radius = 20, Lip = 6, Text = keyText(prompt, inputType), TextSize = inputType == Enum.ProximityPromptInputType.Touch and 22 or 34, Parent = holder })
	local badgeLabel = Theme.buttonLabel(badge)
	badgeLabel.TextColor3 = C.ink
	local s = badgeLabel:FindFirstChildOfClass("UIStroke")
	if s then
		s.Color = Color3.new(1, 1, 1)
		s.Thickness = 1
	end
	local face = badge:FindFirstChild("Face") :: Frame
	local ring = new("Frame", { Name = "Ring", Size = UDim2.new(1, 8, 1, 8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = face })
	Theme.corner(24).Parent = ring
	local ringStroke = Theme.stroke(4, accent, 0)
	ringStroke.Parent = ring
	-- texts
	local action = Theme.text({ Size = UDim2.new(1, -66, 0, 34), Position = UDim2.fromOffset(46, 8), Text = prompt.ActionText, TextXAlignment = Enum.TextXAlignment.Left, Stroke = 2.4, MaxSize = 30, Parent = card })
	local object = Theme.text({ Size = UDim2.new(1, -66, 0, 20), Position = UDim2.fromOffset(46, 42), Text = prompt.ObjectText, TextColor3 = Theme.lighter(accent, 0.35), TextXAlignment = Enum.TextXAlignment.Left, Font = Theme.FONT_BODY, Stroke = 1.6, MaxSize = 17, Parent = card })
	-- hold progress
	local fill, barBg = Theme.bar(card, UDim2.new(1, -66, 0, 8), UDim2.new(0, 46, 1, -12), accent, Theme.darker(accent, 0.2))
	barBg.Visible = prompt.HoldDuration > 0
	-- pop in
	Theme.tween(scale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
	local conns: { RBXScriptConnection } = {}
	local holdStart: number? = nil
	table.insert(conns, prompt.PromptButtonHoldBegan:Connect(function()
		holdStart = os.clock()
	end))
	table.insert(conns, prompt.PromptButtonHoldEnded:Connect(function()
		holdStart = nil
		Theme.tween(fill, 0.15, { Size = UDim2.fromScale(0, 1) })
	end))
	table.insert(conns, prompt.Triggered:Connect(function()
		Theme.tween(scale, 0.08, { Scale = 0.9 }, Enum.EasingStyle.Quad)
		task.delay(0.08, function()
			Theme.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
	end))
	table.insert(conns, prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		action.Text = prompt.ActionText
	end))
	table.insert(conns, prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
		object.Text = prompt.ObjectText
	end))
	-- click / tap on the card triggers the prompt
	table.insert(conns, holder.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldBegin()
		end
	end))
	table.insert(conns, holder.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldEnd()
		end
	end))
	-- idle: gentle float + ring pulse
	local t0 = os.clock()
	table.insert(conns, RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		bb.StudsOffset = Vector3.new(0, 3 + math.sin(t * 2.2) * 0.12, 0)
		ringStroke.Transparency = 0.25 + (math.sin(t * 4) + 1) * 0.3
		if holdStart and prompt.HoldDuration > 0 then
			fill.Size = UDim2.fromScale(math.clamp((os.clock() - holdStart) / prompt.HoldDuration, 0, 1), 1)
		end
	end))
	local _ = face
	return function()
		for _, c in conns do
			c:Disconnect()
		end
		Theme.tween(scale, 0.16, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.delay(0.17, function()
			bb:Destroy()
		end)
	end
end

local function customize(pp: Instance)
	if pp:IsA("ProximityPrompt") then
		pp.Style = Enum.ProximityPromptStyle.Custom
	end
end

function Prompts.start()
	-- billboards only render as PlayerGui descendants outside of ScreenGuis
	local gui = new("Folder", { Name = "RiftRushPrompts", Parent = player:WaitForChild("PlayerGui") })
	for _, d in workspace:GetDescendants() do
		customize(d)
	end
	workspace.DescendantAdded:Connect(customize)
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		local cleanup = build(prompt, inputType, gui)
		prompt.PromptHidden:Wait()
		cleanup()
	end)
	local _ = UserInputService
end

return Prompts
