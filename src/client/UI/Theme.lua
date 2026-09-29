-- Shared look for every client panel: colours, type, spacing, and small
-- component helpers (cards, labels, buttons, progress bars). Change the style
-- here, not in individual panels.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = {}

Theme.Colors = {
	Card = Color3.fromRGB(255, 255, 255),
	Inset = Color3.fromRGB(244, 246, 250),
	Stroke = Color3.fromRGB(222, 227, 235),
	Text = Color3.fromRGB(17, 24, 39),
	SubText = Color3.fromRGB(100, 108, 122),
	Muted = Color3.fromRGB(156, 163, 175),
	Primary = Color3.fromRGB(37, 99, 235),
	Success = Color3.fromRGB(22, 163, 74),
	Warning = Color3.fromRGB(234, 88, 12),
	Danger = Color3.fromRGB(220, 38, 38),
	Disabled = Color3.fromRGB(203, 208, 216),
	Track = Color3.fromRGB(229, 233, 240),
	Overlay = Color3.fromRGB(15, 23, 42),
}

Theme.Fonts = {
	Regular = Enum.Font.Gotham,
	Medium = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
	Black = Enum.Font.GothamBlack,
}

-- Text styles: { size, font, color }
Theme.Text = {
	Hero = { 30, "Black", "Text" },
	Title = { 16, "Bold", "Text" },
	Body = { 14, "Medium", "Text" },
	Caption = { 12, "Medium", "SubText" },
	Label = { 11, "Bold", "Muted" }, -- small caps-style section labels
}

Theme.Radius = 12
Theme.Padding = 12
Theme.Gap = 8
Theme.Margin = 16

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.Radius)
	c.Parent = parent
	return c
end
Theme.Corner = corner

local function padding(parent, all)
	local p = Instance.new("UIPadding")
	local u = UDim.new(0, all or Theme.Padding)
	p.PaddingTop, p.PaddingBottom, p.PaddingLeft, p.PaddingRight = u, u, u, u
	p.Parent = parent
	return p
end
Theme.Pad = padding

-- Vertical stack layout
function Theme.Stack(parent, gap)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap or Theme.Gap)
	layout.Parent = parent
	return layout
end

-- Horizontal row layout
function Theme.Row(parent, gap, align)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = align or Enum.HorizontalAlignment.Left
	layout.Padding = UDim.new(0, gap or Theme.Gap)
	layout.Parent = parent
	return layout
end

-- Screen size + device --------------------------------------------------------------
local function viewport()
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 800)
end

-- Phone / tablet without a mouse: tap controls, bigger minimum UI scale, clear of the jump button.
-- Studio's device emulator reports touch but keeps the mouse, so in Studio touch alone counts.
function Theme.IsTouch()
	return UserInputService.TouchEnabled and (not UserInputService.MouseEnabled or RunService:IsStudio())
end

-- UI scale for the current screen: 1 at 1280×800 and above, down to 0.7 on small screens
-- (0.8 on touch, so buttons stay big enough for a thumb)
function Theme.ScreenScale()
	local size = viewport()
	return math.clamp(math.min(size.X / 1280, size.Y / 800), if Theme.IsTouch() then 0.8 else 0.7, 1)
end

-- Usable screen area in UI units (below the Roblox top bar, after the UI scale)
function Theme.ViewSize()
	local inset = GuiService:GetGuiInset()
	return (viewport() - inset) / Theme.ScreenScale()
end

-- Phone-sized screen: compact layouts (collapsed Facility card, Phone fitted to the height)
function Theme.Compact()
	local view = Theme.ViewSize()
	return view.Y < 600 or view.X < 900
end

-- Bottom-right area the touch jump button covers, in UI units (zero without touch controls).
-- Matches Roblox's TouchGui: 70 px button at (right − 95, bottom − 90) on small screens.
function Theme.TouchReserve()
	if not UserInputService.TouchEnabled then return Vector2.zero end
	local size = viewport()
	local px = if math.min(size.X, size.Y) <= 500 then Vector2.new(95, 90) else Vector2.new(170, 210)
	return px / Theme.ScreenScale()
end

-- Top-right Settings / DEV pills: panels that reach the top of the screen stay below them
Theme.TOP_PILLS = 52 -- margin 16 + pill 28 + gap 8

-- fn() now (deferred) and whenever the screen size changes
function Theme.OnResize(fn)
	task.defer(fn)
	local camera = workspace.CurrentCamera
	if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(fn) end
end

-- ScreenGui with the shared defaults

function Theme.Screen(name, playerGui, displayOrder)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 0
	-- Shrinks the whole screen's UI on small viewports (e.g. a docked Studio window)
	local scale = Instance.new("UIScale")
	scale.Scale = Theme.ScreenScale()
	scale.Parent = gui
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			scale.Scale = Theme.ScreenScale()
		end)
	end
	gui.Parent = playerGui
	return gui
end

-- White card with a soft border; height follows its content unless `height` is given
function Theme.Card(parent, width, height)
	local card = Instance.new("Frame")
	card.BackgroundColor3 = Theme.Colors.Card
	card.BorderSizePixel = 0
	card.Size = UDim2.new(width.Scale, width.Offset, 0, height or 0)
	if not height then card.AutomaticSize = Enum.AutomaticSize.Y end
	corner(card)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Stroke
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card
	padding(card)
	card.Parent = parent
	return card
end

function Theme.Label(parent, text, style, props)
	local spec = Theme.Text[style or "Body"]
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Theme.Fonts[spec[2]]
	l.TextSize = spec[1]
	l.TextColor3 = Theme.Colors[spec[3]]
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Size = UDim2.new(1, 0, 0, spec[1] + 6)
	l.Text = text or ""
	for k, v in pairs(props or {}) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- variant: "Primary" | "Secondary" | "Success" | "Danger" | "Ghost"
function Theme.Button(parent, text, variant, size)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.Font = Theme.Fonts.Bold
	b.TextSize = 14
	b.Text = text
	b.Size = size or UDim2.new(1, 0, 0, 34)
	corner(b, 8)
	Theme.SetVariant(b, variant or "Primary")
	b.Parent = parent
	return b
end

function Theme.SetVariant(button, variant)
	if variant == "Secondary" then
		button.BackgroundColor3 = Theme.Colors.Inset
		button.TextColor3 = Theme.Colors.Text
		button.BackgroundTransparency = 0
	elseif variant == "Ghost" then
		button.BackgroundTransparency = 1
		button.TextColor3 = Theme.Colors.SubText
	elseif variant == "Disabled" then
		button.BackgroundColor3 = Theme.Colors.Disabled
		button.TextColor3 = Color3.new(1, 1, 1)
		button.BackgroundTransparency = 0
	else
		button.BackgroundColor3 = Theme.Colors[variant] or Theme.Colors.Primary
		button.TextColor3 = Color3.new(1, 1, 1)
		button.BackgroundTransparency = 0
	end
end

-- Rounded progress bar; returns frame, fill. Set fill.Size = UDim2.fromScale(alpha, 1)
function Theme.Bar(parent, height, color)
	local track = Instance.new("Frame")
	track.BackgroundColor3 = Theme.Colors.Track
	track.BorderSizePixel = 0
	track.Size = UDim2.new(1, 0, 0, height or 8)
	corner(track, 999)
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color or Theme.Colors.Primary
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	corner(fill, 999)
	fill.Parent = track
	track.Parent = parent
	return track, fill
end

-- Transparent container that sizes to its children (for rows inside cards)
function Theme.Group(parent, height)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, height or 0)
	if not height then f.AutomaticSize = Enum.AutomaticSize.Y end
	f.Parent = parent
	return f
end

return Theme
