-- Short pop-up message at the top of the screen. Also shows the server's
-- ActionResult errors so failed button presses aren't silent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ERROR_TEXT = {
	insufficient_funds = "Not enough cash",
	restock_reserve = "You need to keep enough cash for a restock",
	tier_locked = "Move to a bigger facility to unlock this",
	no_slots = "That Shelf already holds a product",
	invalid_item = "That item doesn't exist",
	invalid_cell = "You can't build there",
	out_of_bounds = "That doesn't fit inside your facility",
	tile_not_bought = "Buy the floor tiles there first",
	cell_occupied = "Something is already there",
	decor_locked = "Unlock this decor in Ops Computer > Store",
	max_owned = "You already have the maximum of that",
	no_staff = "Nobody to fire in that role",
	invalid_role = "Unknown staff role",
	already_bought = "That tile is already bought",
	max_level = "Already fully upgraded",
	cannot_sell_concrete = "Concrete can't be sold — only epoxy and polished upgrades",
	revenue_too_low = "Not enough revenue this run to move yet",
	rating_too_low = "Raise your Facility Rating to 80% first",
	max_tier = "You're already at the top facility",
	invalid_paint = "Invalid paint colour",
	invalid_name = "Brand names must be 1–20 characters",
	too_fast = "Please wait a few seconds before renaming again",
	filter_failed = "That name couldn't be checked. Try a different one",
	already_owned = "You already sell this product",
	not_owned = "You don't sell this product yet",
	invalid_level = "Invalid ad level",
	threshold_not_met = "Not enough lifetime revenue to sell the brand yet",
	last_product = "You can't discontinue your last product",
	delivery_pending = "Wait for your delivery to arrive before discontinuing",
	deal_pending = "A store is carrying this product — wait for the contract to end",
	offer_gone = "That offer has expired",
	not_enough_stock = "Not enough stock for that",
	deal_exists = "A store already carries that product",
	not_enough_credits = "Not enough Credits",
	desk_occupied = "Someone works at that Desk — let them go first",
	invalid_perk = "That perk isn't on offer",
	no_layout = "No saved layout for this facility",
	invalid_quality = "Pick Budget, Standard or Premium",
	nothing_on_the_way = "Nothing on the way for that product",
	invalid_style = "Unknown sign style",
	invalid_loan = "Unknown loan",
	loan_locked = "Unlock that loan with Credits first",
	loan_open = "Pay off your loan first",
	no_loan = "You don't have a loan",
	no_room = "Your Shelves are full — add or upgrade a Shelf",
	no_shelf = "This product needs a Shelf first",
	invalid_units = "Invalid restock amount",
	order_gone = "That order is gone",
	cant_sell = "The Ops Computer can't be sold",
	shelf_not_empty = "Sell that Shelf's stock first",
	invalid_sku = "Unknown product",
	tutorial_off = "The tutorial isn't running",
	not_colorable = "That item can't be recoloured",
}

local gui = Instance.new("ScreenGui")
gui.Name = "Toast"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 16)
label.Size = UDim2.new(0, 0, 0, 40)
label.AutomaticSize = Enum.AutomaticSize.X
label.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.GothamMedium
label.TextSize = 16
label.Visible = false
label.Parent = gui
Instance.new("UICorner", label).CornerRadius = UDim.new(0, 10)
local padding = Instance.new("UIPadding")
padding.PaddingLeft = UDim.new(0, 16)
padding.PaddingRight = UDim.new(0, 16)
padding.Parent = label

local Toast = {}
local token = 0

function Toast.Show(message)
	token += 1
	local mine = token
	label.Text = message
	label.Visible = true
	task.delay(2.5, function()
		if token == mine then label.Visible = false end
	end)
end

Remotes:WaitForChild("ActionResult").OnClientEvent:Connect(function(_action, ok, err)
	if not ok and err ~= "no_data" then
		Toast.Show(ERROR_TEXT[err] or tostring(err))
	end
end)

return Toast
