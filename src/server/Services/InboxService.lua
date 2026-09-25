-- Phone inbox: creator offers (all tiers) and wholesale deals (Warehouse+).
--   * Locked until ads have reached CREATOR_REACH.Small people (data.adReach); bigger
--     creators need more reach (and the tier). First message 20s after unlocking.
--   * Creator deals that name a product take 1–3 samples (or the FreeStock ask) from stock.
--   * New message every INBOX_INTERVAL_MIN–MAX s (−15% per Server Rack), max
--     INBOX_MAX_PENDING (+1 per Server Rack); unanswered messages expire after 45s
--     and are not saved.
--   * Accepted deals live in data.deals and resolve later (also after rejoining).
--   * InboxUpdated(feed) sends the player's feed: pending offers + recent notes.
--     isScam never leaves the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local CreatorPool = require(ReplicatedStorage.Shared.CreatorPool)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local DataService = require(script.Parent.DataService)
local PayoutService = require(script.Parent.PayoutService)

local MAX_NOTES = 15

local InboxService = {}
local rng = Random.new()
local state = {} -- [player] = { offers = { [id] = offer }, notes = { note }, nextAt, seq }

local function range(pair)
	return rng:NextNumber(pair[1], pair[2])
end

local function getState(player)
	local s = state[player]
	if not s then
		s = { offers = {}, notes = {}, nextAt = os.time() + Constants.INBOX_FIRST_MESSAGE_SECONDS, seq = 0 }
		state[player] = s
	end
	return s
end

local function nextId(s)
	s.seq += 1
	return s.seq
end

-- Client view of the feed (no server-only fields)
local function send(player)
	local s = getState(player)
	local feed = {}
	for _, offer in pairs(s.offers) do
		table.insert(feed, {
			id = offer.id, kind = "offer", offerType = offer.offerType, sender = offer.sender,
			senderFollowers = offer.senderFollowers, text = offer.text, askText = offer.askText,
			expiresAt = offer.expiresAt, at = offer.at,
		})
	end
	for _, note in ipairs(s.notes) do
		table.insert(feed, { id = note.id, kind = "note", text = note.text, good = note.good, at = note.at })
	end
	table.sort(feed, function(a, b) return a.at > b.at end) -- newest first
	ReplicatedStorage.Remotes.InboxUpdated:FireClient(player, feed)
end

local function note(player, text, good)
	local s = getState(player)
	table.insert(s.notes, { id = nextId(s), text = text, good = good, at = os.time() })
	while #s.notes > MAX_NOTES do
		table.remove(s.notes, 1)
	end
end

local function addFollowers(data, amount)
	data.followers = math.max(1, data.followers + amount)
end

local function ownedSkus(data)
	local list = {}
	for skuId in pairs(data.inventory) do
		table.insert(list, skuId)
	end
	return list
end

local function sizeFor(data)
	local options = { "Small" }
	for _, size in ipairs({ "Mid", "Big" }) do
		if data.facilityTier >= CreatorPool.Sizes[size].tier and data.adReach >= Constants.CREATOR_REACH[size] then
			table.insert(options, size)
		end
	end
	return options[rng:NextInteger(1, #options)]
end

-- Generation --------------------------------------------------------------------

local function makeCreatorOffer(data)
	local size = sizeFor(data)
	local isScam = rng:NextNumber() < Constants.CREATOR_SCAM_RATE[size]
	local tells = {}
	if isScam then
		local pool = table.clone(CreatorPool.Tells)
		for _ = 1, rng:NextInteger(1, 2) do
			tells[table.remove(pool, rng:NextInteger(1, #pool))] = true
		end
	end

	local skus = ownedSkus(data)
	local skuId = if tells.NoProduct or #skus == 0 then nil else skus[rng:NextInteger(1, #skus)]

	-- Scams that ask for cash upfront always ask for a fee; otherwise any ask type
	local askType
	if tells.CashUpfront then
		askType = "CashFee"
	else
		local types = { "None", "CashFee" }
		if skuId then table.insert(types, "FreeStock") end
		askType = types[rng:NextInteger(1, #types)]
	end

	local amount, askText = 0, "Nothing"
	if askType == "CashFee" then
		local fee = Constants.CREATOR_FEE[size]
		amount = math.floor(rng:NextNumber(fee[1], fee[2]))
		askText = "$" .. NumberFormat.Short(amount)
	elseif askType == "FreeStock" then
		local ask = Constants.CREATOR_STOCK_ASK[size]
		amount = rng:NextInteger(ask[1], ask[2])
		askText = ("%d× %s"):format(amount, ProductCatalog[skuId].name)
	end

	local handle = CreatorPool.Handle(rng)
	local text = CreatorPool.OfferText(rng, skuId and ProductCatalog[skuId].name, askType, askText, tells)
	-- Every deal that features a product needs something to post: samples come out of stock
	local samples = 0
	if skuId and askType ~= "FreeStock" then
		samples = rng:NextInteger(Constants.CREATOR_SAMPLE_UNITS[1], Constants.CREATOR_SAMPLE_UNITS[2])
		local sampleText = ("%d× %s (samples)"):format(samples, ProductCatalog[skuId].name)
		askText = if askType == "None" then sampleText else askText .. " + " .. sampleText
	end
	return {
		offerType = "CreatorOffer",
		sender = handle,
		senderFollowers = CreatorPool.Followers(rng, size, tells.RoundFollowers == true),
		size = size,
		skuId = skuId,
		isScam = isScam,
		askType = askType,
		askAmount = amount,
		askText = askText,
		samples = samples,
		text = text,
	}
end

local function makeWholesaleOffer(data)
	local candidates = {}
	for skuId in pairs(data.inventory) do
		local busy = false
		for _, deal in ipairs(data.deals.wholesale) do
			if deal.skuId == skuId then busy = true end
		end
		if not busy then table.insert(candidates, skuId) end
	end
	if #candidates == 0 then return nil end
	local skuId = candidates[rng:NextInteger(1, #candidates)]
	local sku = ProductCatalog[skuId]
	local units = math.max(5, math.floor(sku.restockUnits * range(Constants.WHOLESALE_UNITS)))
	local price = math.floor(sku.sellPrice * range(Constants.WHOLESALE_PRICE) * 100) / 100
	local window = rng:NextInteger(Constants.WHOLESALE_DEADLINE[1], Constants.WHOLESALE_DEADLINE[2])
	local buyer = CreatorPool.Buyer(rng)
	return {
		offerType = "WholesaleDeal",
		sender = buyer,
		skuId = skuId,
		units = units,
		pricePerUnit = price,
		window = window,
		askText = ("%d× %s in %s"):format(units, sku.name, ("%d:%02d"):format(window // 60, window % 60)),
		text = ("We'd like %d units of %s at $%s each (%s total). Can you deliver within %d minutes?"):format(
			units, sku.name, NumberFormat.Short(price, 2), "$" .. NumberFormat.Short(units * price), math.ceil(window / 60)
		),
	}
end

local function limits(data)
	local racks = Economy.Layout(data).serverRacks
	local maxPending = Constants.INBOX_MAX_PENDING + racks
	local intervalScale = math.max(0.2, 1 - racks * Constants.SERVER_RACK_INTERVAL_REDUCTION)
	return maxPending, intervalScale
end

local function generate(player, data, s)
	local offer
	if data.facilityTier >= Constants.WHOLESALE_TIER and rng:NextNumber() < 0.5 then
		offer = makeWholesaleOffer(data)
	end
	offer = offer or makeCreatorOffer(data)
	offer.id = nextId(s)
	offer.at = os.time()
	offer.expiresAt = os.time() + Constants.INBOX_EXPIRY_SECONDS
	s.offers[offer.id] = offer
end

-- Resolution ------------------------------------------------------------------------

local function resolveCreator(player, data, deal)
	local outcomes = Constants.CREATOR_OUTCOMES[deal.size]
	local roll = rng:NextNumber()
	local result = if deal.isScam then "dud"
		elseif roll < outcomes.good then "good"
		elseif roll < outcomes.good + outcomes.viral then "viral"
		else "dud"
	local productName = deal.skuId and ProductCatalog[deal.skuId] and ProductCatalog[deal.skuId].name or "brand"

	if result == "good" or result == "viral" then
		local gain = math.floor(deal.followers * range(Constants.CREATOR_GAIN[result]))
		addFollowers(data, gain)
		note(player, ("%s posted your %s — +%s followers%s"):format(
			deal.handle, productName, NumberFormat.Short(gain), if result == "viral" then " (it went viral!)" else ""
		), true)
	elseif deal.isScam or deal.size == "Big" then
		local loss = math.floor(data.followers * Constants.CREATOR_LOSS[deal.size])
		addFollowers(data, -loss)
		if deal.size == "Big" and deal.skuId then
			data.badRep[deal.skuId] = os.time() + Constants.BAD_REP_SECONDS
			note(player, ("%s trashed your %s — −%s followers, and it sells at half speed for 5 min"):format(
				deal.handle, productName, NumberFormat.Short(loss)
			), false)
		else
			note(player, ("%s called it a scam — −%s followers"):format(deal.handle, NumberFormat.Short(loss)), false)
		end
	else
		note(player, ("%s's post didn't take off — no new followers"):format(deal.handle), false)
	end
end

local function resolveWholesale(player, data, deal)
	local inv = data.inventory[deal.skuId]
	local reserved = inv and inv.reserved or 0
	local sku = ProductCatalog[deal.skuId]
	if inv and reserved >= deal.units then
		local payout = deal.units * deal.pricePerUnit * Economy.RevenueMultiplier(data)
		inv.reserved = reserved - deal.units
		inv.stock += inv.reserved -- any extra goes back on sale
		inv.reserved = 0
		data.stats.totalRevenue += payout
		data.stats.lifetimeRevenue += payout
		data.stats.sessionRevenue += payout
		local gain = math.floor(data.followers * Constants.WHOLESALE_SUCCESS_FOLLOWERS)
		addFollowers(data, gain)
		PayoutService.Award(player, payout, "wholesale")
		note(player, ("%s received %d %s — paid $%s, +%s followers"):format(
			deal.buyer, deal.units, sku.name, NumberFormat.Short(payout), NumberFormat.Short(gain)
		), true)
	else
		if inv then
			inv.stock += reserved
			inv.reserved = 0
		end
		local loss = math.floor(data.followers * Constants.WHOLESALE_FAIL_FOLLOWERS)
		addFollowers(data, -loss)
		note(player, ("Missed %s's deadline (%d/%d %s) — −%s followers"):format(
			deal.buyer, reserved, deal.units, sku and sku.name or "units", NumberFormat.Short(loss)
		), false)
	end
end

-- Public -----------------------------------------------------------------------------

-- Accept or ignore a pending offer
function InboxService.Respond(player, id, accepted)
	local data = DataService.Get(player)
	if not data then return false, "no_data" end
	local s = getState(player)
	local offer = s.offers[id]
	if not offer or offer.expiresAt < os.time() then return false, "offer_gone" end

	if not accepted then
		s.offers[id] = nil
		send(player)
		return true
	end

	if offer.offerType == "CreatorOffer" then
		-- Product sent to the creator: the FreeStock ask, or samples
		local units = if offer.askType == "FreeStock" then offer.askAmount else offer.samples
		local inv = offer.skuId and data.inventory[offer.skuId]
		if units > 0 and (not inv or inv.stock < units) then return false, "not_enough_stock" end
		if offer.askType == "CashFee" then
			local ok, err = Economy.CanInvest(data, offer.askAmount)
			if not ok then return false, err end
			data.cash -= offer.askAmount
		end
		if inv and units > 0 then inv.stock -= units end
		table.insert(data.deals.creator, {
			id = offer.id, handle = offer.sender, followers = offer.senderFollowers, size = offer.size,
			skuId = offer.skuId, isScam = offer.isScam,
			resolveAt = os.time() + rng:NextInteger(Constants.CREATOR_RESOLVE_MIN, Constants.CREATOR_RESOLVE_MAX),
		})
		note(player, ("Deal accepted — %s will post soon"):format(offer.sender), true)
	else
		local inv = data.inventory[offer.skuId]
		if not inv then return false, "not_owned" end
		for _, deal in ipairs(data.deals.wholesale) do
			if deal.skuId == offer.skuId then return false, "deal_exists" end
		end
		-- Reserve what's in stock now; deliveries keep filling it until the deadline
		local move = math.min(inv.stock, offer.units)
		inv.stock -= move
		inv.reserved = (inv.reserved or 0) + move
		table.insert(data.deals.wholesale, {
			id = offer.id, buyer = offer.sender, skuId = offer.skuId, units = offer.units,
			pricePerUnit = offer.pricePerUnit, deadlineAt = os.time() + offer.window,
		})
		note(player, ("Deal accepted — reserve %d %s for %s"):format(offer.units, ProductCatalog[offer.skuId].name, offer.sender), true)
	end
	s.offers[id] = nil
	DataService.Sync(player)
	send(player)
	return true
end

-- Tick (right after deliveries, before sales): fill wholesale reservations,
-- resolve due deals, expire and generate messages
function InboxService.Tick(player)
	local data = DataService.Get(player)
	if not data then return end
	local s = getState(player)
	local now = os.time()
	local changed = false

	for _, deal in ipairs(data.deals.wholesale) do
		local inv = data.inventory[deal.skuId]
		if inv and inv.reserved < deal.units and inv.stock > 0 then
			local move = math.min(inv.stock, deal.units - inv.reserved)
			inv.stock -= move
			inv.reserved += move
		end
	end

	for i = #data.deals.creator, 1, -1 do
		local deal = data.deals.creator[i]
		if deal.resolveAt <= now then
			table.remove(data.deals.creator, i)
			resolveCreator(player, data, deal)
			changed = true
		end
	end
	for i = #data.deals.wholesale, 1, -1 do
		local deal = data.deals.wholesale[i]
		if deal.deadlineAt <= now then
			table.remove(data.deals.wholesale, i)
			resolveWholesale(player, data, deal)
			changed = true
		end
	end

	local pending = 0
	for id, offer in pairs(s.offers) do
		if offer.expiresAt <= now then
			s.offers[id] = nil
			changed = true
		else
			pending += 1
		end
	end

	-- Nobody reaches out until your ads have reached enough people
	local unlocked = data.adReach >= Constants.CREATOR_REACH.Small or s.forced
	if not unlocked then
		s.nextAt = math.max(s.nextAt, now + Constants.INBOX_FIRST_MESSAGE_SECONDS)
	end

	local maxPending, intervalScale = limits(data)
	if unlocked and now >= s.nextAt then
		s.forced = false
		if pending < maxPending then
			generate(player, data, s)
			changed = true
		end
		local wait = rng:NextInteger(Constants.INBOX_INTERVAL_MIN, Constants.INBOX_INTERVAL_MAX) * intervalScale
		s.nextAt = now + wait
	end

	if changed then send(player) end
end

-- Rebirth: open deals and pending offers are dropped with the brand
function InboxService.OnRebirth(player, data)
	data.deals = { creator = {}, wholesale = {} }
	data.badRep = {}
	local s = getState(player)
	s.offers = {}
	send(player)
end

-- Studio dev tool: next tick generates a message
function InboxService.ForceNext(player)
	local s = getState(player)
	s.nextAt = 0
	s.forced = true -- also skips the reach lock
end

function InboxService.SendTo(player)
	send(player)
end

Players.PlayerRemoving:Connect(function(player)
	state[player] = nil
end)

return InboxService
