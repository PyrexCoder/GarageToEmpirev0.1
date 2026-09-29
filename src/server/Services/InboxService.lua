-- Phone inbox (DMs + Retail apps): creator offers (all tiers) and Retail Placement offers (Warehouse+).
--   * Locked until ads have reached CREATOR_REACH.Small people (data.adReach); bigger
--     creators need more reach (and the tier). First message 20s after unlocking.
--   * Creator deals that name a product take 1–3 samples (or the FreeStock ask) from stock.
--   * New message every INBOX_INTERVAL_MIN–MAX s (−15% per Server Rack), max
--     INBOX_MAX_PENDING (+1 per Server Rack); unanswered messages expire after 45s
--     and are not saved.
--   * Accepted deals live in data.deals and resolve later (also after rejoining).
--   * InboxUpdated(feed) sends the player's feed: pending offers + recent notes.
--     isScam never leaves the server.
--   * Tutorial step 5 (TutorialOffer): one safe Small creator DM, even before ads unlock
--     the inbox; never a scam and its post always lands.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProductCatalog = require(ReplicatedStorage.Shared.ProductCatalog)
local CreatorPool = require(ReplicatedStorage.Shared.CreatorPool)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local DataService = require(script.Parent.DataService)
local OrderService = require(script.Parent.OrderService)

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
			expiresAt = offer.expiresAt, at = offer.at, skuId = offer.skuId,
			units = if offer.offerType == "CreatorOffer" then (if offer.askType == "FreeStock" then offer.askAmount else offer.samples) else nil,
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

-- Retail Placement (T3+): a store offers to carry one product for RETAIL_SECONDS
local function makeRetailOffer(data)
	local candidates = {}
	for skuId in pairs(data.inventory) do
		local busy = false
		for _, deal in ipairs(data.deals.retail) do
			if deal.skuId == skuId then busy = true end
		end
		if not busy and ProductCatalog[skuId] then table.insert(candidates, skuId) end
	end
	if #candidates == 0 then return nil end
	table.sort(candidates)
	local skuId = candidates[rng:NextInteger(1, #candidates)]
	local stores = Constants.RETAIL_STORES
	local store = stores[rng:NextInteger(1, #stores)]
	local minutes = Constants.RETAIL_SECONDS // 60
	local name = Economy.ProductName(data, skuId)
	return {
		offerType = "RetailPlacement",
		sender = store,
		skuId = skuId,
		askText = ("%d min · they keep %d%% · uses your stock"):format(minutes, Constants.RETAIL_STORE_CUT * 100),
		text = ("%s wants to carry %s in their stores for %d minutes. Shoppers there buy from your stock (about half your online rate, on top of it); the store keeps %d%%."):format(
			store, name, minutes, Constants.RETAIL_STORE_CUT * 100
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
	if data.facilityTier >= Constants.RETAIL_TIER and rng:NextNumber() < 0.5 then
		offer = makeRetailOffer(data)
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
	-- Creator Network perk: +10% success per stack (taken from the dud share)
	local creatorBonus = Economy.PerkStacks(data, "creator") * Constants.PERK_EFFECT.creator
	local result = if deal.isScam then "dud"
		elseif deal.tutorial then "good"
		elseif roll < outcomes.good + creatorBonus then "good"
		elseif roll < outcomes.good + creatorBonus + outcomes.viral then "viral"
		else "dud"
	local productName = deal.skuId and ProductCatalog[deal.skuId] and ProductCatalog[deal.skuId].name or "brand"
	-- Client plays the good / bad creator sound
	ReplicatedStorage.Remotes.EventFired:FireClient(player, "CreatorResult", { good = result == "good" or result == "viral" })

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

local function endRetail(player, data, deal, dropped)
	if dropped then
		local loss = math.floor(data.followers * Constants.RETAIL_DROP_FOLLOWERS)
		addFollowers(data, -loss)
		note(player, ("%s dropped %s after its bad reviews — −%s followers"):format(
			deal.store, Economy.ProductName(data, deal.skuId), NumberFormat.Short(loss)
		), false)
	else
		note(player, ("%s contract ended — sold %d %s for $%s"):format(
			deal.store, deal.units, Economy.ProductName(data, deal.skuId), NumberFormat.Short(deal.revenue)
		), true)
	end
end

-- Passive retail sales: RETAIL_SELL_SHARE × the product's demand (outside the customer
-- ceiling), from stock, store keeps RETAIL_STORE_CUT; revenue goes to pending like orders
local function sellRetail(data, deal, dt, now)
	local inv = data.inventory[deal.skuId]
	local sku = ProductCatalog[deal.skuId]
	if not inv or not sku or inv.stock <= 0 then return end
	local rate = Economy.RawSellRate(sku, Economy.EffectiveAdLevel(data, inv, now), data) * Constants.RETAIL_SELL_SHARE
	deal.carry = (deal.carry or 0) + rate * dt
	local units = math.min(math.floor(deal.carry), inv.stock)
	if units <= 0 then return end
	deal.carry -= units
	local quality = if (inv.legacyUnits or 0) > 0 and Constants.QUALITY[inv.legacyQuality] then inv.legacyQuality else nil
	local amount = units * Economy.UnitPrice(data, deal.skuId, quality) * Economy.RevenueMultiplier(data) * (1 - Constants.RETAIL_STORE_CUT)
	inv.stock -= units
	inv.legacyUnits = math.max(0, (inv.legacyUnits or 0) - units)
	data.parcels += units -- shipped to the store on the van
	data.parcelTags.retail += units
	deal.units += units
	deal.revenue += amount
	OrderService.RecordRevenue(data, deal.skuId, amount)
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
		-- Stock promised to queued orders can't be used
		local units = if offer.askType == "FreeStock" then offer.askAmount else offer.samples
		local inv = offer.skuId and data.inventory[offer.skuId]
		if units > 0 and (not inv or Economy.FreeStock(data, offer.skuId) < units) then return false, "not_enough_stock" end
		if offer.askType == "CashFee" then
			local ok, err = Economy.CanInvest(data, offer.askAmount)
			if not ok then return false, err end
			data.cash -= offer.askAmount
		end
		-- The product leaves on the van as creator parcels (paid $0); the outcome timer
		-- starts when the van leaves (OnVanLeft). Deals with nothing to ship start now.
		local ships = inv ~= nil and units > 0
		if ships then
			inv.stock -= units
			inv.legacyUnits = math.max(0, (inv.legacyUnits or 0) - units)
			data.parcels += units
			data.parcelTags.creator += units
		end
		table.insert(data.deals.creator, {
			id = offer.id, handle = offer.sender, followers = offer.senderFollowers, size = offer.size,
			skuId = offer.skuId, isScam = offer.isScam, units = if ships then units else 0, tutorial = offer.tutorial,
			shipped = not ships,
			resolveAt = if ships then 0 else os.time() + rng:NextInteger(Constants.CREATOR_RESOLVE_MIN, Constants.CREATOR_RESOLVE_MAX),
		})
		if ships then
			note(player, ("Deal accepted — %d× %s packed for %s (ships on the next van)"):format(units, Economy.ProductName(data, offer.skuId), offer.sender), true)
		else
			note(player, ("Deal accepted — %s will post soon"):format(offer.sender), true)
		end
	else
		if not data.inventory[offer.skuId] then return false, "not_owned" end
		for _, deal in ipairs(data.deals.retail) do
			if deal.skuId == offer.skuId then return false, "deal_exists" end
		end
		table.insert(data.deals.retail, {
			id = offer.id, store = offer.sender, skuId = offer.skuId,
			endsAt = os.time() + Constants.RETAIL_SECONDS, carry = 0, units = 0, revenue = 0,
		})
		note(player, ("%s now carries %s for %d minutes"):format(offer.sender, Economy.ProductName(data, offer.skuId), Constants.RETAIL_SECONDS // 60), true)
	end
	s.offers[id] = nil
	DataService.Sync(player)
	send(player)
	return true
end

-- Tick (before sales): run retail contracts,
-- resolve due deals, expire and generate messages
function InboxService.Tick(player)
	local data = DataService.Get(player)
	if not data then return end
	local s = getState(player)
	local now = os.time()
	local changed = false

	-- Retail contracts: sell, end on time, or get dropped for bad reputation
	for i = #data.deals.retail, 1, -1 do
		local deal = data.deals.retail[i]
		if not data.inventory[deal.skuId] then
			table.remove(data.deals.retail, i)
		elseif (data.badRep[deal.skuId] or 0) > now then
			table.remove(data.deals.retail, i)
			endRetail(player, data, deal, true)
			changed = true
		elseif deal.endsAt <= now then
			table.remove(data.deals.retail, i)
			endRetail(player, data, deal, false)
			changed = true
		else
			sellRetail(data, deal, Constants.SELL_TICK_SECONDS, now)
		end
	end

	for i = #data.deals.creator, 1, -1 do
		local deal = data.deals.creator[i]
		-- resolveAt 0 = still waiting for the van
		if deal.resolveAt > 0 and deal.resolveAt <= now then
			table.remove(data.deals.creator, i)
			resolveCreator(player, data, deal)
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

-- Called by PayoutService when the van leaves: creator shipments are on their way, so
-- their outcome timers start now
function InboxService.OnVanLeft(player, data)
	local shipped = false
	local now = os.time()
	for _, deal in ipairs(data.deals.creator) do
		if deal.shipped == false then
			deal.shipped = true
			deal.resolveAt = now + rng:NextInteger(Constants.CREATOR_RESOLVE_MIN, Constants.CREATOR_RESOLVE_MAX)
			note(player, ("Shipped %d× %s to %s"):format(deal.units or 0, Economy.ProductName(data, deal.skuId), deal.handle), true)
			shipped = true
		end
	end
	if shipped then send(player) end
end

-- Rebirth: open deals and pending offers are dropped with the brand
function InboxService.OnRebirth(player, data)
	data.deals = { creator = {}, retail = {} }
	data.badRep = {}
	local s = getState(player)
	s.offers = {}
	send(player)
end

-- Tutorial step 5: a safe Small creator asking for one free sample (or nothing if no
-- stock is free). Does nothing while one is already waiting.
function InboxService.TutorialOffer(player)
	local data = DataService.Get(player)
	if not data then return end
	local s = getState(player)
	for _, offer in pairs(s.offers) do
		if offer.tutorial then return end
	end
	local skuId
	for id in pairs(data.inventory) do
		if ProductCatalog[id] and (not skuId or id < skuId) then skuId = id end
	end
	local samples = if skuId and Economy.FreeStock(data, skuId) > 0 then 1 else 0
	local productName = skuId and Economy.ProductName(data, skuId)
	local range = Tutorial.CREATOR_FOLLOWERS
	local followers = rng:NextInteger(range[1], range[2])
	if followers % 1000 == 0 then followers += 7 end -- round numbers are a scam tell
	local now = os.time()
	local offer = {
		offerType = "CreatorOffer",
		sender = CreatorPool.Handle(rng),
		senderFollowers = followers,
		size = "Small",
		skuId = if samples > 0 then skuId else nil,
		isScam = false,
		tutorial = true,
		askType = "None",
		askAmount = 0,
		askText = if samples > 0 then ("1× %s (sample)"):format(productName) else "Nothing",
		samples = samples,
		text = CreatorPool.OfferText(rng, productName, "None", "", {}),
		id = nextId(s),
		at = now,
		expiresAt = now + Tutorial.OFFER_SECONDS,
	}
	s.offers[offer.id] = offer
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
