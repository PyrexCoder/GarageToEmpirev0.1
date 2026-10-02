local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage.Shared.Constants)

-- 1. Remotes
local Remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = ReplicatedStorage
for _, name in ipairs({ "BuyProduct", "SetAdSpend", "RestockRequest", "RequestRebirth", "DataUpdated", "LeaderboardUpdated", "ActionResult", "RequestSync", "PayoutReceived", "ShipNow", "DiscontinueProduct",
	"BuyTile", "UpgradeTile", "SellTileUpgrade", "PlaceItem", "MoveItem", "SellItem", "MoveFacility", "SetPaint", "SetBrandName",
	"FireStaff", "RequestCandidates", "HireCandidate", "StaffCandidates", "OrderPlaced", "EventFired", "VanVisit",
	"InboxUpdated", "InboxRespond",
	"AcceptOrder", "DeclineOrder", "AssignShelf", "UpgradeShelf",
	"InstantDelivery", "UnlockDecor", "SetSignStyle", "UnlockLoan", "TakeLoan", "RepayLoan",
	"RelaunchProduct", "RebuildLayout", "ChoosePerk", "TutorialCommand", "SetVolume", "SetShake", "SetItemColor", "RedealPerks" }) do
	if not Remotes:FindFirstChild(name) then
		local r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = Remotes
	end
end

-- 2. Code-built art (facilities, stations, decor, van, products) into the model folders;
-- models already there (made in Studio) are kept
require(script.Parent.Parent.Art.ArtLibrary).Install()

-- 3. Services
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
local BuildService = require(Services.BuildService)
local StaffService = require(Services.StaffService)
local CustomerService = require(Services.CustomerService)
local InboxService = require(Services.InboxService)
local OrderService = require(Services.OrderService)
local CreditService = require(Services.CreditService)
local LoanService = require(Services.LoanService)
local TutorialService = require(Services.TutorialService)

DataService.StartAutosave()
GamepassService.Start()
DevProductService.Start()
LeaderboardService.Start()
PayoutService.Start()
DevService.Start() -- Studio only

-- 3. Player lifecycle
local function onPlayerAdded(player)
	local data, isNew = DataService.Load(player)
	if not data then return end -- load failed (kicked) or player left mid-load
	TutorialService.OnLoaded(player, isNew) -- new saves start the tutorial (old saves skip it)
	InventoryService.Reconcile(player)
	PayoutService.OnLoaded(player)
	BuildService.OnLoaded(player)
	StaffService.OnLoaded(player) -- old per-role staff counts become Desk hires
	GamepassService.LoadOwnership(player)
	CreditService.OnLoaded(player) -- daily login Credits
	FacilityService.Assign(player)
	FacilityService.SetTier(player, data.facilityTier)
	DataService.Sync(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(onPlayerAdded, p) end

Players.PlayerRemoving:Connect(function(player)
	task.spawn(LeaderboardService.Push, player) -- reads data before Release clears it
	FacilityService.Release(player)
	BuildService.PlayerRemoving(player)
	DataService.Release(player)
end)

-- 4. Remote handlers (server validates everything)
-- Every successful action also counts toward the tutorial step it belongs to
local function reply(player, action, ok, err)
	Remotes.ActionResult:FireClient(player, action, ok, err)
	if ok then TutorialService.OnAction(player, action) end
end

-- Launch: skuId, quality ("Budget" | "Standard" | "Premium"), name ("" = catalog name), shelfUid (optional)
Remotes.BuyProduct.OnServerEvent:Connect(function(player, skuId, quality, name, shelfUid)
	if type(skuId) ~= "string" then return end
	if quality ~= nil and type(quality) ~= "string" then return end
	if name ~= nil and type(name) ~= "string" then return end
	if shelfUid ~= nil and type(shelfUid) ~= "number" then return end
	reply(player, "BuyProduct", ProductService.BuySKU(player, skuId, quality, name, shelfUid))
end)

Remotes.RelaunchProduct.OnServerEvent:Connect(function(player, skuId, quality, name)
	if type(skuId) ~= "string" or type(quality) ~= "string" then return end
	if name ~= nil and type(name) ~= "string" then return end
	reply(player, "RelaunchProduct", ProductService.Relaunch(player, skuId, quality, name))
end)

Remotes.DiscontinueProduct.OnServerEvent:Connect(function(player, skuId)
	if type(skuId) ~= "string" then return end
	reply(player, "DiscontinueProduct", ProductService.Discontinue(player, skuId))
end)

Remotes.SetAdSpend.OnServerEvent:Connect(function(player, skuId, level)
	if type(skuId) ~= "string" or type(level) ~= "number" then return end
	reply(player, "SetAdSpend", AdSpendService.SetLevel(player, skuId, level))
end)

Remotes.RestockRequest.OnServerEvent:Connect(function(player, skuId, units)
	if type(skuId) ~= "string" or (units ~= nil and type(units) ~= "number") then return end
	reply(player, "RestockRequest", InventoryService.Restock(player, skuId, units))
end)

Remotes.RequestRebirth.OnServerEvent:Connect(function(player)
	reply(player, "RequestRebirth", RebirthService.Rebirth(player))
end)

Remotes.ShipNow.OnServerEvent:Connect(function(player)
	PayoutService.ShipNow(player) -- ignored when nothing is pending
end)

-- Build grid (BuildService validates everything via shared BuildRules)
Remotes.BuyTile.OnServerEvent:Connect(function(player, cellKey)
	reply(player, "BuyTile", BuildService.BuyTile(player, cellKey))
end)

Remotes.UpgradeTile.OnServerEvent:Connect(function(player, cellKey)
	reply(player, "UpgradeTile", BuildService.UpgradeTile(player, cellKey))
end)

Remotes.SellTileUpgrade.OnServerEvent:Connect(function(player, cellKey)
	reply(player, "SellTileUpgrade", BuildService.SellTileUpgrade(player, cellKey))
end)

Remotes.PlaceItem.OnServerEvent:Connect(function(player, itemId, cellKey, rotation)
	if type(itemId) ~= "string" then return end
	reply(player, "PlaceItem", BuildService.PlaceItem(player, itemId, cellKey, rotation))
end)

Remotes.SetItemColor.OnServerEvent:Connect(function(player, uid, colorIndex)
	if type(uid) ~= "number" or type(colorIndex) ~= "number" then return end
	reply(player, "SetItemColor", BuildService.SetItemColor(player, uid, colorIndex))
end)

Remotes.MoveItem.OnServerEvent:Connect(function(player, uid, cellKey, rotation)
	if type(uid) ~= "number" then return end
	reply(player, "MoveItem", BuildService.MoveItem(player, uid, cellKey, rotation))
end)

Remotes.SellItem.OnServerEvent:Connect(function(player, uid)
	if type(uid) ~= "number" then return end
	reply(player, "SellItem", BuildService.SellItem(player, uid))
end)

Remotes.MoveFacility.OnServerEvent:Connect(function(player)
	reply(player, "MoveFacility", BuildService.MoveFacility(player))
end)

Remotes.SetPaint.OnServerEvent:Connect(function(player, target, colorIndex)
	reply(player, "SetPaint", BuildService.SetPaint(player, target, colorIndex))
end)

Remotes.SetBrandName.OnServerEvent:Connect(function(player, text)
	reply(player, "SetBrandName", BuildService.SetBrandName(player, text))
end)

-- Hiring at Desks
Remotes.RequestCandidates.OnServerEvent:Connect(function(player, deskUid, role, reroll)
	if type(deskUid) ~= "number" or type(role) ~= "string" then return end
	reply(player, "RequestCandidates", StaffService.Candidates(player, deskUid, role, reroll == true))
end)

Remotes.HireCandidate.OnServerEvent:Connect(function(player, deskUid, index)
	if type(deskUid) ~= "number" or type(index) ~= "number" then return end
	reply(player, "HireCandidate", StaffService.Hire(player, deskUid, index))
end)

Remotes.FireStaff.OnServerEvent:Connect(function(player, deskUid)
	if type(deskUid) ~= "number" then return end
	reply(player, "FireStaff", StaffService.Fire(player, deskUid))
end)

-- After Sell the Brand
Remotes.RebuildLayout.OnServerEvent:Connect(function(player)
	reply(player, "RebuildLayout", BuildService.RebuildLayout(player))
end)

-- Founder Perk rolodex: keep card `index`, or redeal for Credits
Remotes.ChoosePerk.OnServerEvent:Connect(function(player, index)
	if type(index) ~= "number" then return end
	reply(player, "ChoosePerk", RebirthService.ChoosePerk(player, index))
end)

Remotes.RedealPerks.OnServerEvent:Connect(function(player)
	reply(player, "RedealPerks", RebirthService.RedealPerks(player))
end)

Remotes.AcceptOrder.OnServerEvent:Connect(function(player, id)
	if type(id) ~= "number" then return end
	reply(player, "AcceptOrder", OrderService.Accept(player, id))
end)

Remotes.DeclineOrder.OnServerEvent:Connect(function(player, id)
	if type(id) ~= "number" then return end
	reply(player, "DeclineOrder", OrderService.Decline(player, id))
end)

Remotes.AssignShelf.OnServerEvent:Connect(function(player, uid, skuId)
	if type(uid) ~= "number" or type(skuId) ~= "string" then return end
	reply(player, "AssignShelf", BuildService.AssignShelf(player, uid, skuId))
end)

Remotes.UpgradeShelf.OnServerEvent:Connect(function(player, uid)
	if type(uid) ~= "number" then return end
	reply(player, "UpgradeShelf", BuildService.UpgradeShelf(player, uid))
end)

Remotes.InboxRespond.OnServerEvent:Connect(function(player, id, accepted)
	if type(id) ~= "number" or type(accepted) ~= "boolean" then return end
	reply(player, "InboxRespond", InboxService.Respond(player, id, accepted))
end)

-- Client UI asks for a snapshot once it's listening (the join-time Sync can arrive before that)
-- Credits and loans
Remotes.InstantDelivery.OnServerEvent:Connect(function(player, skuId)
	if type(skuId) ~= "string" then return end
	reply(player, "InstantDelivery", CreditService.InstantDelivery(player, skuId))
end)

Remotes.UnlockDecor.OnServerEvent:Connect(function(player, itemId)
	if type(itemId) ~= "string" then return end
	reply(player, "UnlockDecor", CreditService.UnlockDecor(player, itemId))
end)

Remotes.SetSignStyle.OnServerEvent:Connect(function(player, index)
	if type(index) ~= "number" then return end
	reply(player, "SetSignStyle", CreditService.SetSignStyle(player, index))
end)

Remotes.UnlockLoan.OnServerEvent:Connect(function(player, size)
	if type(size) ~= "string" then return end
	reply(player, "UnlockLoan", LoanService.Unlock(player, size))
end)

Remotes.TakeLoan.OnServerEvent:Connect(function(player, size)
	if type(size) ~= "string" then return end
	reply(player, "TakeLoan", LoanService.Take(player, size))
end)

Remotes.RepayLoan.OnServerEvent:Connect(function(player)
	reply(player, "RepayLoan", LoanService.RepayNow(player))
end)

-- Settings: master and SFX volume (0–1, saved with the player)
Remotes.SetVolume.OnServerEvent:Connect(function(player, master, sfx)
	local data = DataService.Get(player)
	if not data or type(master) ~= "number" or type(sfx) ~= "number" then return end
	if master ~= master or sfx ~= sfx then return end -- NaN
	data.settings.master = math.clamp(math.round(master * 20) / 20, 0, 1)
	data.settings.sfx = math.clamp(math.round(sfx * 20) / 20, 0, 1)
	DataService.Sync(player)
end)

-- Settings: camera shake on huge payouts on / off
Remotes.SetShake.OnServerEvent:Connect(function(player, on)
	local data = DataService.Get(player)
	if not data or type(on) ~= "boolean" then return end
	data.settings.shake = on
	DataService.Sync(player)
end)

-- Tutorial: "skip" / "next" (replays only) / "replay" (Settings)
Remotes.TutorialCommand.OnServerEvent:Connect(function(player, command)
	if type(command) ~= "string" then return end
	reply(player, "TutorialCommand", TutorialService.Command(player, command))
end)

Remotes.RequestSync.OnServerEvent:Connect(function(player)
	DataService.Sync(player)
	LeaderboardService.SendTo(player)
	InboxService.SendTo(player)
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
			InboxService.Tick(player) -- creator deals, retail contracts and messages
			AdSpendService.Tick(player, tick)
			OrderService.Tick(player, tick) -- sales arrive as orders
			InventoryService.AutoRestockTick(player)
			BuildService.Tick(player, tick)
			CustomerService.Tick(player)
			TutorialService.Tick(player) -- keeps the current step supplied (first order, first DM)
			DataService.Sync(player)
		end
	end
end)

print("[GTE] Server booted")
