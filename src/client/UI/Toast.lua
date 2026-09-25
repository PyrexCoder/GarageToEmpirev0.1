-- Short pop-up message at the top of the screen. Also shows the server's
-- ActionResult errors so failed button presses aren't silent.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ERROR_TEXT = {
	insufficient_funds = "Not enough cash",
	tier_locked = "Upgrade your facility to unlock this product",
	no_slots = "No free product slots at this facility tier",
	already_owned = "You already sell this product",
	not_owned = "You don't sell this product yet",
	invalid_level = "Invalid ad level",
	threshold_not_met = "Not enough lifetime revenue to sell the brand yet",
	last_product = "You can't discontinue your last product",
	delivery_pending = "Wait for your delivery to arrive before discontinuing",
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
