-- Customer feedback (client only):
--   * OrderPlaced → "New order · Maya · Phone Case ×2 · +$36" cards, shown one at a
--     time under the top toast; queue capped at MAX_QUEUE (oldest dropped)
--   * a simple customer that walks up to your facility's EntryPoint Attachment and fades out
--   * EventFired → announcement toast for random events
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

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

local function spawnCustomer()
	local target = entryPoint()
	if not target or walkers >= MAX_WALKERS then return end
	walkers += 1

	local model = Instance.new("Model")
	model.Name = "Customer"
	local color = Color3.fromHSV(rng:NextNumber(), 0.45, 0.9)
	local function piece(name, size, offset, partColor)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Color = partColor
		p.Material = Enum.Material.SmoothPlastic
		p:SetAttribute("Offset", offset)
		p.Parent = model
		return p
	end
	local body = piece("Body", Vector3.new(1.6, 2.4, 1), Vector3.new(0, 2.2, 0), color)
	local head = piece("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4, 0), Color3.fromRGB(255, 219, 172))
	model.PrimaryPart = body
	model.Parent = workspace

	-- Start 30 studs out in front of the entrance, walk in, fade out
	local goal = target.WorldCFrame
	local start = goal * CFrame.new(rng:NextNumber(-6, 6), 0, -30)
	local function place(cf)
		for _, p in ipairs({ body, head }) do
			p.CFrame = CFrame.lookAt(cf.Position, goal.Position * Vector3.new(1, 0, 1) + Vector3.new(0, cf.Position.Y, 0)) * CFrame.new(p:GetAttribute("Offset"))
		end
	end
	local value = Instance.new("CFrameValue")
	value.Value = start
	value.Changed:Connect(place)
	place(start)
	local walk = TweenService:Create(value, TweenInfo.new(4, Enum.EasingStyle.Linear), { Value = goal })
	walk.Completed:Connect(function()
		for _, p in ipairs({ body, head }) do
			TweenService:Create(p, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
		task.delay(0.7, function()
			value:Destroy()
			model:Destroy()
			walkers -= 1
		end)
	end)
	walk:Play()
end

Remotes:WaitForChild("OrderPlaced").OnClientEvent:Connect(function(skuId, units, revenue)
	local sku = ProductCatalog[skuId]
	local name = NAMES[rng:NextInteger(1, #NAMES)]
	enqueue(("<b>New order</b> · %s · %s ×%d · <font color=\"#16a34a\">+%s</font>"):format(
		name,
		sku and sku.name or skuId,
		units,
		Format.Money(revenue)
	))
	spawnCustomer()
end)

-- Random events ----------------------------------------------------------------------------
Remotes:WaitForChild("EventFired").OnClientEvent:Connect(function(eventId, payload)
	if eventId == "BulkOrder" then
		local sku = ProductCatalog[payload.skuId]
		Toast.Show(("Bulk order! %s sells 10x on the next tick"):format(sku and sku.name or "A product"))
	elseif eventId == "Viral" then
		Toast.Show(("You went viral! +1 free ad level for %ds"):format(payload.seconds or 30))
	elseif eventId == "SupplierDelay" then
		Toast.Show("Supplier delay: your next restock takes twice as long")
	end
end)
