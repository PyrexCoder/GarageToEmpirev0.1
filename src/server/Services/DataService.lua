-- Sole owner of persistence, backed by ProfileStore (session-locked profiles).
--   * Store "PlayerProfiles_v1", key "Player_<userId>". ProfileStore autosaves, releases on
--     leave/shutdown and runs in memory (nothing saved) when DataStores aren't available
--     (unpublished place, or Studio without API access).
--   * Migration: a new profile (no `migratedV1` flag) reads the old "PlayerData_v1" save once
--     and marks itself migrated. PlayerData_v1 is never written again.
--   * The profile's Data table IS the player data (services mutate it in place); it's merged
--     with PlayerDataSchema on every load so new fields reach old saves.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Constants = require(ReplicatedStorage.Shared.Constants)
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
local Perks = require(ReplicatedStorage.Shared.Perks)
local PlayerDataSchema = require(ReplicatedStorage.Shared.PlayerDataSchema)
local ProfileStore = require(ServerScriptService.Packages.ProfileStore)

local STORE_NAME = "PlayerProfiles_v1"
local LEGACY_STORE_NAME = "PlayerData_v1" -- read-only, for migration
local MAX_ATTEMPTS = 3
local SAVE_CONFIRM_TIMEOUT = 20 -- seconds DataService.Save waits for ProfileStore to confirm

-- Keys whose children are dynamic (keyed by skuId): saved contents replace the
-- schema's defaults instead of being merged key-by-key.
local DYNAMIC_KEYS = {
	inventory = true, ownedSKUs = true, deliveries = true, launchedSKUs = true,
	tiles = true, placed = true, storage = true, unlockedDecor = true, deals = true, badRep = true,
	orderQueue = true, unlockedSignStyles = true, loanUnlocks = true, receipts = true,
	hires = true, staff = true, reviews = true, savedLayouts = true, perks = true, perkChoices = true,
}
-- Defaults applied to every saved inventory entry so new per-SKU fields reach old saves.
local INVENTORY_ENTRY_DEFAULTS = {
	stock = 0, incoming = 0, adSpendLevel = 0, sellCarry = 0,
	quality = "Standard", customName = "", legacyQuality = "", legacyUnits = 0,
}

local PlayerStore = ProfileStore.New(STORE_NAME, {})

local legacyStore
do
	local ok, result = pcall(function() return DataStoreService:GetDataStore(LEGACY_STORE_NAME) end)
	if ok then legacyStore = result end
end

local cache = {} -- [userId] = data (the profile's Data table)
local profiles = {} -- [userId] = Profile

local DataService = {}

local function deepCopy(t)
	local out = {}
	for k, v in pairs(t) do
		out[k] = type(v) == "table" and deepCopy(v) or v
	end
	return out
end

local function merge(schema, saved)
	local out = deepCopy(schema)
	for k, v in pairs(saved) do
		local default = schema[k]
		if default ~= nil and type(default) ~= type(v) then
			warn("[DataService] Type mismatch for", k, "- using default")
		elseif DYNAMIC_KEYS[k] then
			out[k] = deepCopy(v)
		elseif type(v) == "table" then
			out[k] = merge(default or {}, v)
		else
			out[k] = v
		end
	end
	return out
end

local function applyInventoryDefaults(data)
	for _, entry in pairs(data.inventory) do
		for field, value in pairs(INVENTORY_ENTRY_DEFAULTS) do
			if type(entry[field]) ~= type(value) then
				entry[field] = value
			end
		end
	end
end

-- Phase 3.5: wholesale deals are gone (held stock goes back on sale); retail deals list
local function migrate(data)
	for _, entry in pairs(data.inventory) do
		if type(entry.reserved) == "number" then
			entry.stock += entry.reserved
			entry.reserved = nil
		end
	end
	data.deals.wholesale = nil
	data.deals.retail = data.deals.retail or {}
	data.deals.creator = data.deals.creator or {}
end

-- Replaces NaN/±inf anywhere in the data with 0 so a bad value can't corrupt a save
local function sanitize(t, path)
	for k, v in pairs(t) do
		if type(v) == "number" and (v ~= v or v == math.huge or v == -math.huge) then
			warn(("[DataService] Non-finite number at %s.%s, saving 0"):format(path, tostring(k)))
			t[k] = 0
		elseif type(v) == "table" then
			sanitize(v, path .. "." .. tostring(k))
		end
	end
end

local function withRetries(label, fn)
	local ok, result
	for attempt = 1, MAX_ATTEMPTS do
		ok, result = pcall(fn)
		if ok then return true, result end
		warn(("[DataService] %s failed (attempt %d/%d): %s"):format(label, attempt, MAX_ATTEMPTS, tostring(result)))
		if attempt < MAX_ATTEMPTS then task.wait(attempt * 2) end
	end
	return false, result
end

local function keyFor(userId)
	return "Player_" .. userId
end

-- Swaps the contents of `target` for `source` (keeps the table identity ProfileStore saves)
local function replaceContents(target, source)
	table.clear(target)
	for k, v in pairs(source) do
		target[k] = v
	end
end

-- Old saves: read PlayerData_v1 once. Returns ok, savedTableOrNil.
local function readLegacy(userId)
	if not legacyStore or ProfileStore.DataStoreState ~= "Access" then return true, nil end
	return withRetries("Legacy read " .. userId, function()
		return legacyStore:GetAsync(keyFor(userId))
	end)
end

function DataService.Get(player)
	return cache[player.UserId]
end

-- Starts the player's profile session and returns their data and whether it's a brand-new
-- save (no profile and no old PlayerData_v1 save), or nil if the load failed (player is
-- kicked) or they left mid-load.
function DataService.Load(player)
	local userId = player.UserId
	local profile = PlayerStore:StartSessionAsync(keyFor(userId), {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		if player.Parent == Players then
			player:Kick("Couldn't load your save. Please rejoin in a moment.")
		end
		return nil
	end
	profile:AddUserId(userId) -- GDPR

	local source = profile.Data
	local migrated = false
	if profile.Data.migratedV1 ~= true then
		-- First session in the new system: bring over the old save (if any)
		local ok, legacy = readLegacy(userId)
		if not ok then
			-- Don't mark as migrated or hand out a fresh save; the next join tries again
			profile:EndSession()
			if player.Parent == Players then
				player:Kick("Couldn't load your save. Please rejoin in a moment.")
			end
			return nil
		end
		if type(legacy) == "table" then
			source = legacy
			migrated = true
		end
	end

	-- A new profile's Data is empty; anything else (or a migrated legacy save) is an old save
	local isNew = next(source) == nil
	local data = merge(PlayerDataSchema, source)
	-- Saves from before the tutorial existed skip it
	if not isNew and source.tutorialStep == nil then
		data.tutorialStep = Tutorial.DONE
	end
	applyInventoryDefaults(data)
	migrate(data)
	-- Founder Perks used to be stack counts of six perks; now they're totals (rolodex rarities)
	if source.perkVersion == nil then data.perkVersion = 0 end
	Perks.Migrate(data)
	data.migratedV1 = true
	data.stats.sessionRevenue = 0
	-- Saves from before lifetimeRevenue existed: at least this run's revenue
	data.stats.lifetimeRevenue = math.max(data.stats.lifetimeRevenue, data.stats.totalRevenue)
	replaceContents(profile.Data, data)

	profile.OnSave:Connect(function()
		sanitize(profile.Data, "data")
	end)
	profile.OnSessionEnd:Connect(function()
		-- Release() clears profiles[userId] first, so this only runs the kick when the session
		-- ended some other way (another server took it): don't keep playing unsaved
		if profiles[userId] ~= profile then return end
		profiles[userId] = nil
		cache[userId] = nil
		if player.Parent == Players then
			player:Kick("Your save was opened on another server. Please rejoin.")
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return nil
	end
	profiles[userId] = profile
	cache[userId] = profile.Data
	if migrated then
		print(("[DataService] Migrated %s from %s (cash=%s)"):format(player.Name, LEGACY_STORE_NAME, tostring(profile.Data.cash)))
	end
	print(("[DataService] Loaded %s (cash=%s, new=%s, saving=%s)"):format(player.Name, tostring(profile.Data.cash), tostring(isNew), tostring(ProfileStore.DataStoreState == "Access")))
	return profile.Data, isNew
end

-- Replaces the player's data with fresh defaults (Studio dev tools only)
function DataService.Reset(player)
	local profile = profiles[player.UserId]
	if not profile then return nil end
	local data = deepCopy(PlayerDataSchema)
	data.migratedV1 = true
	replaceContents(profile.Data, data)
	return profile.Data
end

function DataService.Sync(player)
	local data = cache[player.UserId]
	if data then
		ReplicatedStorage.Remotes.DataUpdated:FireClient(player, data)
	end
end

-- Saves now and yields until ProfileStore confirms it (used after purchases).
-- Returns true once the save is confirmed; true right away when DataStores aren't
-- available (nothing is saved in that mode).
function DataService.Save(player)
	local profile = profiles[player.UserId]
	if not profile or not profile:IsActive() then return false end
	if ProfileStore.DataStoreState ~= "Access" then return true end
	local before = profile.LastSavedData
	profile:Save()
	local deadline = os.clock() + SAVE_CONFIRM_TIMEOUT
	while profile.LastSavedData == before and profile:IsActive() and os.clock() < deadline do
		task.wait(0.1)
	end
	return profile.LastSavedData ~= before
end

-- Ends the session (ProfileStore saves and releases the lock)
function DataService.Release(player)
	local userId = player.UserId
	local profile = profiles[userId]
	profiles[userId] = nil
	cache[userId] = nil
	if profile and profile:IsActive() then
		print(("[DataService] Saving %s on leave (cash=%s)"):format(player.Name, tostring(profile.Data.cash)))
		profile:EndSession()
	end
end

-- ProfileStore autosaves and saves everything on shutdown by itself; this sets its period.
function DataService.StartAutosave()
	ProfileStore.SetConstant("AUTO_SAVE_PERIOD", Constants.AUTOSAVE_SECONDS)
end

return DataService
