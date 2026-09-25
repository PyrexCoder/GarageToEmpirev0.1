local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage.Shared.Constants)

-- 1. Remotes
local Remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = ReplicatedStorage
for _, name in ipairs({ "BuyProduct", "SetAdSpend", "RestockRequest", "RequestRebirth", "DataUpdated", "LeaderboardUpdated", "ActionResult", "RequestSync", "PayoutReceived", "ShipNow", "DiscontinueProduct" }) do
	if not Remotes:FindFirstChild(name) then
		local r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = Remotes
	end
end

-- 2. Services
local Services = script.Parent.Parent.Services
local DataService = require(Services.DataService)
local ProductService = require(Services.ProductService)
local AdSpendService = require(Services.AdSpendService)
local InventoryService = require(Services.InventoryService)
local FacilityService = require(Services.FacilityService)
local RebirthService = require(Services.RebirthService)
local LeaderboardService = require(Services.LeaderboardService)
local GamepassService = require(Services.GamepassService)
local DevProductService = require(Services.DevProductService)
local DevService = require(Services.DevService)
local PayoutService = require(Services.PayoutService)

DataService.StartAutosave()
GamepassService.Start()
DevProductService.Start()
LeaderboardService.Start()
PayoutService.Start()
DevService.Start() -- Studio only

-- 3. Player lifecycle
local function onPlayerAdded(player)
	local data = DataService.Load(player)
	if not data then return end -- load failed (kicked) or player left mid-load
	InventoryService.Reconcile(player)
	PayoutService.OnLoaded(player)
	GamepassService.LoadOwnership(player)
	FacilityService.Assign(player)
	FacilityService.SetTier(player, data.facilityTier)
	DataService.Sync(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(onPlayerAdded, p) end

Players.PlayerRemoving:Connect(function(player)
	task.spawn(LeaderboardService.Push, player) -- reads data before Release clears it
	FacilityService.Release(player)
	DataService.Release(player)
end)

-- 4. Remote handlers (server validates everything)
local function reply(player, action, ok, err)
	Remotes.ActionResult:FireClient(player, action, ok, err)
end

Remotes.BuyProduct.OnServerEvent:Connect(function(player, skuId)
	if type(skuId) ~= "string" then return end
	reply(player, "BuyProduct", ProductService.BuySKU(player, skuId))
end)

Remotes.DiscontinueProduct.OnServerEvent:Connect(function(player, skuId)
	if type(skuId) ~= "string" then return end
	reply(player, "DiscontinueProduct", ProductService.Discontinue(player, skuId))
end)

Remotes.SetAdSpend.OnServerEvent:Connect(function(player, skuId, level)
	if type(skuId) ~= "string" or type(level) ~= "number" then return end
	reply(player, "SetAdSpend", AdSpendService.SetLevel(player, skuId, level))
end)

Remotes.RestockRequest.OnServerEvent:Connect(function(player, skuId)
	if type(skuId) ~= "string" then return end
	reply(player, "RestockRequest", InventoryService.Restock(player, skuId))
end)

Remotes.RequestRebirth.OnServerEvent:Connect(function(player)
	reply(player, "RequestRebirth", RebirthService.Rebirth(player))
end)

Remotes.ShipNow.OnServerEvent:Connect(function(player)
	PayoutService.ShipNow(player) -- ignored when nothing is pending
end)

-- Client UI asks for a snapshot once it's listening (the join-time Sync can arrive before that)
Remotes.RequestSync.OnServerEvent:Connect(function(player)
	DataService.Sync(player)
	LeaderboardService.SendTo(player)
end)

-- 5. Tick loop
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < Constants.SELL_TICK_SECONDS then return end
	local tick = acc
	acc = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if DataService.Get(player) then
			InventoryService.Tick(player)
			AdSpendService.Tick(player, tick)
			ProductService.Tick(player, tick)
			InventoryService.AutoRestockTick(player)
			FacilityService.CheckTierUp(player)
			DataService.Sync(player)
		end
	end
end)

print("[GTE] Server booted")
