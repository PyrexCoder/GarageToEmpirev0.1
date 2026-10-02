-- Customer feedback (client only):
--   * OrderPlaced (order accepted) → "Order packed · Maya · Phone Case ×2 · +$36" cards, shown one at a
--     time under the top toast; queue capped at MAX_QUEUE (oldest dropped)
--   * (disabled, CUSTOMERS_ENABLED) a customer that walks from the road to the facility's
--     EntryPoint Attachment (ReplicatedStorage/Customers models, else a blocky placeholder)
--   * EventFired → announcement toast for random events
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Economy = require(ReplicatedStorage.Shared.Economy)
local ClientState = require(script.Parent.ClientState)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

-- Walk-in customers are off: sales are online, so the Dock parcel pile
-- (ShippingController) is the visual instead. Kept for the Tier 4 Flagship Store idea.
local CUSTOMERS_ENABLED = false

local MAX_QUEUE = 5
local SHOW_SECONDS = 1.6
local MAX_WALKERS = 4
local NAMES = {
	"Maya", "Liam", "Zoe", "Noah", "Ava", "Ethan", "Mia", "Lucas", "Aria", "Leo",
	"Ivy", "Owen", "Nora", "Kai", "Ruby", "Eli", "Luna", "Milo", "Isla", "Theo",
	"Jade", "Finn", "Cleo", "Jude", "Sage", "Remy", "Nia", "Omar", "Tess", "Axel",
}

local player = Players.LocalPlayer
local rng = Random.new()

-- Order card ------------------------------------------------------------------------
local gui = Theme.Screen("Orders", player:WaitForChild("PlayerGui"), 5)
local card = Theme.Card(gui, UDim.new(0, 0), 34)
card.AutomaticSize = Enum.AutomaticSize.X
card.AnchorPoint = Vector2.new(0.5, 0)
card.Position = UDim2.new(0.5, 0, 0, 64)
card.Visible = false
local cardPadding = card:FindFirstChildOfClass("UIPadding") :: UIPadding
cardPadding.PaddingTop, cardPadding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
local text = Theme.Label(card, "", "Body", {
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.new(0, 0, 1, 0),
	RichText = true,
})

local queue = {}
local showing = false

local function showNext()
	if #queue == 0 then
		showing = false
		card.Visible = false
		return
	end
	showing = true
	local order = table.remove(queue, 1)
	text.Text = order
	card.Visible = true
	task.delay(SHOW_SECONDS, showNext)
end

local function enqueue(message)
	table.insert(queue, message)
	while #queue > MAX_QUEUE do
		table.remove(queue, 1) -- drop the oldest
	end
	if not showing then showNext() end
end

-- Walking customer ----------------------------------------------------------------------
local walkers = 0

local function entryPoint()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			local a = plot:FindFirstChild("EntryPoint", true)
			if a and a:IsA("Attachment") then return a end
		end
	end
	return nil
end

-- Customer model: a random child of ReplicatedStorage/Customers if you add some
-- (any Model; pivot/feet at the bottom), otherwise a simple blocky person.
local function customerModel()
	local folder = ReplicatedStorage:FindFirstChild("Customers")
	local options = folder and folder:GetChildren() or {}
	if #options > 0 then
		local model = options[rng:NextInteger(1, #options)]:Clone()
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery = true, false, false
			elseif d:IsA("Script") or d:IsA("LocalScript") then
				d:Destroy()
			end
		end
		return model
	end

	local model = Instance.new("Model")
	local shirt = Color3.fromHSV(rng:NextNumber(), 0.45, 0.9)
	local pants = Color3.fromHSV(rng:NextNumber(), 0.3, 0.45)
	local skin = Color3.fromRGB(255, 219, 172):Lerp(Color3.fromRGB(141, 85, 36), rng:NextNumber())
	local function piece(size, position, color)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = CFrame.new(position)
		p.Anchored, p.CanCollide, p.CanQuery = true, false, false
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	-- Built standing on y = 0, facing -Z
	piece(Vector3.new(0.9, 2, 1), Vector3.new(-0.5, 1, 0), pants) -- legs
	piece(Vector3.new(0.9, 2, 1), Vector3.new(0.5, 1, 0), pants)
	local torso = piece(Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), shirt)
	piece(Vector3.new(0.9, 2, 1), Vector3.new(-1.5, 3, 0), shirt) -- arms
	piece(Vector3.new(0.9, 2, 1), Vector3.new(1.5, 3, 0), shirt)
	piece(Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.6, 0), skin) -- head
	torso.PivotOffset = torso.CFrame:Inverse() -- pivot at the feet (WorldPivot is ignored with a PrimaryPart)
	model.PrimaryPart = torso
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local customersFolder = Instance.new("Folder")
customersFolder.Name = "Customers"
if CUSTOMERS_ENABLED then customersFolder.Parent = workspace end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.FilterDescendantsInstances = { customersFolder }

-- Height of whatever is under `position` (so customers walk on the ground, not float)
local function groundAt(position)
	local hit = workspace:Raycast(position + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), groundParams)
	return if hit then hit.Position.Y else position.Y
end

local function spawnCustomer()
	if not CUSTOMERS_ENABLED then return end
	local target = entryPoint()
	if not target or walkers >= MAX_WALKERS then return end
	walkers += 1

	local model = customerModel()
	model.Name = "Customer"
	-- Pivot → feet offset, so any model stands on the ground
	local boxCf, boxSize = model:GetBoundingBox()
	local feetOffset = model:GetPivot().Position.Y - (boxCf.Position.Y - boxSize.Y / 2)
	model.Parent = customersFolder

	-- The EntryPoint looks into the building, so "behind" it (+Z) is outside:
	-- start 30 studs out on the road side and walk in
	local goal = target.WorldCFrame.Position
	local start = (target.WorldCFrame * CFrame.new(rng:NextNumber(-6, 6), 0, 30)).Position
	local flatGoal = Vector3.new(goal.X, 0, goal.Z)

	local function place(alpha)
		local p = start:Lerp(goal, alpha)
		local feet = Vector3.new(p.X, groundAt(p) + feetOffset, p.Z)
		local facing = Vector3.new(flatGoal.X, feet.Y, flatGoal.Z)
		if (facing - feet).Magnitude > 0.1 then
			model:PivotTo(CFrame.lookAt(feet, facing))
		end
	end
	local progress = Instance.new("NumberValue")
	progress.Changed:Connect(place)
	place(0)
	local walk = TweenService:Create(progress, TweenInfo.new(4, Enum.EasingStyle.Linear), { Value = 1 })
	walk.Completed:Connect(function()
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				TweenService:Create(d, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			end
		end
		task.delay(0.7, function()
			progress:Destroy()
			model:Destroy()
			walkers -= 1
		end)
	end)
	walk:Play()
end

Remotes:WaitForChild("OrderPlaced").OnClientEvent:Connect(function(skuId, units, revenue, stars, customer)
	local name = customer or NAMES[rng:NextInteger(1, #NAMES)]
	local product = Economy.ProductName(ClientState.data, skuId)
	enqueue(("<b>Order packed</b> · %s · %s ×%d%s · <font color=\"#16a34a\">+%s</font>"):format(
		name,
		product,
		units,
		if stars then (" · %d/5"):format(stars) else "",
		Format.Money(revenue)
	))
	spawnCustomer()
end)

-- Random events ----------------------------------------------------------------------------
Remotes:WaitForChild("EventFired").OnClientEvent:Connect(function(eventId, payload)
	if eventId == "BulkOrder" then
		Toast.Show(("Bulk order! A big order for %s is in your Storefront"):format(Economy.ProductName(ClientState.data, payload.skuId)))
	elseif eventId == "Viral" then
		Toast.Show(("You went viral! +1 free ad level for %ds"):format(payload.seconds or 30))
	elseif eventId == "SupplierDelay" then
		Toast.Show("Supplier delay: your next restock takes twice as long")
	elseif eventId == "CreditsEarned" then
		Toast.Show(("+%d Credits · %s"):format(payload.amount or 0, payload.reason or ""))
	elseif eventId == "DailyCredits" then
		Toast.Show(("Daily reward: +%d Credits (day %d streak)"):format(payload.amount or 0, payload.streak or 1))
	elseif eventId == "RushMissed" then
		Toast.Show("A Rush order missed the van: −2% followers")

	end
end)
