--!strict
-- Visual language of the UI plus tiny element factories. Every screen is built from these so spacing,
-- colors, corner radii and button feel are consistent everywhere.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureVisual = require(ReplicatedStorage.Shared.CreatureVisual)

local Theme = {}

Theme.FONT = Enum.Font.FredokaOne
Theme.FONT_BODY = Enum.Font.GothamBold
Theme.C = {
	ink = Color3.fromRGB(34, 26, 58),
	panel = Color3.fromRGB(255, 250, 240),
	panel2 = Color3.fromRGB(240, 232, 255),
	stroke = Color3.fromRGB(46, 34, 82),
	coin = Color3.fromRGB(255, 205, 60),
	crystal = Color3.fromRGB(110, 230, 255),
	green = Color3.fromRGB(90, 210, 110),
	red = Color3.fromRGB(240, 90, 100),
	pink = Color3.fromRGB(255, 110, 200),
	purple = Color3.fromRGB(140, 90, 240),
	blue = Color3.fromRGB(70, 160, 255),
	orange = Color3.fromRGB(255, 150, 60),
	grey = Color3.fromRGB(170, 165, 185),
	white = Color3.new(1, 1, 1),
}

export type Props = { [string]: any }

function Theme.new(className: string, props: Props?, children: { Instance }?): any
	local inst = Instance.new(className) :: any
	for k, v in props or {} do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end
local new = Theme.new

function Theme.corner(r: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end

function Theme.stroke(thickness: number, color: Color3?, transparency: number?): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = color or Theme.C.stroke,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Theme.textStroke(thickness: number, color: Color3?): UIStroke
	return new("UIStroke", { Thickness = thickness, Color = color or Theme.C.stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual })
end

function Theme.pad(px: number): UIPadding
	local u = UDim.new(0, px)
	return new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Theme.gradient(a: Color3, b: Color3, rot: number?): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 })
end

function Theme.list(dir: Enum.FillDirection, spacing: number, align: Enum.HorizontalAlignment?, valign: Enum.VerticalAlignment?): UIListLayout
	return new("UIListLayout", {
		FillDirection = dir,
		Padding = UDim.new(0, spacing),
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

function Theme.text(props: Props): TextLabel
	local defaults: Props = {
		BackgroundTransparency = 1,
		Font = Theme.FONT,
		TextColor3 = Theme.C.white,
		TextScaled = true,
		Text = "",
	}
	for k, v in props do
		defaults[k] = v
	end
	local strokeW = defaults.Stroke
	defaults.Stroke = nil
	defaults.MaxSize = nil
	local t = new("TextLabel", defaults)
	if strokeW then
		Theme.textStroke(strokeW).Parent = t
	end
	new("UITextSizeConstraint", { MaxTextSize = props.MaxSize or 40, Parent = t })
	return t
end

-- Chunky game button: colored body, darker drop edge, press/hover animation.
function Theme.button(props: Props, onClick: (() -> ())?): TextButton
	local color: Color3 = props.Color or Theme.C.green
	local b = new("TextButton", {
		Name = props.Name or "Button",
		Size = props.Size or UDim2.fromOffset(160, 50),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	Theme.corner(props.Radius or 12).Parent = b
	Theme.stroke(3).Parent = b
	Theme.gradient(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200), 90).Parent = b
	local label = Theme.text({
		Name = "Label",
		Size = UDim2.new(1, -12, 1, -8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = props.Text or "",
		Stroke = 2,
		MaxSize = props.TextSize or 26,
		Parent = b,
	})
	local scale = new("UIScale", { Parent = b })
	local function tween(s: number)
		TweenService:Create(scale, TweenInfo.new(0.08, Enum.EasingStyle.Quad), { Scale = s }):Play()
	end
	b.MouseEnter:Connect(function()
		tween(1.05)
	end)
	b.MouseLeave:Connect(function()
		tween(1)
	end)
	b.MouseButton1Down:Connect(function()
		tween(0.93)
	end)
	b.MouseButton1Up:Connect(function()
		tween(1.05)
	end)
	if onClick then
		b.Activated:Connect(function()
			if b:GetAttribute("Disabled") then
				return
			end
			onClick()
		end)
	end
	local _ = label
	return b
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?, disabled: boolean?)
	if text then
		(b:FindFirstChild("Label") :: TextLabel).Text = text
	end
	if color then
		b.BackgroundColor3 = color
	end
	b:SetAttribute("Disabled", disabled == true)
	b.BackgroundTransparency = disabled and 0.35 or 0
end

function Theme.panel(props: Props): Frame
	local f = new("Frame", {
		Name = props.Name or "Panel",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = props.Color or Theme.C.panel,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	Theme.corner(props.Radius or 16).Parent = f
	Theme.stroke(props.StrokeWidth or 4).Parent = f
	return f
end

-- Coin icon drawn with frames (gold disc, inner rim, shine).
function Theme.coinIcon(size: number, parent: Instance?): Frame
	local f = new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.fromRGB(255, 196, 40), Parent = parent })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = f })
	Theme.stroke(2).Parent = f
	local inner = new("Frame", {
		Size = UDim2.fromScale(0.62, 0.62),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 226, 110),
		Parent = f,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = inner })
	new("UIStroke", { Thickness = 1.5, Color = Color3.fromRGB(205, 140, 20), Parent = inner })
	local shine = new("Frame", {
		Size = UDim2.fromScale(0.22, 0.22),
		Position = UDim2.fromScale(0.28, 0.24),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = f,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = shine })
	return f
end

-- Crystal icon: rotated square gem with a facet highlight.
function Theme.crystalIcon(size: number, parent: Instance?, color: Color3?): Frame
	local holder = new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Parent = parent })
	local gem = new("Frame", {
		Size = UDim2.fromScale(0.66, 0.66),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = 45,
		BackgroundColor3 = color or Theme.C.crystal,
		Parent = holder,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 3), Parent = gem })
	Theme.stroke(2).Parent = gem
	Theme.gradient(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 200), 45).Parent = gem
	local facet = new("Frame", {
		Size = UDim2.fromScale(0.4, 0.4),
		Position = UDim2.fromScale(0.15, 0.15),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.35,
		Parent = gem,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 2), Parent = facet })
	return holder
end

-- A 3D icon: renders a model in a ViewportFrame with a fixed camera.
function Theme.viewport(model: Model, size: UDim2, parent: Instance?, yaw: number?, dist: number?): ViewportFrame
	local vf = new("ViewportFrame", {
		Size = size,
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 205),
		LightColor = Color3.fromRGB(255, 250, 235),
		LightDirection = Vector3.new(-0.6, -1, -0.8),
		Parent = parent,
	})
	local cam = new("Camera", { FieldOfView = 32, Parent = vf })
	vf.CurrentCamera = cam
	local wm = new("WorldModel", { Parent = vf })
	model.Parent = wm
	local cf, ext = model:GetBoundingBox()
	local r = math.max(ext.X, ext.Y, ext.Z)
	local d = (dist or 1.9) * r
	local a = math.rad(yaw or 200)
	local center = cf.Position
	cam.CFrame = CFrame.lookAt(center + Vector3.new(math.sin(a) * d, r * 0.35, math.cos(a) * d), center)
	return vf
end

function Theme.creatureIcon(id: string, size: UDim2, parent: Instance?, silhouette: boolean?): ViewportFrame
	local m = CreatureVisual.build(id, 1)
	if silhouette then
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Color = Color3.fromRGB(40, 32, 70)
				p.Material = Enum.Material.SmoothPlastic
				p.Transparency = p.Transparency > 0.9 and 1 or 0
			elseif p:IsA("Light") then
				p:Destroy()
			end
		end
	end
	-- creatures face -Z; yaw 200 shows a 3/4 front view
	return Theme.viewport(m, size, parent, 160)
end

function Theme.fmt(n: number): string
	n = math.floor(n)
	if n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function Theme.tween(obj: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

return Theme
