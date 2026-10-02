-- Founder Perks (after every Sell the Brand): the rolodex deals PERK_CHOICES cards, each a
-- perk at a rolled rarity (Basic → Legendary); the player keeps one. Perks stack forever:
-- data.perks[id] is the running total of the values picked (0.08 = 8%, 2 = 2 seconds, …).
-- Rarer cards give more of the same perk. Effects are read with Perks.Total(data, id).
local Perks = {}

-- Rarity odds (weights) and looks. Index = rarity level.
Perks.RARITIES = {
	{ id = "Basic", weight = 62, color = Color3.fromRGB(148, 163, 184) },
	{ id = "Rare", weight = 26, color = Color3.fromRGB(37, 99, 235) },
	{ id = "Epic", weight = 9, color = Color3.fromRGB(147, 51, 234) },
	{ id = "Legendary", weight = 3, color = Color3.fromRGB(234, 179, 8) },
}

-- value by rarity { Basic, Rare, Epic, Legendary } (nil = not dealt at that rarity).
-- kind: "pct" shows as %, "sec" seconds, "count", "money", "credits", "points" (5★ odds)
-- cap: the total never goes past this (discounts stay sane)
Perks.LIST = {
	{ id = "sales", name = "Brand Buzz", text = "+%s customer demand", kind = "pct", values = { 0.03, 0.06, 0.10, 0.16 } },
	{ id = "restock", name = "Supplier Friend", text = "−%s restock cost", kind = "pct", values = { 0.04, 0.08, 0.12, 0.20 }, cap = 0.7 },
	{ id = "van", name = "Fast Couriers", text = "−%s van cycle", kind = "sec", values = { 1, 2, 3, 5 } },
	{ id = "creator", name = "Creator Network", text = "+%s creator deal success", kind = "pct", values = { 0.04, 0.08, 0.12, 0.20 } },
	{ id = "stars", name = "Loyal Customers", text = "+%s points of 5★ customer odds", kind = "points", values = { 2, 4, 7, 12 } },
	{ id = "followers", name = "Loyal Fans", text = "+%s followers kept on Sell the Brand", kind = "pct", values = { 0.04, 0.08, 0.12, 0.20 } },
	{ id = "shelf", name = "Head Start", text = "Starter kit: +%s free Shelf (each run)", kind = "count", values = { nil, 1, 2, 3 } },
	{ id = "cash", name = "Angel Investor", text = "+%s starting cash every run", kind = "money", values = { 500, 1500, 4000, 12000 } },
	{ id = "ads", name = "Ad Wizard", text = "−%s ad cost", kind = "pct", values = { 0.05, 0.10, 0.15, 0.25 }, cap = 0.6 },
	{ id = "wages", name = "Great Culture", text = "−%s staff wages", kind = "pct", values = { 0.05, 0.10, 0.15, 0.25 }, cap = 0.6 },
	{ id = "build", name = "Contractor", text = "−%s station and decor prices", kind = "pct", values = { 0.05, 0.10, 0.15, 0.25 }, cap = 0.6 },
	{ id = "reach", name = "Viral Founder", text = "+%s ad reach", kind = "pct", values = { 0.05, 0.10, 0.18, 0.30 } },
	{ id = "credits", name = "Side Hustle", text = "+%s Credits now", kind = "credits", values = { 5, 12, 30, 75 } },
}

local byId = {}
for _, perk in ipairs(Perks.LIST) do byId[perk.id] = perk end

function Perks.Def(id)
	return byId[id]
end

-- Running total of a perk's values (capped where the perk has a cap)
function Perks.Total(data, id)
	local total = (data.perks and data.perks[id]) or 0
	local def = byId[id]
	if def and def.cap then total = math.min(total, def.cap) end
	return total
end

-- "8%", "2s", "+1", "$1.5K"… for a perk value
function Perks.Format(id, value)
	local def = byId[id]
	local kind = def and def.kind or "count"
	if kind == "pct" then
		local pct = value * 100
		return (if pct == math.floor(pct) then "%d%%" else "%.1f%%"):format(pct)
	elseif kind == "sec" then
		return ("%gs"):format(value)
	elseif kind == "points" then
		return ("%g"):format(value)
	elseif kind == "money" then
		if value >= 1000 then
			return ("$%gK"):format(math.floor(value / 100) / 10)
		end
		return ("$%d"):format(value)
	end
	return tostring(value)
end

-- One line for a card: "+6% customer demand"
function Perks.Describe(id, value)
	local def = byId[id]
	if not def then return id end
	return def.text:format(Perks.Format(id, value))
end

-- A choice is { id = perkId, rarity = 1..4 }; its value
function Perks.Value(choice)
	local def = byId[choice.id]
	return def and def.values[choice.rarity] or 0
end

-- Deals `count` cards with different perks; `rng` is a Random. Each card rolls its rarity
-- first, then a perk that exists at that rarity.
function Perks.Deal(count, rng)
	local total = 0
	for _, r in ipairs(Perks.RARITIES) do total += r.weight end
	local used, hand = {}, {}
	for _ = 1, count do
		local roll, rarity = rng:NextNumber() * total, 1
		for level, r in ipairs(Perks.RARITIES) do
			roll -= r.weight
			if roll <= 0 then
				rarity = level
				break
			end
		end
		local pool = {}
		for _, perk in ipairs(Perks.LIST) do
			if not used[perk.id] and perk.values[rarity] ~= nil then table.insert(pool, perk.id) end
		end
		if #pool > 0 then
			local id = pool[rng:NextInteger(1, #pool)]
			used[id] = true
			table.insert(hand, { id = id, rarity = rarity })
		end
	end
	return hand
end

-- Old saves counted stacks of six fixed perks; turns those into totals (data.perkVersion 2)
local OLD_EFFECT = { creator = 0.1, van = 3, stars = 5, restock = 0.1, followers = 0.1, shelf = 1 }
function Perks.Migrate(data)
	if (data.perkVersion or 0) >= 2 then return end
	local totals = {}
	for id, stacks in pairs(data.perks or {}) do
		if type(stacks) == "number" and OLD_EFFECT[id] then totals[id] = stacks * OLD_EFFECT[id] end
	end
	data.perks = totals
	-- Choices waiting from before: the same perks as Rare cards
	local choices = {}
	for _, c in ipairs(data.perkChoices or {}) do
		if type(c) == "string" and byId[c] then
			table.insert(choices, { id = c, rarity = if byId[c].values[2] then 2 else 1 })
		elseif type(c) == "table" then
			table.insert(choices, c)
		end
	end
	data.perkChoices = choices
	data.perkVersion = 2
end

return Perks
