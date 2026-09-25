-- Staff (bottom centre, right of Build): hire and fire roles. Hiring needs a
-- free Desk seat; the server checks tier, max, seats and cash.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local StaffCatalog = require(ReplicatedStorage.Shared.StaffCatalog)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Panels = require(script.Parent.Panels)

local C = Theme.Colors
local gui = Theme.Screen("Staff", Players.LocalPlayer:WaitForChild("PlayerGui"))

local ROLES = {}
for role in pairs(StaffCatalog) do table.insert(ROLES, role) end
table.sort(ROLES, function(a, b) return StaffCatalog[a].order < StaffCatalog[b].order end)

local toggle = Theme.Button(gui, "Staff", "Primary", UDim2.new(0, 120, 0, 40))
toggle.AnchorPoint = Vector2.new(0, 1)
toggle.Position = UDim2.new(0.5, 6, 1, -Theme.Margin)
toggle.TextSize = 16

local panel = Theme.Card(gui, UDim.new(0, 560), 170)
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -64)
panel.Visible = false

local header = Theme.Group(panel, 20)
local title = Theme.Label(header, "Staff", "Title", { Size = UDim2.new(0.5, 0, 1, 0) })
local seatsLabel = Theme.Label(header, "", "Caption", {
	Size = UDim2.new(0.5, 0, 1, 0),
	Position = UDim2.new(0.5, 0, 0, 0),
	TextXAlignment = Enum.TextXAlignment.Right,
})
title.TextSize = 16

local row = Instance.new("Frame")
row.Position = UDim2.new(0, 0, 0, 28)
row.Size = UDim2.new(1, 0, 1, -28)
row.BackgroundTransparency = 1
row.Parent = panel
Theme.Row(row, 8)

local cards = {}
for i, role in ipairs(ROLES) do
	local def = StaffCatalog[role]
	local card = Instance.new("Frame")
	card.LayoutOrder = i
	card.Size = UDim2.new(0.25, -6, 1, 0)
	card.BackgroundColor3 = C.Inset
	card.Parent = row
	Theme.Corner(card, 10)
	Theme.Pad(card, 8)
	Theme.Stack(card, 2)
	Theme.Label(card, def.name, "Title", { LayoutOrder = 1, TextSize = 14 })
	local count = Theme.Label(card, "", "Caption", { LayoutOrder = 2 })
	Theme.Label(card, def.description, "Caption", {
		LayoutOrder = 3,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 30),
		TextSize = 11,
	})
	local buttons = Theme.Group(card, 26)
	buttons.LayoutOrder = 4
	local hire = Theme.Button(buttons, "", "Primary", UDim2.new(0.68, -2, 1, 0))
	hire.TextSize = 12
	local fire = Theme.Button(buttons, "Fire", "Secondary", UDim2.new(0.32, -2, 1, 0))
	fire.Position = UDim2.new(0.68, 2, 0, 0)
	fire.TextSize = 12
	hire.Activated:Connect(function()
		Remotes.HireStaff:FireServer(role)
	end)
	fire.Activated:Connect(function()
		Remotes.FireStaff:FireServer(role)
	end)
	cards[role] = { count = count, hire = hire, fire = fire }
end

local function render(data)
	local seats = Economy.Layout(data).staffSeats
	local staffCount = Economy.StaffCount(data)
	local wagesPerSecond = Economy.WagesPerTick(data) / Constants.SELL_TICK_SECONDS
	seatsLabel.Text = ("Desks %d/%d  ·  wages %s"):format(staffCount, seats, Format.Rate(wagesPerSecond))

	for role, ui in pairs(cards) do
		local def = StaffCatalog[role]
		local have = data.staff[role] or 0
		ui.count.Text = ("%d/%d  ·  %s wage each"):format(have, def.max, Format.Rate(def.wagePerTick / Constants.SELL_TICK_SECONDS))
		local reason
		if data.facilityTier < def.unlockTier then
			reason = "Needs " .. Constants.TIER_NAMES[def.unlockTier]
		elseif have >= def.max then
			reason = "Max hired"
		elseif staffCount >= seats then
			reason = "Needs a Desk"
		end
		ui.hire.Text = reason or ("Hire " .. Format.Money(def.hireCost))
		Theme.SetVariant(ui.hire, if not reason and Economy.CanInvest(data, def.hireCost) then "Primary" else "Disabled")
		ui.fire.Visible = have > 0
	end
end

local function setOpen(open)
	panel.Visible = open
	toggle.Text = if open then "Close" else "Staff"
	if open then
		Panels.Opened("Staff")
		if ClientState.data then render(ClientState.data) end
	end
end
toggle.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
Panels.OnOtherOpened("Staff", function()
	setOpen(false)
end)

ClientState.Changed.Event:Connect(function(data)
	if panel.Visible then render(data) end
end)

Remotes.ActionResult.OnClientEvent:Connect(function(action, ok)
	if not ok then return end
	if action == "HireStaff" then
		require(script.Parent.Toast).Show("Hired!")
	elseif action == "FireStaff" then
		require(script.Parent.Toast).Show("Staff member let go")
	end
end)
