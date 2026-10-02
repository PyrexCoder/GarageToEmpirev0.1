local Constants = require(script.Parent.Constants)
local ProductCatalog = require(script.Parent.ProductCatalog)

local ownedSKUs, inventory, launchedSKUs = {}, {}, {}
for _, skuId in ipairs(Constants.STARTER_SKUS) do
	ownedSKUs[skuId] = true
	launchedSKUs[skuId] = true
	inventory[skuId] = {
		stock = ProductCatalog[skuId].startingStock, incoming = 0, adSpendLevel = 0, sellCarry = 0,
		quality = "Standard", customName = "", legacyQuality = "", legacyUnits = 0,
	}
end

return {
	-- Save system: true once the old PlayerData_v1 save was brought into ProfileStore
	migratedV1 = false,

	-- Onboarding (shared/Tutorial.lua): 1..6 = active step, Tutorial.DONE = finished or skipped.
	-- Old saves without this field are set to DONE on load. tutorialReplay = started from Settings.
	tutorialStep = 1,
	tutorialReplay = false,

	-- Player settings (Settings window): volumes 0–1; SFX plays at master × sfx; shake = camera
	-- shake on huge payouts
	settings = { master = 1, sfx = 1, shake = true },

	cash = Constants.STARTING_CASH,
	facilityTier = 1,
	rebirths = 0,
	rebirthMultiplier = 1.0,
	adBoostExpiresAt = 0,

	-- Sales revenue waiting for the next payout, and when that payout happens (os.time; 0 = not scheduled)
	pendingBalance = 0,
	nextPayoutAt = 0,

	ownedSKUs = ownedSKUs,
	inventory = inventory,
	-- Every SKU ever launched this run; relaunching one starts with 0 stock
	launchedSKUs = launchedSKUs,
	-- Pending restocks: { skuId, units, arrivesAt (os.time) }
	deliveries = {},

	-- Build grid (see BuildService). gridTier = tier the tiles were laid out for (0 = not set up yet)
	gridTier = 0,
	tiles = {}, -- ["x,z"] = level (1 concrete, 2 epoxy, 3 polished; missing = unbought)
	placed = {}, -- { uid, itemId, cell = "x,z", rotation, paid }
	storage = {}, -- { uid, itemId, paid } — owned but not placed (free to place)
	nextItemUid = 1,
	layoutVersion = 0, -- bumped on every tile/placement change (Economy.Layout cache)

	followers = Constants.STARTING_FOLLOWERS,

	-- Staff hired at Desks: { deskUid, role, name, speed, wage } (speed scales the role's effect)
	hires = {},
	staff = {}, -- legacy role counts (migrated into hires on load)

	-- Orders waiting for Accept / Decline: { id, type, skuId, units, skuId2, units2, total, refund, big, expiresAt }
	orderQueue = {},
	parcels = 0, -- units packed for the van (orders + creator shipments + retail)
	parcelTags = { creator = 0, retail = 0 }, -- how many of `parcels` are creator / retail boxes
	adReach = 0, -- people reached by ads this run (unlocks the inbox)
	nextOrderId = 1,
	-- Ops Computer analytics (this run)
	analytics = {
		minutes = {}, -- { t = os.time() // 60, revenue } for the last 10 minutes
		skuRevenue = {}, -- [skuId] = revenue this run
		recentTotals = {}, -- last 10 accepted order totals (Return orders refund one)
		ordersMissed = 0,
	},

	-- Accepted Phone deals (resolve on return, like restocks)
	deals = {
		creator = {}, -- { id, handle, followers, size, skuId, isScam, resolveAt }
		retail = {}, -- { id, store, skuId, endsAt, carry, units, revenue } (Retail Placement, T3+)
	},
	badRep = {}, -- [skuId] = os.time until which the SKU sells at half rate

	-- Brand Feed: recent 4–5★ reviews { name, stars, skuId, product, text, at }; review follower cap window
	reviews = {},
	reviewWindow = { start = 0, gained = 0 },

	-- Kept across Sell the Brand
	savedLayouts = {}, -- [tostring(tier)] = { tiles = { [key] = level }, items = { { itemId, cell, rotation, level, assignedSku } } }
	perks = {}, -- [perkId] = total of the Founder Perk values picked (shared/Perks.lua)
	perkChoices = {}, -- cards dealt after Sell the Brand { { id, rarity } }, waiting for a pick (empty = none)
	perkVersion = 2, -- 2 = perks hold totals; saves without the field had stack counts (Perks.Migrate)

	-- Random event state (CustomerService); "" / 0 / false = inactive
	events = { nextEventAt = 0, bulkOrderSku = "", viralUntil = 0, supplierDelay = false },

	-- Customization (cosmetic)
	paint = { walls = 1, floor = 1 }, -- indexes into Constants.PAINT_COLORS
	brandName = "",
	unlockedDecor = {}, -- [itemId] = true
	signStyle = 1, -- index into Constants.SIGN_STYLES
	unlockedSignStyles = {}, -- [tostring(index)] = true (1 is always free)

	-- Credits and loans (kept on rebirth)
	credits = 0,
	daily = { lastDay = 0, streak = 0 }, -- lastDay = os.time() // 86400 of the last claim
	loanUnlocks = {}, -- [size] = true
	loan = { size = "", owed = 0, borrowed = 0 }, -- size "" = no loan open
	receipts = {}, -- recent dev product PurchaseIds already granted (idempotency)

	gamepasses = {
		DoubleCash = false,
		AutoRestock = false,
		PremiumAdReach = false,
		VIPBrandPack = false,
		PremiumDecor = false,
	},

	stats = {
		totalRevenue = 0, -- this run (tiers, rebirth gate); reset on rebirth
		lifetimeRevenue = 0, -- all runs, never reset (leaderboard)
		sessionRevenue = 0,
	},
}
