-- Centred modal window shared by the Ops Computer, Store, Shelf and Desk screens.
--   local m = Modal.new("ShelfUI", { width = 560, height = 520 })
--   m.setTitle(text), m.setOpen(bool), m.isOpen(), m.clear()
--   m.section(order, text), m.row(order, height?) -> Frame, m.confirm(parent, text, confirmText, variant, size, fn)
--   m.armed() -> true while a confirm button is waiting for its second click (pause re-renders)
--   m.tabBar (Frame with a horizontal layout; hidden when unused), m.content (ScrollingFrame)
--   m.onClose (function or nil)
-- Closes with X, a click outside, Q or Esc. Opening one closes the others.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Theme = require(script.Parent.Theme)

local C = Theme.Colors
local CONFIRM_SECONDS = 4
local Modal = {}
local all = {}

function Modal.new(name, options)
	options = options or {}
	local m = {}
	m.onClose = nil :: (() -> ())?
	local gui = Theme.Screen(name, Players.LocalPlayer:WaitForChild("PlayerGui"), options.displayOrder or 18)
	gui.Enabled = false

	local overlay = Instance.new("TextButton")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = C.Overlay
	overlay.BackgroundTransparency = 0.4
	overlay.Text = ""
	overlay.AutoButtonColor = false
	overlay.Parent = gui

	local window = Theme.Card(gui, UDim.new(0.86, 0), 0)
	window.AutomaticSize = Enum.AutomaticSize.None
	window.Size = UDim2.new(0.86, 0, 0.84, 0)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(options.width or 1100, options.height or 720)
	limit.Parent = window

	local header = Theme.Group(window, 32)
	local titleLabel = Theme.Label(header, "", "Title", { TextSize = 20, Size = UDim2.new(1, -40, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	local close = Theme.Button(header, "X", "Ghost", UDim2.new(0, 32, 0, 32))
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, 0, 0, 0)
	close.TextSize = 18

	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.new(0, 0, 0, 40)
	tabBar.Size = UDim2.new(1, 0, 0, 32)
	tabBar.BackgroundTransparency = 1
	tabBar.Visible = false
	tabBar.Parent = window
	Theme.Row(tabBar, 6)

	local content = Instance.new("ScrollingFrame")
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 6
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.CanvasSize = UDim2.new()
	content.Parent = window
	Theme.Stack(content, 10)

	local function layoutContent()
		local top = if tabBar.Visible then 80 else 42
		content.Position = UDim2.new(0, 0, 0, top)
		content.Size = UDim2.new(1, 0, 1, -top)
	end
	tabBar:GetPropertyChangedSignal("Visible"):Connect(layoutContent)
	layoutContent()

	local confirmArmedUntil = 0

	function m.setTitle(text)
		titleLabel.Text = text
	end
	function m.isOpen()
		return gui.Enabled
	end
	function m.setOpen(open)
		if open then
			for _, other in ipairs(all) do
				if other ~= m and other.isOpen() then other.setOpen(false) end
			end
		end
		gui.Enabled = open
		if not open and m.onClose then m.onClose() end
	end
	function m.armed()
		return os.clock() < confirmArmedUntil
	end
	function m.clear()
		for _, child in ipairs(content:GetChildren()) do
			if not child:IsA("UIListLayout") then child:Destroy() end
		end
	end
	function m.section(order, title)
		return Theme.Label(content, title, "Label", { LayoutOrder = order })
	end
	function m.row(order, height)
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, -12, 0, height or 0)
		if not height then card.AutomaticSize = Enum.AutomaticSize.Y end
		card.BackgroundColor3 = C.Inset
		card.Parent = content
		Theme.Corner(card, 10)
		Theme.Pad(card, 10)
		return card
	end
	-- A button that needs a second click within CONFIRM_SECONDS
	function m.confirm(parent, text, confirmText, variant, size, onConfirm)
		local b = Theme.Button(parent, text, variant, size)
		local armedUntil = 0
		b.Activated:Connect(function()
			if os.clock() < armedUntil then
				armedUntil = 0
				confirmArmedUntil = 0
				onConfirm()
				return
			end
			armedUntil = os.clock() + CONFIRM_SECONDS
			confirmArmedUntil = armedUntil
			b.Text = confirmText
			task.delay(CONFIRM_SECONDS, function()
				if os.clock() >= armedUntil and b.Parent then b.Text = text end
			end)
		end)
		return b
	end
	-- A label + button row: title, detail, and an optional right-hand button
	function m.actionRow(order, title, detail, buttonText, variant, onClick, height)
		local card = m.row(order, height or 52)
		Theme.Label(card, title, "Title", { Size = UDim2.new(0.62, 0, 0, 20), TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd })
		Theme.Label(card, detail or "", "Caption", {
			Position = UDim2.new(0, 0, 0, 20),
			Size = UDim2.new(0.62, 0, 0, 16),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local b
		if buttonText then
			b = Theme.Button(card, buttonText, variant, UDim2.new(0, 190, 0, 32))
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, 0, 0.5, 0)
			b.TextSize = 13
			if onClick then b.Activated:Connect(onClick) end
		end
		return card, b
	end

	close.Activated:Connect(function() m.setOpen(false) end)
	overlay.Activated:Connect(function() m.setOpen(false) end)
	UserInputService.InputBegan:Connect(function(input)
		if gui.Enabled and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.Escape)
			and not UserInputService:GetFocusedTextBox() then
			m.setOpen(false)
		end
	end)

	m.gui, m.window, m.content, m.tabBar = gui, window, content, tabBar
	table.insert(all, m)
	return m
end

-- True while any Modal window is open (the tutorial card steps aside)
function Modal.AnyOpen()
	for _, m in ipairs(all) do
		if m.isOpen() then return true end
	end
	return false
end

return Modal
