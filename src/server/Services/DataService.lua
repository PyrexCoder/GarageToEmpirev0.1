-- Sole owner of persistence. Phase 5: replace internals with ProfileService.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Shared.Constants)
local PlayerDataSchema = require(ReplicatedStorage.Shared.PlayerDataSchema)

local MAX_ATTEMPTS = 3
local SHUTDOWN_TIMEOUT = 25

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

local store
do
	local ok, result = pcall(function() return DataStoreService:GetDataStore("PlayerData_v1") end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore unavailable, running without persistence:", result)
	end
end

local cache = {}
local pendingSaves = 0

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

local function write(userId, data)
	if not store then return true end
	sanitize(data, "data")
	pendingSaves += 1
	local ok = withRetries("Save " .. userId, function()
		store:SetAsync(keyFor(userId), data, { userId })
	end)
	pendingSaves -= 1
	return ok
end

function DataService.Get(player)
	return cache[player.UserId]
end

-- Returns the player's data, or nil if the load failed (player is kicked) or they left mid-load.
function DataService.Load(player)
	local saved
	if store then
		local ok, result = withRetries("Load " .. player.UserId, function()
			return store:GetAsync(keyFor(player.UserId))
		end)
		if not ok then
			-- Never hand out defaults on a failed read: saving them would wipe the real save.
			player:Kick("Couldn't load your save. Please rejoin in a moment.")
			return nil
		end
		saved = result
	end

	if player.Parent ~= Players then return nil end

	local data = saved and merge(PlayerDataSchema, saved) or deepCopy(PlayerDataSchema)
	applyInventoryDefaults(data)
	migrate(data)
	data.stats.sessionRevenue = 0
	-- Saves from before lifetimeRevenue existed: at least this run's revenue
	data.stats.lifetimeRevenue = math.max(data.stats.lifetimeRevenue, data.stats.totalRevenue)
	cache[player.UserId] = data
	print(("[DataService] Loaded %s (cash=%s, new=%s)"):format(player.Name, tostring(data.cash), tostring(saved == nil)))
	return data
end

-- Replaces the player's data with fresh defaults (Studio dev tools only)
function DataService.Reset(player)
	if not cache[player.UserId] then return nil end
	local data = deepCopy(PlayerDataSchema)
	cache[player.UserId] = data
	return data
end

function DataService.Sync(player)
	local data = cache[player.UserId]
	if data then
		ReplicatedStorage.Remotes.DataUpdated:FireClient(player, data)
	end
end

function DataService.Save(player)
	local data = cache[player.UserId]
	if not data then return false end
	return write(player.UserId, data)
end

function DataService.Release(player)
	local data = cache[player.UserId]
	if not data then return end
	cache[player.UserId] = nil
	if write(player.UserId, data) then
		print(("[DataService] Saved %s on leave (cash=%s)"):format(player.Name, tostring(data.cash)))
	end
end

function DataService.StartAutosave()
	task.spawn(function()
		while true do
			task.wait(Constants.AUTOSAVE_SECONDS)
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(DataService.Save, player)
			end
		end
	end)

	game:BindToClose(function()
		for userId, data in pairs(cache) do
			task.spawn(function()
				if write(userId, data) then
					print(("[DataService] Saved %d on shutdown (cash=%s)"):format(userId, tostring(data.cash)))
				end
			end)
		end
		-- Also waits on saves started by PlayerRemoving -> Release during shutdown.
		local deadline = os.clock() + SHUTDOWN_TIMEOUT
		repeat task.wait() until pendingSaves == 0 or os.clock() > deadline
	end)
end

return DataService
