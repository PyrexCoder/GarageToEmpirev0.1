-- Installs the code-built art (Phase 8) into the folders the game reads models from:
--   ServerStorage/PlayerFacilityModels   Garage, Storage Unit, Warehouse, HQ     (Facilities)
--   ServerStorage/StationModels          Shelf, Shelf_2, Shelf_3, PackingTable, Desk, OpsComputer,
--                                        RingLight, Conveyor, ServerRack + all decor ids (Stations, Decor)
--   ReplicatedStorage/Vehicles           DeliveryVan, DeliveryVanVIP           (Vehicles)
--   ReplicatedStorage/ProductModels      one model per SKU id                  (Products)
-- Generated models carry GeneratedArt = true and are rebuilt every boot (so fixes reach baked
-- copies); a model without that attribute (made or imported in Studio) is left alone and wins.
--
-- InitServer calls ArtLibrary.Install() at boot. To keep them in the place (to look at or tweak in
-- Studio), run this in the Studio command bar while NOT playing:
--   require(game.ServerScriptService.Art.ArtLibrary).Install({ replace = true })
-- `replace` swaps out earlier generated copies (never models without GeneratedArt).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Facilities = require(script.Parent.Facilities)
local Stations = require(script.Parent.Stations)
local Decor = require(script.Parent.Decor)
local Vehicles = require(script.Parent.Vehicles)
local Products = require(script.Parent.Products)

local ArtLibrary = {}

local function tiers()
	local list = {}
	for tier = 1, #Constants.TIER_NAMES do
		table.insert(list, tier)
	end
	return list
end

-- { parent service, folder name, builder module, ids, model name for an id }
local SETS = {
	{ ServerStorage, "PlayerFacilityModels", Facilities, tiers(), function(tier) return Constants.TIER_NAMES[tier] end },
	{ ServerStorage, "StationModels", Stations, Stations.Names },
	{ ServerStorage, "StationModels", Decor, Decor.Names },
	{ ReplicatedStorage, "Vehicles", Vehicles, Vehicles.Names },
	{ ReplicatedStorage, "ProductModels", Products, Products.Names },
}

-- options.replace (default true): rebuild models generated earlier (GeneratedArt attribute)
function ArtLibrary.Install(options)
	local replace = not (options and options.replace == false)
	local added, kept = 0, 0
	for _, set in ipairs(SETS) do
		local service, folderName, module, ids, nameOf = set[1], set[2], set[3], set[4], set[5]
		local folder = service:FindFirstChild(folderName)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = folderName
			folder.Parent = service
		end
		for _, id in ipairs(ids) do
			local name = if nameOf then nameOf(id) else id
			local existing = folder:FindFirstChild(name)
			if existing and replace and existing:GetAttribute("GeneratedArt") then
				existing:Destroy()
				existing = nil
			end
			if existing then
				kept += 1
			else
				local ok, model = pcall(module.Build, id)
				if ok and model then
					model:SetAttribute("GeneratedArt", true)
					model.Parent = folder
					added += 1
				else
					warn(("[ArtLibrary] Couldn't build %s/%s: %s"):format(folderName, name, tostring(model)))
				end
			end
		end
	end
	print(("[ArtLibrary] Installed %d models (%d already there, kept)"):format(added, kept))
	return added, kept
end

return ArtLibrary
