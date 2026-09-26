-- Physical stock (client only): fills your own Shelves with boxes for the stock they hold.
--   * Units per shelf come from Economy.ShelfShares (stock, filled in uid order)
--   * Each box is ReplicatedStorage/ProductModels/<skuId> (scaled to fit) or a coloured
--     block; box size follows the product's unitSize, count follows how full the shelf is
--   * A label above each shelf with your product name: "Glow Case · 12/20 · Wire"
-- Redrawn when a snapshot arrives or the server rebuilds the facility's Items.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local ClientState = require(script.Parent.ClientState)
local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer
local MAX_BOXES = 120 -- per shelf
local PRODUCT_COLORS = {
	basic_tshirt = Color3.fromRGB(59, 130, 246),
	phone_case = Color3.fromRGB(236, 72, 153),
	candle = Color3.fromRGB(245, 158, 11),
	hoodie = Color3.fromRGB(100, 116, 139),
	sneakers = Color3.fromRGB(239, 68, 68),
	fragrance = Color3.fromRGB(168, 85, 247),
	smartwatch = Color3.fromRGB(20, 184, 166),
	stickers = Color3.fromRGB(250, 204, 21),
	snapback = Color3.fromRGB(30, 64, 175),
	water_bottle = Color3.fromRGB(56, 189, 248),
	tote_bag = Color3.fromRGB(214, 211, 209),
	headphones = Color3.fromRGB(31, 41, 55),
	jacket = Color3.fromRGB(120, 53, 15),
	gaming_chair = Color3.fromRGB(220, 38, 38),
	luxury_watch = Color3.fromRGB(202, 138, 4),
}

local folder = Instance.new("Folder")
folder.Name = "ShelfStock"
folder.Parent = workspace

local drawn = {} -- uid -> { key, model }

local function myItems()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then return nil end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot:FindFirstChild("Items", true)
		end
	end
	return nil
end

local function boxSize(sku)
	return math.clamp(0.95 * sku.unitSize ^ (1 / 3), 0.5, 1.4)
end

local function makeBox(skuId, size, cframe, parent)
	local template = ReplicatedStorage:FindFirstChild("ProductModels")
	template = template and template:FindFirstChild(skuId)
	if template and template:IsA("Model") then
		local m = template:Clone()
		local _, extents = m:GetBoundingBox()
		local biggest = math.max(extents.X, extents.Y, extents.Z)
		if biggest > 0 then m:ScaleTo(m:GetScale() * size / biggest) end
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		m:PivotTo(cframe)
		m.Parent = parent
		return
	elseif template and template:IsA("BasePart") then
		local p = template:Clone()
		p.Anchored, p.CanCollide, p.CanQuery = true, false, false
		p.Size = Vector3.new(size, size, size)
		p.CFrame = cframe
		p.Parent = parent
		return
	end
	local box = Instance.new("Part")
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CastShadow = false
	box.Material = Enum.Material.SmoothPlastic
	box.Color = PRODUCT_COLORS[skuId] or Color3.fromRGB(180, 140, 100)
	box.Size = Vector3.new(size, size * 0.8, size)
	box.CFrame = cframe
	box.Parent = parent
end

-- Surfaces to stack boxes on: the shelf's Board1–3, or the top of its bounding box
local function surfaces(model)
	local list = {}
	for i = 1, 3 do
		local board = model:FindFirstChild("Board" .. i)
		if board and board:IsA("BasePart") then
			table.insert(list, { cframe = board.CFrame * CFrame.new(0, board.Size.Y / 2, 0), x = board.Size.X, z = board.Size.Z })
		end
	end
	if #list == 0 then
		local cf, size = model:GetBoundingBox()
		table.insert(list, { cframe = cf * CFrame.new(0, size.Y / 2, 0), x = size.X, z = size.Z })
	end
	return list
end

local function drawShelf(model, entry, units, fits)
	local out = Instance.new("Model")
	out.Name = "Stock_" .. entry.uid
	local sku = ProductCatalog[entry.assignedSku]

	if sku and units > 0 then
		local s = boxSize(sku)
		local gap = s + 0.12
		local slots = {}
		for _, surface in ipairs(surfaces(model)) do
			local nx, nz = math.max(1, math.floor(surface.x / gap)), math.max(1, math.floor(surface.z / gap))
			for ix = 0, nx - 1 do
				for iz = 0, nz - 1 do
					local ox = (ix - (nx - 1) / 2) * gap
					local oz = (iz - (nz - 1) / 2) * gap
					table.insert(slots, surface.cframe * CFrame.new(ox, s * 0.4, oz))
				end
			end
		end
		local total = math.min(#slots, MAX_BOXES)
		local count = math.clamp(math.ceil(units / math.max(fits, 1) * total), 1, total)
		for i = 1, count do
			makeBox(entry.assignedSku, s, slots[i], out)
		end
	end

	-- Label
	local cf, size = model:GetBoundingBox()
	local anchor = Instance.new("Part")
	anchor.Name = "LabelAnchor"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery = true, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = cf * CFrame.new(0, size.Y / 2 + 1.2, 0)
	anchor.Parent = out
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.new(0, 200, 0, 24)
	board.MaxDistance = 45
	board.AlwaysOnTop = false
	board.Adornee = anchor
	board.Parent = anchor
	local level = Constants.SHELF_LEVEL_NAMES[entry.level or 1] or "Wire"
	local data = ClientState.data
	local text = if sku and data
		then ("%s · %d/%d · %s"):format(Economy.ProductName(data, entry.assignedSku), units, fits, level)
		else ("Empty Shelf · %s"):format(level)
	local label = Theme.Label(board, text, "Label", {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		TextSize = 13,
	})
	Theme.Corner(label, 6)

	out.Parent = folder
	return out
end

local function render()
	local data = ClientState.data
	local items = myItems()
	if not data or not items then return end

	local models = {}
	for _, m in ipairs(items:GetChildren()) do
		local uid = m:GetAttribute("ItemUid")
		if uid then models[uid] = m end
	end

	local shares = {}
	local seen = {}
	for _, entry in ipairs(data.placed) do
		if entry.itemId == "Shelf" then
			local skuId = entry.assignedSku or ""
			if skuId ~= "" and not shares[skuId] then shares[skuId] = Economy.ShelfShares(data, skuId) end
			local units = if skuId ~= "" then shares[skuId][entry.uid] or 0 else 0
			local sku = ProductCatalog[skuId]
			local fits = if sku then math.floor(Economy.ShelfCapacity(entry) / sku.unitSize + 1e-6) else 0
			local model = models[entry.uid]
			if model then
				seen[entry.uid] = true
				local key = table.concat({ skuId, units, fits, entry.level or 1, Economy.ProductName(data, skuId) }, "|")
				local old = drawn[entry.uid]
				if not old or old.key ~= key or old.model ~= model or not old.out.Parent then
					if old then old.out:Destroy() end
					drawn[entry.uid] = { key = key, model = model, out = drawShelf(model, entry, units, fits) }
				end
			end
		end
	end
	for uid, old in pairs(drawn) do
		if not seen[uid] then
			old.out:Destroy()
			drawn[uid] = nil
		end
	end
end

ClientState.Changed.Event:Connect(render)

-- The server redraws Items after placing/moving; redraw once it settles
local pending = false
local function soon()
	if pending then return end
	pending = true
	task.delay(0.3, function()
		pending = false
		render()
	end)
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Model") and d:GetAttribute("ItemUid") then soon() end
end)

render()
