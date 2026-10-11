--!strict
-- Rift Rush UI design system. Glossy "candy" buttons with a 3D lip, glass panels with an inner
-- highlight, rendered 3D icons, and smooth tweened values. Every screen is built from these.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureVisual = require(ReplicatedStorage.Shared.CreatureVisual)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local Theme = {}

Theme.Icons = Icons
Theme.FONT = Enum.Font.FredokaOne
Theme.FONT_BODY = Enum.Font.GothamBold
Theme.C = {
	ink = Color3.fromRGB(38, 28, 66),
	panel = Color3.fromRGB(255, 250, 242),
	panel2 = Color3.fromRGB(242, 236, 255),
	glass = Color3.fromRGB(30, 36, 92),
	stroke = Color3.fromRGB(14, 16, 44),
	coin = Color3.fromRGB(255, 208, 70),
	crystal = Color3.fromRGB(110, 230, 255),
	green = Color3.fromRGB(86, 214, 110),
	red = Color3.fromRGB(242, 88, 104),
	pink = Color3.fromRGB(255, 110, 200),
	purple = Color3.fromRGB(150, 98, 250),
	blue = Color3.fromRGB(72, 160, 255),
	orange = Color3.fromRGB(255, 152, 60),
	grey = Color3.fromRGB(160, 154, 182),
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

local function darker(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), k)
end
local function lighter(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), k)
end
Theme.darker = darker
Theme.lighter = lighter

function Theme.tween(obj: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

function Theme.corner(r: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end

function Theme.stroke(thickness: number, color: Color3?, transparency: number?): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = color or Theme.C.stroke,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

function Theme.textStroke(thickness: number, color: Color3?): UIStroke
	return new("UIStroke", { Thickness = thickness, Color = color or Theme.C.stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round })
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

function Theme.icon(name: string, size: UDim2, parent: Instance?, props: Props?): ImageLabel
	local img = new("ImageLabel", {
		Name = "Icon",
		Size = size,
		BackgroundTransparency = 1,
		Image = Icons[name] or "",
		ScaleType = Enum.ScaleType.Fit,
		Parent = parent,
	})
	for k, v in props or {} do
		(img :: any)[k] = v
	end
	return img
end

-- Glossy highlight across the top half of a rounded shape.
local function shine(parent: Instance, radius: number)
	local s = new("Frame", {
		Name = "Shine",
		Size = UDim2.new(1, -8, 0.42, 0),
		Position = UDim2.fromOffset(4, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = parent,
	})
	Theme.corner(math.max(4, radius - 3)).Parent = s
	new("UIGradient", {
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = 90,
		Parent = s,
	})
	return s
end
Theme.shine = shine

-- Candy button: dark lip below, colored face with gradient + shine, physical press, smooth hover.
-- Returns the TextButton (input + layout); visuals live in its child "Face". The label is "Label".
function Theme.button(props: Props, onClick: (() -> ())?): TextButton
	local color: Color3 = props.Color or Theme.C.green
	local radius = props.Radius or 14
	local lip = props.Lip or 5
	local b = new("TextButton", {
		Name = props.Name or "Button",
		Size = props.Size or UDim2.fromOffset(160, 50),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = props.LayoutOrder or 0,
		ZIndex = props.ZIndex or 1,
		Parent = props.Parent,
	})
	local lipFrame = new("Frame", { Name = "Lip", Size = UDim2.new(1, 0, 1, -lip), Position = UDim2.fromOffset(0, lip), BackgroundColor3 = darker(color, 0.38), Parent = b })
	Theme.corner(radius).Parent = lipFrame
	Theme.stroke(3).Parent = lipFrame
	local face = new("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -lip), BackgroundColor3 = color, Parent = b })
	Theme.corner(radius).Parent = face
	Theme.stroke(3).Parent = face
	Theme.gradient(lighter(color, 0.25), darker(color, 0.08), 90).Parent = face
	shine(face, radius)
	local label = Theme.text({
		Name = "Label",
		Size = UDim2.new(1, -14, 1, -8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = props.Text or "",
		Stroke = 2.4,
		MaxSize = props.TextSize or 26,
		ZIndex = 3,
		Parent = face,
	})
	local scale = new("UIScale", { Parent = b })
	local hovering = false
	b.MouseEnter:Connect(function()
		hovering = true
		if not b:GetAttribute("Disabled") then
			Theme.tween(scale, 0.18, { Scale = 1.05 }, Enum.EasingStyle.Back)
		end
	end)
	b.MouseLeave:Connect(function()
		hovering = false
		Theme.tween(scale, 0.18, { Scale = 1 })
		Theme.tween(face, 0.1, { Position = UDim2.new() })
	end)
	b.MouseButton1Down:Connect(function()
		if b:GetAttribute("Disabled") then
			return
		end
		Theme.tween(face, 0.06, { Position = UDim2.fromOffset(0, lip - 1) }, Enum.EasingStyle.Quad)
		Theme.tween(scale, 0.08, { Scale = 0.97 }, Enum.EasingStyle.Quad)
	end)
	b.MouseButton1Up:Connect(function()
		Theme.tween(face, 0.16, { Position = UDim2.new() }, Enum.EasingStyle.Back)
		Theme.tween(scale, 0.16, { Scale = hovering and 1.05 or 1 }, Enum.EasingStyle.Back)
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

function Theme.buttonLabel(b: Instance): TextLabel
	return b:FindFirstChild("Label", true) :: TextLabel
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?, disabled: boolean?)
	local face = b:FindFirstChild("Face") :: Frame
	local lipFrame = b:FindFirstChild("Lip") :: Frame
	if text then
		Theme.buttonLabel(b).Text = text
	end
	if color and face then
		face.BackgroundColor3 = color
		local g = face:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = ColorSequence.new(lighter(color, 0.25), darker(color, 0.08))
		end
		lipFrame.BackgroundColor3 = darker(color, 0.38)
	end
	b:SetAttribute("Disabled", disabled == true)
	if face then
		face.BackgroundTransparency = disabled and 0.25 or 0
		lipFrame.BackgroundTransparency = disabled and 0.25 or 0
		Theme.buttonLabel(b).TextTransparency = disabled and 0.25 or 0
	end
end

-- Panel: rounded body with a soft vertical gradient, dark outline and a faint inner highlight.
function Theme.panel(props: Props): Frame
	local color: Color3 = props.Color or Theme.C.panel
	local radius = props.Radius or 18
	local f = new("Frame", {
		Name = props.Name or "Panel",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = color,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	Theme.corner(radius).Parent = f
	Theme.stroke(props.StrokeWidth or 3).Parent = f
	Theme.gradient(lighter(color, 0.08), darker(color, 0.06), 90).Parent = f
	local inner = new("Frame", {
		Name = "Inner",
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.fromOffset(3, 3),
		BackgroundTransparency = 1,
		ZIndex = f.ZIndex,
		Parent = f,
	})
	Theme.corner(math.max(4, radius - 3)).Parent = inner
	Theme.stroke(2, Color3.fromRGB(150, 180, 255), 0.62).Parent = inner
	return f
end

-- Dark glass panel for the HUD.
function Theme.glass(props: Props): Frame
	props.Color = props.Color or Theme.C.glass
	local f = Theme.panel(props)
	f.BackgroundTransparency = props.Transparency or 0.12
	local g = f:FindFirstChildOfClass("UIGradient") :: UIGradient
	g.Color = ColorSequence.new(lighter(props.Color, 0.12), darker(props.Color, 0.15))
	return f
end

-- Progress bar with a gradient fill and shine; returns the fill frame (tween its Size X scale).
function Theme.bar(parent: Instance, size: UDim2, pos: UDim2, a: Color3, b: Color3): (Frame, Frame)
	local bg = new("Frame", { Name = "Bar", Size = size, Position = pos, BackgroundColor3 = Color3.fromRGB(18, 12, 38), Parent = parent })
	Theme.corner(100).Parent = bg
	Theme.stroke(2).Parent = bg
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = a, Parent = bg })
	Theme.corner(100).Parent = fill
	Theme.gradient(lighter(a, 0.15), b, 0).Parent = fill
	local s = new("Frame", { Size = UDim2.new(1, -6, 0.38, 0), Position = UDim2.fromOffset(3, 2), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, Parent = fill })
	Theme.corner(100).Parent = s
	return fill, bg
end

function Theme.coinIcon(size: number, parent: Instance?): ImageLabel
	return Theme.icon("coin", UDim2.fromOffset(size, size), parent)
end

function Theme.crystalIcon(size: number, parent: Instance?, _color: Color3?): ImageLabel
	return Theme.icon("gem", UDim2.fromOffset(size, size), parent)
end

-- A 3D icon: renders a model in a ViewportFrame with a fixed camera.
function Theme.viewport(model: Model, size: UDim2, parent: Instance?, yaw: number?, dist: number?): ViewportFrame
	local vf = new("ViewportFrame", {
		Size = size,
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 196, 214),
		LightColor = Color3.fromRGB(255, 248, 232),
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

-- Painted creature portrait; unknown creatures show as a dark silhouette.
function Theme.creatureIcon(id: string, size: UDim2, parent: Instance?, silhouette: boolean?): ImageLabel
	local img = new("ImageLabel", {
		Name = "Portrait",
		Size = size,
		BackgroundTransparency = 1,
		Image = (Icons :: any).Portrait[id] or "",
		ScaleType = Enum.ScaleType.Fit,
		ImageColor3 = silhouette and Color3.fromRGB(40, 30, 70) or Color3.new(1, 1, 1),
		Parent = parent,
	})
	return img
end

-- Shiny look for a painted portrait: a slow cyan-white-pink shimmer across it plus a sparkle badge.
Theme.SHINY = Color3.fromRGB(110, 230, 255)
function Theme.shiny(img: ImageLabel, badge: boolean?)
	local g = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(140, 235, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 165, 240)),
		}),
		Rotation = 35,
		Offset = Vector2.new(-0.45, 0),
		Parent = img,
	})
	TweenService:Create(g, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Offset = Vector2.new(0.45, 0) }):Play()
	if badge ~= false then
		Theme.icon("star", UDim2.fromScale(0.3, 0.3), img, { Name = "ShinyBadge", Position = UDim2.fromScale(0.02, 0.02), ImageColor3 = Theme.SHINY, ZIndex = img.ZIndex + 1 })
	end
end

-- Egg model for viewports: the smooth Blender egg painted in this egg's colors (part fallback).
function Theme.eggModel(eggId: string): Model
	local egg = (require(ReplicatedStorage.Shared.Config.Creatures) :: any).Eggs[eggId]
	local mesh = ReplicatedStorage:FindFirstChild("EggMesh")
	if mesh then
		local em = mesh:Clone() :: Model
		for _, d in em:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				if d:GetAttribute("Tag") == "Accent" then
					d.Color = egg.color
					d.Material = Enum.Material.SmoothPlastic
				elseif d:GetAttribute("Tag") == "Crystal" then
					d.Color = egg.accent
				end
			end
		end
		return em
	end
	local m = Instance.new("Model")
	local e = new("Part", { Name = "Shell", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2.5, 2), Color = egg.color, Anchored = true, Parent = m })
	m.PrimaryPart = e
	for i = -1, 1 do
		new("Part", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 2.03 - math.abs(i) * 0.45, 2.03 - math.abs(i) * 0.45), CFrame = CFrame.new(0, i * 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = egg.accent, Material = Enum.Material.Neon, Anchored = true, Parent = m })
	end
	return m
end

-- 3D model of a creature in a viewport (still used where the turntable matters).
function Theme.creatureModel(id: string, size: UDim2, parent: Instance?): ViewportFrame
	return Theme.viewport(CreatureVisual.build(id, 1), size, parent, 160)
end

-- Picture of an owned creature: the painted portrait, or for a shiny the real recolored 3D model
-- (a painted portrait can't show the new colors) with a sparkle badge.
function Theme.petIcon(id: string, shiny: boolean?, size: UDim2, parent: Instance?, noBadge: boolean?): GuiObject
	if not shiny then
		return Theme.creatureIcon(id, size, parent)
	end
	local vf = Theme.viewport(CreatureVisual.build(id .. "~", 1), size, parent, 200, 1.85)
	vf.Name = "Portrait"
	vf.Ambient = Color3.fromRGB(215, 225, 240)
	if noBadge then
		return vf
	end
	Theme.icon("star", UDim2.fromScale(0.3, 0.3), vf, { Name = "ShinyBadge", Position = UDim2.fromScale(0.02, 0.02), ImageColor3 = Theme.SHINY, ZIndex = vf.ZIndex + 1 })
	return vf
end

function Theme.fmt(n: number): string
	n = math.floor(n)
	if n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e5 then
		return string.format("%.1fK", n / 1e3)
	end
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- Smoothly counts a label from its current value to `target` (number formatting via Theme.fmt).
local counters: { [TextLabel]: NumberValue } = {}
function Theme.countTo(label: TextLabel, target: number, suffix: string?, duration: number?)
	local nv = counters[label]
	if not nv then
		local v = Instance.new("NumberValue")
		v.Value = target
		counters[label] = v
		v.Changed:Connect(function(x)
			label.Text = Theme.fmt(x) .. (label:GetAttribute("Suffix") or "")
		end)
		label:SetAttribute("Suffix", suffix or "")
		label.Text = Theme.fmt(target) .. (suffix or "")
		label.Destroying:Connect(function()
			counters[label] = nil
			v:Destroy()
		end)
		return
	end
	label:SetAttribute("Suffix", suffix or "")
	TweenService:Create(nv, TweenInfo.new(duration or 0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Value = target }):Play()
end

return Theme
